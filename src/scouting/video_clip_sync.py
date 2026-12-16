from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_CLIPS = 300
DEFAULT_PRE_SECONDS = 10
DEFAULT_POST_SECONDS = 15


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


def build_camera_offsets(sessions: list[dict[str, Any]]) -> list[dict[str, Any]]:
  offsets: list[dict[str, Any]] = []
  seen_cams: set[str] = set()
  for idx, s in enumerate(sessions[:20], start=1):
    if not isinstance(s, dict):
      continue
    cam_id = str(s.get("camera_id") or f"cam_{idx}").strip()
    if cam_id in seen_cams:
      continue
    seen_cams.add(cam_id)
    offsets.append(
        {
            "camera_id": cam_id,
            "session_id": str(s.get("session_id") or f"s_{idx}"),
            "sync_offset_sec": _to_float(s.get("sync_offset_sec"), 0.0),
            "has_video": bool(s.get("has_video", True)),
        }
    )
  if not offsets:
    offsets.append(
        {
            "camera_id": "cam_tactique_main",
            "session_id": "s_default",
            "sync_offset_sec": 0.0,
            "has_video": False,
        }
    )
  return offsets


def build_clip_intervals(
    events: list[dict[str, Any]],
    pre_sec: int = DEFAULT_PRE_SECONDS,
    post_sec: int = DEFAULT_POST_SECONDS,
) -> list[dict[str, Any]]:
  safe_pre = max(0, min(60, _to_int(pre_sec, DEFAULT_PRE_SECONDS)))
  safe_post = max(1, min(120, _to_int(post_sec, DEFAULT_POST_SECONDS)))
  clips: list[dict[str, Any]] = []

  for idx, ev in enumerate(events[:MAX_CLIPS], start=1):
    if not isinstance(ev, dict):
      continue
    minute = max(0, _to_int(ev.get("match_minute"), 0))
    anchor_sec = minute * 60
    start_sec = max(0, anchor_sec - safe_pre)
    end_sec = anchor_sec + safe_post
    clips.append(
        {
            "clip_id": f"clip_{idx:03d}",
            "event_id": str(ev.get("event_id") or f"ev_{idx}"),
            "session_id": str(ev.get("session_id") or "s_01"),
            "match_minute": minute,
            "anchor_sec": anchor_sec,
            "start_sec": start_sec,
            "end_sec": end_sec,
            "duration_sec": max(1, end_sec - start_sec),
            "category": str(ev.get("category") or "sequence_cle"),
            "zone_tag": str(ev.get("zone_tag") or "axe_central"),
            "confidence_weight": _to_float(ev.get("confidence_weight"), 0.8),
        }
    )

  return clips


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  pre_sec = _to_int(sys.argv[2], DEFAULT_PRE_SECONDS) if len(sys.argv) > 2 else DEFAULT_PRE_SECONDS
  post_sec = _to_int(sys.argv[3], DEFAULT_POST_SECONDS) if len(sys.argv) > 3 else DEFAULT_POST_SECONDS

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not payload_path.exists():
    print(f"ERR: payload introuvable -> {payload_path}")
    return 1

  payload = json.loads(payload_path.read_text(encoding="utf-8"))
  if not isinstance(payload, dict):
    print("ERR: format payload invalide")
    return 1

  club_id = str(payload.get("club_id") or "atletico_nacional")
  events = payload.get("events") if isinstance(payload.get("events"), list) else []
  sessions = payload.get("sessions") if isinstance(payload.get("sessions"), list) else []

  clips = build_clip_intervals(events, pre_sec=pre_sec, post_sec=post_sec)
  camera_offsets = build_camera_offsets(sessions)

  out_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "pre_seconds": max(0, min(60, pre_sec)),
      "post_seconds": max(1, min(120, post_sec)),
      "clips_count": len(clips),
      "cameras_count": len(camera_offsets),
      "camera_offsets": camera_offsets,
      "clips": clips,
  }

  out_path = repo_arg / "web_delegal" / "public" / "data" / "video_clips_sync_latest.json"
  write_json_atomic(out_path, out_payload)
  print(
      f"OK: découpage & synchro vidéo ({club_id}) -> {len(clips)} clip(s), {len(camera_offsets)} caméra(s)"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
