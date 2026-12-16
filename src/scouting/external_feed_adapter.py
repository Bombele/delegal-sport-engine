from __future__ import annotations

import csv
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ITEMS = 400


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


def _extract_records(input_path: Path) -> list[dict[str, Any]]:
  suffix = input_path.suffix.lower()
  if suffix == ".json":
    raw = json.loads(input_path.read_text(encoding="utf-8"))
    if isinstance(raw, list):
      return [r for r in raw[:MAX_ITEMS] if isinstance(r, dict)]
    if isinstance(raw, dict):
      for key in ("data", "items", "events", "lineups", "players", "records"):
        if isinstance(raw.get(key), list):
          return [r for r in raw[key][:MAX_ITEMS] if isinstance(r, dict)]
    return []

  if suffix == ".csv":
    rows: list[dict[str, Any]] = []
    with input_path.open("r", encoding="utf-8", newline="") as fh:
      reader = csv.DictReader(fh)
      for idx, row in enumerate(reader):
        if idx >= MAX_ITEMS:
          break
        if isinstance(row, dict):
          rows.append(dict(row))
    return rows

  return []


def adapt_external_records(
    records: list[dict[str, Any]],
    club_id: str = "benchmark_club",
    source_name: str = "external_cache",
) -> dict[str, Any]:
  players_map: dict[str, dict[str, Any]] = {}
  events: list[dict[str, Any]] = []
  sessions: list[dict[str, Any]] = [
      {
          "club_id": club_id,
          "session_id": "s_ext_01",
          "session_type": "match",
          "date_iso": "2026-12-16",
          "opponent_or_focus": f"Flux externe normalisé ({source_name})",
          "has_video": False,
          "source_type": source_name,
          "confidence_weight": 0.82,
      }
  ]

  for idx, item in enumerate(records[:MAX_ITEMS], start=1):
    p_obj = item.get("player") if isinstance(item.get("player"), dict) else {}
    pos_obj = item.get("position") if isinstance(item.get("position"), dict) else {}
    type_obj = item.get("type") if isinstance(item.get("type"), dict) else {}

    player_name = str(
        item.get("player_name")
        or item.get("full_name")
        or p_obj.get("name")
        or ""
    ).strip()

    pos_code = str(
        item.get("primary_position")
        or item.get("position_code")
        or pos_obj.get("name")
        or item.get("position")
        or "MIL"
    ).strip().upper()

    if player_name:
      pid = str(item.get("player_id") or p_obj.get("id") or f"ext_p_{idx}").strip()
      workload = _to_float(item.get("workload_index"), _to_float(item.get("load_index"), 74.0))
      mins_14d = _to_int(item.get("minutes_14d"), _to_int(item.get("minutes_played"), 190))
      players_map[pid] = {
          "club_id": club_id,
          "player_id": pid,
          "full_name": player_name,
          "primary_position": pos_code or "MIL",
          "status": str(item.get("status") or "disponible"),
          "minutes_14d": mins_14d,
          "workload_index": workload,
          "playstyle": str(item.get("playstyle") or "profil_flux_externe"),
          "weakest_criterion": str(item.get("weakest_criterion") or "endurance_fraicheur"),
          "ratings": {
              "technique": _to_float(item.get("technique"), 78.0),
              "tactique": _to_float(item.get("tactique"), 78.0),
              "physique": _to_float(item.get("physique"), 77.0),
              "endurance_fraicheur": _to_float(item.get("endurance_fraicheur"), 74.0),
          },
          "individual_training_plan": str(item.get("training_plan") or "Suivi calibré sur données importées."),
      }

    minute_val = item.get("match_minute") if item.get("match_minute") is not None else item.get("minute")
    cat_val = item.get("event_category") or item.get("category") or type_obj.get("name")
    if minute_val is not None or cat_val:
      events.append(
          {
              "club_id": club_id,
              "event_id": str(item.get("event_id") or item.get("id") or f"ext_e_{idx}"),
              "session_id": "s_ext_01",
              "match_minute": _to_int(minute_val, 0),
              "category": str(cat_val or "evenement_externe"),
              "zone_tag": str(item.get("zone_tag") or item.get("zone") or "axe_central"),
              "confidence_weight": _to_float(item.get("confidence_weight"), 0.80),
          }
      )

  return {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "source_mode": f"external_feed:{source_name}",
      "active_cases": [],
      "players": list(players_map.values()),
      "sessions": sessions,
      "events": events,
      "gaps": [],
      "candidates": [],
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  if len(sys.argv) < 3:
    print("USAGE: external_feed_adapter.py <repo_dir> <input_json_or_csv> [club_id]")
    return 1

  in_path = Path(sys.argv[2]).resolve()
  club_id = sys.argv[3] if len(sys.argv) > 3 else "benchmark_club"

  if not in_path.exists() or not in_path.is_file():
    print(f"ERR: fichier externe introuvable -> {in_path}")
    return 1

  records = _extract_records(in_path)
  payload = adapt_external_records(records, club_id=club_id, source_name=in_path.name)
  out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  write_json_atomic(out_path, payload)
  print(
      f"OK: adaptateur externe ({in_path.name}) -> {len(payload['players'])} joueur(s), {len(payload['events'])} événement(s)"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
