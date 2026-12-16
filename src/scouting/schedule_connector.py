from __future__ import annotations

import csv
import json
import sys
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any

MAX_MATCHES = 200
TIGHT_TURNAROUND_DAYS = 4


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


def _load_matches(input_path: Path | None, fallback_payload: dict[str, Any] | None) -> list[dict[str, Any]]:
  rows: list[dict[str, Any]] = []
  if input_path and input_path.exists() and input_path.is_file():
    suffix = input_path.suffix.lower()
    if suffix == ".json":
      raw = json.loads(input_path.read_text(encoding="utf-8"))
      if isinstance(raw, list):
        rows = [r for r in raw[:MAX_MATCHES] if isinstance(r, dict)]
      elif isinstance(raw, dict):
        for key in ("matches", "fixtures", "schedule", "sessions"):
          if isinstance(raw.get(key), list):
            rows = [r for r in raw[key][:MAX_MATCHES] if isinstance(r, dict)]
            break
    elif suffix == ".csv":
      with input_path.open("r", encoding="utf-8", newline="") as fh:
        reader = csv.DictReader(fh)
        for idx, r in enumerate(reader):
          if idx >= MAX_MATCHES:
            break
          if isinstance(r, dict):
            rows.append(dict(r))

  if not rows and isinstance(fallback_payload, dict):
    sessions = fallback_payload.get("sessions")
    if isinstance(sessions, list):
      for s in sessions[:MAX_MATCHES]:
        if isinstance(s, dict):
          rows.append(
              {
                  "match_id": s.get("session_id") or "sess",
                  "date_iso": s.get("date_iso") or "2026-12-16",
                  "competition": s.get("session_type") or "match",
                  "opponent": s.get("opponent_or_focus") or "Adversaire / Séance",
              }
          )

  parsed: list[tuple[date, dict[str, Any]]] = []
  for r in rows[:MAX_MATCHES]:
    d = _parse_date(r.get("date_iso") or r.get("match_date") or r.get("date"))
    if d is not None:
      parsed.append((d, r))

  parsed.sort(key=lambda pair: pair[0])
  enriched: list[dict[str, Any]] = []
  prev_date: date | None = None
  for idx, (d, r) in enumerate(parsed[:MAX_MATCHES], start=1):
    rest_days = (d - prev_date).days if prev_date is not None else None
    tight_flag = bool(rest_days is not None and rest_days < TIGHT_TURNAROUND_DAYS)
    enriched.append(
        {
            "order": idx,
            "match_id": str(r.get("match_id") or r.get("id") or f"m_{idx}"),
            "date_iso": d.isoformat(),
            "competition": str(r.get("competition") or r.get("session_type") or "championnat"),
            "opponent": str(r.get("opponent") or r.get("opponent_or_focus") or "À confirmer"),
            "rest_days_since_previous": rest_days,
            "tight_turnaround_alert": tight_flag,
        }
    )
    prev_date = d
  return enriched


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  sched_arg = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 and str(sys.argv[2]).strip() else None
  club_id = sys.argv[3] if len(sys.argv) > 3 else "atletico_nacional"

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  fallback_payload: dict[str, Any] | None = None
  if payload_path.exists():
    try:
      loaded = json.loads(payload_path.read_text(encoding="utf-8"))
      if isinstance(loaded, dict):
        fallback_payload = loaded
        if len(sys.argv) <= 3 and loaded.get("club_id"):
          club_id = str(loaded.get("club_id"))
    except Exception:
      fallback_payload = None

  matches = _load_matches(sched_arg, fallback_payload)
  tight_alerts = [m for m in matches if m.get("tight_turnaround_alert")]

  out_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "tight_turnaround_threshold_days": TIGHT_TURNAROUND_DAYS,
      "matches_count": len(matches),
      "tight_turnaround_alerts_count": len(tight_alerts),
      "matches": matches,
  }

  out_path = repo_arg / "web_delegal" / "public" / "data" / "schedule_window_latest.json"
  write_json_atomic(out_path, out_payload)
  print(f"OK: fenêtre calendrier ({club_id}) -> {len(matches)} match(s), {len(tight_alerts)} alerte(s) enchaînement")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
