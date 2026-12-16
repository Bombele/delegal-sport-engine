from __future__ import annotations

import csv
import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_DETECTIONS = 300
DEFAULT_MIN_CONFIDENCE = 0.65


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _to_int(val: Any, default: int = 0) -> int:
  try:
    if val is None or str(val).strip() == "":
      return default
    return int(float(val))
  except (TypeError, ValueError):
    return default


def _to_float(val: Any, default: float = 0.0) -> float:
  try:
    if val is None or str(val).strip() == "":
      return default
    return float(val)
  except (TypeError, ValueError):
    return default


def _load_detections(input_path: Path | None) -> list[dict[str, Any]]:
  if not input_path or not input_path.exists() or not input_path.is_file():
    return []

  suffix = input_path.suffix.lower()
  if suffix == ".json":
    raw = json.loads(input_path.read_text(encoding="utf-8"))
    if isinstance(raw, list):
      return [r for r in raw[:MAX_DETECTIONS] if isinstance(r, dict)]
    if isinstance(raw, dict):
      for key in ("detections", "events", "actions", "items", "records"):
        if isinstance(raw.get(key), list):
          return [r for r in raw[key][:MAX_DETECTIONS] if isinstance(r, dict)]
    return []

  if suffix == ".csv":
    rows: list[dict[str, Any]] = []
    with input_path.open("r", encoding="utf-8", newline="") as fh:
      reader = csv.DictReader(fh)
      for idx, r in enumerate(reader):
        if idx >= MAX_DETECTIONS:
          break
        if isinstance(r, dict):
          rows.append(dict(r))
    return rows

  return []


def normalize_detections(
    raw_items: list[dict[str, Any]],
    club_id: str,
    min_confidence: float = DEFAULT_MIN_CONFIDENCE,
) -> tuple[list[dict[str, Any]], int]:
  accepted: list[dict[str, Any]] = []
  rejected = 0

  for idx, item in enumerate(raw_items[:MAX_DETECTIONS], start=1):
    if not isinstance(item, dict):
      continue
    conf = max(0.0, min(1.0, _to_float(item.get("confidence_weight"), _to_float(item.get("confidence"), 0.75))))
    if conf < min_confidence:
      rejected += 1
      continue

    minute_val = item.get("match_minute")
    if minute_val is None and item.get("timestamp_sec") is not None:
      minute_val = int(max(0.0, _to_float(item.get("timestamp_sec"), 0.0)) // 60)

    accepted.append(
        {
            "club_id": str(item.get("club_id") or club_id),
            "event_id": str(item.get("event_id") or item.get("id") or f"det_{idx:03d}"),
            "session_id": str(item.get("session_id") or "s_auto_01"),
            "match_minute": max(0, _to_int(minute_val, 0)),
            "category": str(item.get("category") or item.get("action_type") or "action_detectee"),
            "zone_tag": str(item.get("zone_tag") or item.get("zone") or "axe_central"),
            "confidence_weight": round(conf, 3),
            "source_mode": "auto_action_detector",
        }
    )

  return accepted, rejected


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  det_arg = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 and str(sys.argv[2]).strip() else None
  min_conf = max(0.0, min(1.0, _to_float(sys.argv[3] if len(sys.argv) > 3 else DEFAULT_MIN_CONFIDENCE, DEFAULT_MIN_CONFIDENCE)))

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not payload_path.exists():
    print(f"ERR: payload introuvable -> {payload_path}")
    return 1

  payload = json.loads(payload_path.read_text(encoding="utf-8"))
  if not isinstance(payload, dict):
    print("ERR: format payload invalide")
    return 1

  club_id = str(payload.get("club_id") or "atletico_nacional")
  existing_events = payload.get("events") if isinstance(payload.get("events"), list) else []
  raw_items = _load_detections(det_arg)

  accepted, rejected = normalize_detections(raw_items, club_id=club_id, min_confidence=min_conf)

  seen_ids: set[str] = set()
  merged_events: list[dict[str, Any]] = []
  for ev in list(existing_events)[:MAX_DETECTIONS] + accepted:
    if not isinstance(ev, dict):
      continue
    eid = str(ev.get("event_id") or f"ev_{len(merged_events) + 1}")
    if eid in seen_ids or len(merged_events) >= MAX_DETECTIONS:
      continue
    seen_ids.add(eid)
    merged_events.append(ev)

  payload["events"] = merged_events
  payload["generated_at_utc"] = utc_now_iso()
  write_json_atomic(payload_path, payload)

  det_report = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "min_confidence": min_conf,
      "accepted_count": len(accepted),
      "rejected_count": rejected,
      "total_events_after_merge": len(merged_events),
      "accepted_events": accepted,
  }
  write_json_atomic(repo_arg / "web_delegal" / "public" / "data" / "auto_detections_latest.json", det_report)

  print(
      f"OK: détection auto ({club_id}) -> {len(accepted)} retenue(s), {rejected} rejetée(s), "
      f"total événements={len(merged_events)}"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
