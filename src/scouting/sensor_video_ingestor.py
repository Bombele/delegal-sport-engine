from __future__ import annotations

import csv
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ROWS = 500


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _to_float(val: Any, default: float = 0.0) -> float:
  try:
    if val is None or str(val).strip() == "":
      return default
    return float(val)
  except (TypeError, ValueError):
    return default


def _to_int(val: Any, default: int = 0) -> int:
  try:
    if val is None or str(val).strip() == "":
      return default
    return int(float(val))
  except (TypeError, ValueError):
    return default


def _parse_rows(input_path: Path) -> list[dict[str, Any]]:
  suffix = input_path.suffix.lower()
  if suffix == ".json":
    raw = json.loads(input_path.read_text(encoding="utf-8"))
    if isinstance(raw, list):
      return [r for r in raw[:MAX_ROWS] if isinstance(r, dict)]
    if isinstance(raw, dict):
      for key in ("records", "rows", "telemetry", "events", "players"):
        if isinstance(raw.get(key), list):
          return [r for r in raw[key][:MAX_ROWS] if isinstance(r, dict)]
    return []

  if suffix == ".csv":
    rows: list[dict[str, Any]] = []
    with input_path.open("r", encoding="utf-8", newline="") as fh:
      reader = csv.DictReader(fh)
      for idx, row in enumerate(reader):
        if idx >= MAX_ROWS:
          break
        if isinstance(row, dict):
          rows.append(dict(row))
    return rows

  return []


def ingest_records_to_payload(
    records: list[dict[str, Any]],
    club_id: str = "atletico_nacional",
    source_label: str = "sensor_video_csv_json",
) -> dict[str, Any]:
  players_by_id: dict[str, dict[str, Any]] = {}
  sessions: list[dict[str, Any]] = []
  events: list[dict[str, Any]] = []
  seen_sessions: set[str] = set()

  for idx, r in enumerate(records[:MAX_ROWS], start=1):
    row_club = str(r.get("club_id") or club_id).strip() or club_id
    sess_id = str(r.get("session_id") or f"s_ing_{idx}").strip()
    has_video = str(r.get("has_video") or "").strip().lower() in ("1", "true", "oui", "yes") or bool(r.get("video_file") or r.get("clip_url"))

    if sess_id not in seen_sessions and (r.get("session_id") or r.get("session_type") or has_video):
      seen_sessions.add(sess_id)
      sessions.append(
          {
              "club_id": row_club,
              "session_id": sess_id,
              "session_type": str(r.get("session_type") or "match"),
              "date_iso": str(r.get("date_iso") or "2026-12-16"),
              "opponent_or_focus": str(r.get("session_label") or f"Ingestion {source_label}"),
              "has_video": has_video,
              "source_type": source_label,
              "confidence_weight": 0.85,
          }
      )

    player_name = str(r.get("player_name") or r.get("full_name") or "").strip()
    if player_name:
      pid = str(r.get("player_id") or f"p_{idx}").strip()
      workload = _to_float(r.get("workload_index"), _to_float(r.get("load"), 70.0))
      mins_14d = _to_int(r.get("minutes_14d"), _to_int(r.get("minutes"), 180))
      players_by_id[pid] = {
          "club_id": row_club,
          "player_id": pid,
          "full_name": player_name,
          "primary_position": str(r.get("position") or r.get("primary_position") or "MIL").upper(),
          "status": str(r.get("status") or "disponible"),
          "minutes_14d": mins_14d,
          "workload_index": workload,
          "playstyle": str(r.get("playstyle") or "profil_capteur_terrain"),
          "weakest_criterion": str(r.get("weakest_criterion") or "endurance_fraicheur"),
          "ratings": {
              "technique": _to_float(r.get("rating_tech"), 78.0),
              "tactique": _to_float(r.get("rating_tact"), 78.0),
              "physique": _to_float(r.get("rating_phys"), 77.0),
              "endurance_fraicheur": _to_float(r.get("rating_fresh"), 74.0),
          },
          "individual_training_plan": str(r.get("training_plan") or "Dosage calibré selon capteur & séance."),
      }

    if r.get("match_minute") is not None or r.get("event_category") or r.get("zone_tag"):
      minute = _to_int(r.get("match_minute"), 0)
      events.append(
          {
              "club_id": row_club,
              "event_id": str(r.get("event_id") or f"e_ing_{idx}"),
              "session_id": sess_id,
              "match_minute": minute,
              "category": str(r.get("event_category") or r.get("category") or "sequence_cle"),
              "zone_tag": str(r.get("zone_tag") or "axe_central"),
              "confidence_weight": _to_float(r.get("confidence_weight"), 0.85),
          }
      )

  return {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "source_mode": source_label,
      "active_cases": [],
      "players": list(players_by_id.values()),
      "sessions": sessions,
      "events": events,
      "gaps": [],
      "candidates": [],
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  if len(sys.argv) < 3:
    print("USAGE: sensor_video_ingestor.py <repo_dir> <input_csv_or_json> [club_id]")
    return 1

  input_path = Path(sys.argv[2]).resolve()
  club_id = sys.argv[3] if len(sys.argv) > 3 else "atletico_nacional"

  if not input_path.exists() or not input_path.is_file():
    print(f"ERR: fichier d'entrée introuvable -> {input_path}")
    return 1

  rows = _parse_rows(input_path)
  payload = ingest_records_to_payload(rows, club_id=club_id, source_label=f"ingestor:{input_path.name}")
  out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  write_json_atomic(out_path, payload)
  print(
      f"OK: ingestion ({input_path.name}) -> {len(payload['players'])} joueur(s), {len(payload['sessions'])} séance(s), {len(payload['events'])} événement(s)"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
