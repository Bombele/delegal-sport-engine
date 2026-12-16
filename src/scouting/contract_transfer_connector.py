from __future__ import annotations

import csv
import json
import sys
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any

MAX_PROFILES = 250
SHORT_WINDOW_MONTHS = 6


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _parse_date(raw_val: Any) -> date | None:
  s = str(raw_val or "").strip()
  if not s:
    return None
  for fmt in ("%Y-%m-%d", "%d/%m/%Y", "%Y/%m/%d"):
    try:
      return datetime.strptime(s[:10], fmt).date()
    except ValueError:
      continue
  return None


def _months_until(target_d: date | None, ref_d: date) -> int | None:
  if target_d is None:
    return None
  diff_days = (target_d - ref_d).days
  return max(0, round(diff_days / 30.4))


def _load_external_contracts(input_path: Path | None) -> dict[str, dict[str, Any]]:
  by_key: dict[str, dict[str, Any]] = {}
  if not input_path or not input_path.exists() or not input_path.is_file():
    return by_key

  rows: list[dict[str, Any]] = []
  suffix = input_path.suffix.lower()
  if suffix == ".json":
    raw = json.loads(input_path.read_text(encoding="utf-8"))
    if isinstance(raw, list):
      rows = [r for r in raw[:MAX_PROFILES] if isinstance(r, dict)]
    elif isinstance(raw, dict):
      for key in ("contracts", "profiles", "candidates", "players", "records"):
        if isinstance(raw.get(key), list):
          rows = [r for r in raw[key][:MAX_PROFILES] if isinstance(r, dict)]
          break
  elif suffix == ".csv":
    with input_path.open("r", encoding="utf-8", newline="") as fh:
      reader = csv.DictReader(fh)
      for idx, r in enumerate(reader):
        if idx >= MAX_PROFILES:
          break
        if isinstance(r, dict):
          rows.append(dict(r))

  for r in rows[:MAX_PROFILES]:
    k = str(r.get("profile_id") or r.get("candidate_id") or r.get("player_id") or r.get("full_name") or "").strip().lower()
    if k:
      by_key[k] = r
  return by_key


def build_contract_profiles(
    payload: dict[str, Any] | None,
    ext_map: dict[str, dict[str, Any]],
    ref_date: date,
) -> list[dict[str, Any]]:
  profiles: list[dict[str, Any]] = []
  seen_ids: set[str] = set()

  sources: list[tuple[str, list[dict[str, Any]]]] = []
  if isinstance(payload, dict):
    cands = payload.get("candidates")
    if isinstance(cands, list):
      sources.append(("candidate", [c for c in cands[:MAX_PROFILES] if isinstance(c, dict)]))
    plys = payload.get("players")
    if isinstance(plys, list):
      sources.append(("roster_player", [p for p in plys[:MAX_PROFILES] if isinstance(p, dict)]))

  for kind, items in sources:
    for idx, item in enumerate(items, start=1):
      pid = str(item.get("candidate_id") or item.get("player_id") or f"{kind}_{idx}").strip()
      if pid in seen_ids or len(profiles) >= MAX_PROFILES:
        continue
      seen_ids.add(pid)
      name = str(item.get("full_name") or pid).strip()
      ext = ext_map.get(pid.lower()) or ext_map.get(name.lower()) or {}

      end_d = _parse_date(ext.get("contract_end_iso") or item.get("contract_end_iso"))
      rem_months = _months_until(end_d, ref_date)
      expiring_soon = bool(rem_months is not None and rem_months <= SHORT_WINDOW_MONTHS)

      contract_type = str(ext.get("contract_type") or item.get("contract_type") or "contrat_club").strip()
      transfer_status = str(
          ext.get("transfer_status")
          or item.get("transfer_status")
          or ("negociation_ouverte" if expiring_soon else "sous_contrat")
      ).strip()

      profiles.append(
          {
              "profile_id": pid,
              "profile_kind": kind,
              "full_name": name,
              "position": str(item.get("position") or item.get("primary_position") or "GEN").upper(),
              "contract_type": contract_type,
              "contract_end_iso": end_d.isoformat() if end_d else None,
              "months_remaining": rem_months,
              "expiring_within_6m": expiring_soon,
              "transfer_status": transfer_status,
          }
      )

  return profiles


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  ext_arg = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 and str(sys.argv[2]).strip() else None
  club_id = sys.argv[3] if len(sys.argv) > 3 else "atletico_nacional"

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  payload: dict[str, Any] | None = None
  if payload_path.exists():
    try:
      loaded = json.loads(payload_path.read_text(encoding="utf-8"))
      if isinstance(loaded, dict):
        payload = loaded
        if len(sys.argv) <= 3 and loaded.get("club_id"):
          club_id = str(loaded.get("club_id"))
    except Exception:
      payload = None

  ref_d = datetime.now(timezone.utc).date()
  ext_map = _load_external_contracts(ext_arg)
  profiles = build_contract_profiles(payload, ext_map, ref_d)
  expiring_count = sum(1 for p in profiles if p.get("expiring_within_6m"))

  out_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "short_window_months": SHORT_WINDOW_MONTHS,
      "profiles_count": len(profiles),
      "expiring_within_6m_count": expiring_count,
      "profiles": profiles,
  }

  out_path = repo_arg / "web_delegal" / "public" / "data" / "contracts_transfer_latest.json"
  write_json_atomic(out_path, out_payload)
  print(f"OK: contrats & transferts ({club_id}) -> {len(profiles)} profil(s), {expiring_count} échéance(s) <= 6m")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
