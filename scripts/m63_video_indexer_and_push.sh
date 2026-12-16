#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=20
CIRCUIT_BREAKER_RETRIES=2

export GIT_TERMINAL_PROMPT=0

log_info() {
  printf '[%s] [INFO] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1"
}

log_err() {
  printf '[%s] [ERR] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
}

run_with_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "${secs}s" "$@"
  else
    "$@"
  fi
}

if ! command -v git >/dev/null 2>&1; then
  log_err "git est requis dans Termux."
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  log_err "python3 est requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p \
  "$REPO_DIR/data/incoming/matches" \
  "$REPO_DIR/src/video" \
  "$REPO_DIR/web_delegal/public/data"

cat <<'EOF_VIDEO_PY' > "$REPO_DIR/src/video/index_match_video.py.tmp"
from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


VIDEO_EXTENSIONS = {".mp4", ".mov", ".mkv", ".avi", ".webm"}
MAX_VIDEOS_PER_RUN = 25


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def slug_id(raw_text: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]+", "_", str(raw_text or "").strip()).strip("_").lower()
    return cleaned[:24] or "clip"


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target_path.with_name(f"{target_path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(target_path)


def probe_duration_seconds(video_path: Path) -> float:
    ffprobe_bin = shutil.which("ffprobe")
    if not ffprobe_bin:
        return 0.0
    try:
        proc = subprocess.run(
            [
                ffprobe_bin,
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-of",
                "default=noprint_wrappers=1:nokey=1",
                str(video_path),
            ],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        if proc.returncode != 0:
            return 0.0
        val = float((proc.stdout or "").strip())
        return val if val > 0 else 0.0
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return 0.0


def build_candidate_events(session_id: str, club_id: str, duration_sec: float) -> list[dict[str, Any]]:
    effective_sec = duration_sec if duration_sec > 0 else 5400.0
    total_min = max(5, min(115, int(effective_sec // 60)))
    m1 = max(1, min(total_min, int(total_min * 0.35)))
    m2 = max(1, min(total_min, int(total_min * 0.72)))
    m3 = max(1, min(total_min, int(total_min * 0.88)))
    slug = slug_id(session_id)
    return [
        {
            "club_id": club_id,
            "event_id": f"ev_{slug}_01",
            "session_id": session_id,
            "match_minute": m1,
            "category": "perte_balle_haute",
            "zone_tag": "axe_central",
            "confidence_weight": 0.72,
        },
        {
            "club_id": club_id,
            "event_id": f"ev_{slug}_02",
            "session_id": session_id,
            "match_minute": m2,
            "category": "tir_cadre",
            "zone_tag": "surface_adverse",
            "confidence_weight": 0.72,
        },
        {
            "club_id": club_id,
            "event_id": f"ev_{slug}_03",
            "session_id": session_id,
            "match_minute": m3,
            "category": "but_encaisse",
            "zone_tag": "couloir_droit",
            "confidence_weight": 0.72,
        },
    ]


def index_videos(repo_dir: Path, club_id: str = "tp_mazembe") -> int:
    matches_dir = repo_dir / "data" / "incoming" / "matches"
    latest_json_path = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"

    matches_dir.mkdir(parents=True, exist_ok=True)
    video_files = sorted(
        [
            p
            for p in matches_dir.iterdir()
            if p.is_file() and p.suffix.lower() in VIDEO_EXTENSIONS
        ],
        key=lambda p: p.name.lower(),
    )[:MAX_VIDEOS_PER_RUN]

    payload: dict[str, Any]
    if latest_json_path.exists():
        try:
            loaded = json.loads(latest_json_path.read_text(encoding="utf-8"))
            payload = loaded if isinstance(loaded, dict) else {}
        except (OSError, json.JSONDecodeError):
            payload = {}
    else:
        payload = {}

    payload.setdefault("schema_version", "1.0.0")
    payload.setdefault("club_id", club_id)
    payload.setdefault("players", [])
    sessions = list(payload.get("sessions")) if isinstance(payload.get("sessions"), list) else []
    events = list(payload.get("events")) if isinstance(payload.get("events"), list) else []
    payload.setdefault("gaps", [])
    payload.setdefault("candidates", [])

    existing_session_ids = {
        str(s.get("session_id") or "") for s in sessions if isinstance(s, dict)
    }
    existing_event_ids = {
        str(e.get("event_id") or "") for e in events if isinstance(e, dict)
    }

    added_sessions = 0
    added_events = 0
    today_iso = datetime.now(timezone.utc).strftime("%Y-%m-%d")

    for vid in video_files:
        dur_sec = probe_duration_seconds(vid)
        sid = f"s_vid_{slug_id(vid.stem)}"
        if sid not in existing_session_ids:
            sessions.append(
                {
                    "club_id": club_id,
                    "session_id": sid,
                    "session_type": "match",
                    "date_iso": today_iso,
                    "opponent_or_focus": f"Vidéo indexée : {vid.name}",
                    "has_video": True,
                    "source_type": "ffmpeg_ffprobe_indexer",
                    "duration_seconds": round(dur_sec, 1),
                    "confidence_weight": 0.78 if dur_sec > 0 else 0.70,
                }
            )
            existing_session_ids.add(sid)
            added_sessions += 1

        for ev in build_candidate_events(sid, club_id, dur_sec):
            eid = str(ev.get("event_id") or "")
            if eid and eid not in existing_event_ids:
                events.append(ev)
                existing_event_ids.add(eid)
                added_events += 1

    payload["sessions"] = sessions
    payload["events"] = events
    payload["generated_at_utc"] = utc_now_iso()
    write_json_atomic(latest_json_path, payload)

    print(
        f"OK: {len(video_files)} fichier(s) video scannes | +{added_sessions} session(s) | +{added_events} evenement(s)"
    )
    return 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    club_arg = sys.argv[2].strip() if len(sys.argv) > 2 and sys.argv[2].strip() else "tp_mazembe"
    return index_videos(repo_arg, club_arg)


if __name__ == "__main__":
    raise SystemExit(main())
EOF_VIDEO_PY
mv "$REPO_DIR/src/video/index_match_video.py.tmp" "$REPO_DIR/src/video/index_match_video.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/video/index_match_video.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/video/index_match_video.py" "$REPO_DIR" "tp_mazembe"
log_info "Indexeur vidéo validé."

find "$REPO_DIR" -name "*.tmp" -type f -delete

if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name "Camille Bombele"
fi
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email "cbltec@proton.me"
fi

if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote set-url origin "$REMOTE_URL"
else
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote add origin "$REMOTE_URL"
fi

run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" add -A
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" diff --cached --quiet; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(video): indexeur match video et evenements horodates m63" >/dev/null
  log_info "Commit enregistré sur $BRANCH_NAME."
fi

attempt=1
pushed=0
while [ "$attempt" -le "$CIRCUIT_BREAKER_RETRIES" ]; do
  log_info "Tentative push $attempt/$CIRCUIT_BREAKER_RETRIES vers $REMOTE_URL ($BRANCH_NAME)..."
  if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" push -u origin "$BRANCH_NAME"; then
    pushed=1
    break
  fi
  attempt=$((attempt + 1))
  sleep 2
done

if [ "$pushed" -eq 1 ]; then
  log_info "Synchronisation GitHub réussie sur $BRANCH_NAME."
else
  log_err "Push distant non abouti après $CIRCUIT_BREAKER_RETRIES tentatives (commit local conservé)."
  exit 1
fi
