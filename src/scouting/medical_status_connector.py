from __future__ import annotations

import csv
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_PLAYERS = 200
ALLOWED_STATUSES = ("disponible", "incertain", "blesse")


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _normalize_status(raw: Any) -> str:
  s = str(raw or "disponible").strip().lower()
  if s in ("blesse", "blessé", "injured", "out", "indisponible"):
    return "blesse"
  if s in ("incertain", "doubtful", "alerte", "restriction", "limited"):
    return "incertain"
  return "disponible"


def _to_float(val: Any, default: float) -> float:
  try:
    if val is None or str(val).strip() == "":
      return default
    return float(val)
  except (TypeError, ValueError):
    return default


def _load_external_availability(input_path: Path | None) -> dict[str, dict[str, Any]]:
  by_key: dict[str, dict[str, Any]] = {}
  if not input_path or not input_path.exists() or not input_path.is_file():
    return by_key

  rows: list[dict[str, Any]] = []
  suffix = input_path.suffix.lower()
  if suffix == ".json":
    raw = json.loads(input_path.read_text(encoding="utf-8"))
    if isinstance(raw, list):
      rows = [r for r in raw[:MAX_PLAYERS] if isinstance(r, dict)]
    elif isinstance(raw, dict):
      for key in ("players", "availability", "records", "items"):
        if isinstance(raw.get(key), list):
          rows = [r for r in raw[key][:MAX_PLAYERS] if isinstance(r, dict)]
          break
  elif suffix == ".csv":
    with input_path.open("r", encoding="utf-8", newline="") as fh:
      reader = csv.DictReader(fh)
      for idx, r in enumerate(reader):
        if idx >= MAX_PLAYERS:
          break
        if isinstance(r, dict):
          rows.append(dict(r))

  for r in rows[:MAX_PLAYERS]:
    k = str(r.get("player_id") or r.get("id") or r.get("full_name") or r.get("player_name") or "").strip().lower()
    if k:
      by_key[k] = r
  return by_key


def build_operational_statuses(
    payload: dict[str, Any] | None,
    ext_map: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
  items: list[dict[str, Any]] = []
  raw_players = payload.get("players") if isinstance(payload, dict) and isinstance(payload.get("players"), list) else []

  for idx, p in enumerate(raw_players[:MAX_PLAYERS], start=1):
    if not isinstance(p, dict):
      continue
    pid = str(p.get("player_id") or f"p_{idx}").strip()
    name = str(p.get("full_name") or pid).strip()
    ext = ext_map.get(pid.lower()) or ext_map.get(name.lower()) or {}

    status = _normalize_status(ext.get("operational_status") or ext.get("status") or p.get("status"))
    current_wl = _to_float(p.get("workload_index"), 70.0)

    if status == "blesse":
      max_wl = 45.0
      guidance = "Arrêt collectif et protocole de reprise encadrée."
    elif status == "incertain":
      max_wl = 72.0
      guidance = "Volume adapté et contrôle quotidien de la fraîcheur."
    else:
      max_wl = 85.0
      guidance = "Charge normale avec surveillance du seuil d'alerte (85)."

    over_cap = bool(current_wl > max_wl)
    items.append(
        {
            "player_id": pid,
            "full_name": name,
            "position": str(p.get("primary_position") or "GEN").upper(),
            "operational_status": status,
            "current_workload_index": current_wl,
            "recommended_max_workload": max_wl,
            "exceeds_recommended_cap": over_cap,
            "operational_guidance": guidance,
        }
    )

  return items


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

  ext_map = _load_external_availability(ext_arg)
  statuses = build_operational_statuses(payload, ext_map)
  injured_count = sum(1 for s in statuses if s.get("operational_status") == "blesse")
  uncertain_count = sum(1 for s in statuses if s.get("operational_status") == "incertain")
  over_cap_count = sum(1 for s in statuses if s.get("exceeds_recommended_cap"))

  out_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "allowed_statuses": list(ALLOWED_STATUSES),
      "players_count": len(statuses),
      "injured_count": injured_count,
      "uncertain_count": uncertain_count,
      "exceeds_cap_count": over_cap_count,
      "statuses": statuses,
  }

  out_path = repo_arg / "web_delegal" / "public" / "data" / "operational_status_latest.json"
  write_json_atomic(out_path, out_payload)
  print(
      f"OK: statut opérationnel ({club_id}) -> {len(statuses)} joueur(s), "
      f"blessés={injured_count}, incertains={uncertain_count}, dépassement_plafond={over_cap_count}"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
