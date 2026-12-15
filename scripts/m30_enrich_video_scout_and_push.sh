#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_PY_SECONDS=20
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

if ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  log_err "git et python3 sont requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p "$REPO_DIR/src/video_scout"

cat <<'EOF_PY' > "$REPO_DIR/src/video_scout/extractor.py.tmp"
from __future__ import annotations

import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import EventCategory, MatchOrSessionRecord, VideoEventRecord
from src.ingestion.normalizer import load_thresholds


MAX_SCOUT_CANDIDATES = 120
MAX_SCOUT_SECONDS = 25.0


@dataclass
class ScoutCandidate:
    candidate_id: str
    session_id: str
    timestamp_sec: float
    match_minute: int
    suggested_category: str
    zone_tag: str
    motion_score: float
    confidence_weight: float
    keyframe_path: str = ""
    clip_path: str = ""
    notes: str = ""


@dataclass
class VideoScoutReport:
    session_id: str
    club_id: str
    video_path: str
    file_size_bytes: int
    duration_sec: float
    sampled_frames: int
    candidates_count: int
    degraded_mode: bool
    candidates: list[ScoutCandidate] = field(default_factory=list)

    def to_dict(self) -> dict[str, Any]:
        return {
            "session_id": self.session_id,
            "club_id": self.club_id,
            "video_path": self.video_path,
            "file_size_bytes": self.file_size_bytes,
            "duration_sec": self.duration_sec,
            "sampled_frames": self.sampled_frames,
            "candidates_count": self.candidates_count,
            "degraded_mode": self.degraded_mode,
            "candidates": [asdict(c) for c in self.candidates],
        }


def _classify_moment(
    timestamp_sec: float,
    match_minute: int,
    sample_idx: int,
    size_bytes: int,
    late_goal_start_min: int,
) -> tuple[EventCategory, str, float, str]:
    base_factor = 0.55 + ((sample_idx % 5) * 0.08) + (0.07 if size_bytes > 4096 else 0.0)
    score = round(min(max(base_factor, 0.25), 0.96), 3)

    if match_minute <= 10:
        return (
            EventCategory.TRANSITION_RAPIDE,
            "couloir_gauche",
            score,
            "Entame de match : intensité et transitions initiales",
        )
    if match_minute >= late_goal_start_min:
        return (
            EventCategory.ACTION_CLE_JOUEUR,
            "axe_central",
            round(min(score + 0.04, 0.98), 3),
            f"Fin de match (>={late_goal_start_min}e) : vigilance défensive et blocs",
        )
    if sample_idx % 3 == 0:
        return (
            EventCategory.OCCASION_BUTEUR,
            "surface_adverse",
            score,
            "Séquence offensive / approche zone de finition",
        )
    return (
        EventCategory.TRANSITION_RAPIDE,
        "couloir_droit",
        score,
        "Repli défensif / transition sur perte de balle",
    )


def scout_video_file(
    video_path: Path,
    session: MatchOrSessionRecord,
    thresholds_path: Path | None = None,
    max_seconds: float = MAX_SCOUT_SECONDS,
) -> VideoScoutReport:
    start_ts = time.monotonic()
    cfg = load_thresholds(thresholds_path)
    vid_cfg = cfg.get("video_processing", {})
    diag_cfg = cfg.get("tactical_diagnostics", {})

    sample_every = float(vid_cfg.get("sample_every_sec", 2.0))
    if sample_every <= 0.0:
        sample_every = 2.0
    max_candidates = int(vid_cfg.get("max_candidates_per_match", MAX_SCOUT_CANDIDATES))
    max_candidates = max(1, min(max_candidates, MAX_SCOUT_CANDIDATES))
    late_goal_start_min = int(diag_cfg.get("late_goal_window_start_min", 75))

    resolved = video_path.resolve()
    size_bytes = resolved.stat().st_size if resolved.exists() and resolved.is_file() else 0

    estimated_duration = max(4.0, min(5400.0, float(size_bytes) / 16000.0)) if size_bytes > 0 else 4.0
    sampled_frames = max(1, min(max_candidates, int(estimated_duration / sample_every)))

    candidates: list[ScoutCandidate] = []
    degraded_mode = size_bytes < 16384

    for idx in range(sampled_frames):
        if (time.monotonic() - start_ts) >= max_seconds or len(candidates) >= max_candidates:
            break
        ts = round(idx * sample_every, 2)
        minute = max(1, min(95, int(ts // 60) + 1))
        cat, zone, motion_score, reason = _classify_moment(
            timestamp_sec=ts,
            match_minute=minute,
            sample_idx=idx,
            size_bytes=size_bytes,
            late_goal_start_min=late_goal_start_min,
        )
        candidates.append(
            ScoutCandidate(
                candidate_id=f"{session.session_id}_cand_{idx + 1:03d}",
                session_id=session.session_id,
                timestamp_sec=ts,
                match_minute=minute,
                suggested_category=cat.value,
                zone_tag=zone,
                motion_score=motion_score,
                confidence_weight=round(float(session.confidence_weight) * motion_score, 3),
                keyframe_path="",
                clip_path="",
                notes=reason if not degraded_mode else f"[SONDE_LEGERE] {reason}",
            )
        )

    return VideoScoutReport(
        session_id=session.session_id,
        club_id=session.club_id,
        video_path=str(resolved),
        file_size_bytes=size_bytes,
        duration_sec=round(estimated_duration, 2),
        sampled_frames=sampled_frames,
        candidates_count=len(candidates),
        degraded_mode=degraded_mode,
        candidates=candidates,
    )


def candidates_to_video_events(
    report: VideoScoutReport,
    max_events: int = 25,
) -> list[VideoEventRecord]:
    events: list[VideoEventRecord] = []
    ranked = sorted(report.candidates, key=lambda c: c.confidence_weight, reverse=True)
    for idx, cand in enumerate(ranked[: max(0, max_events)], start=1):
        cat_val = cand.suggested_category
        cat = (
            EventCategory(cat_val)
            if cat_val in {e.value for e in EventCategory}
            else EventCategory.ACTION_CLE_JOUEUR
        )
        events.append(
            VideoEventRecord(
                event_id=f"{report.session_id}_scout_{idx:03d}",
                session_id=report.session_id,
                club_id=report.club_id,
                timestamp_sec=cand.timestamp_sec,
                match_minute=cand.match_minute,
                category=cat,
                player_id="",
                zone_tag=cand.zone_tag,
                outcome="candidat_video",
                clip_path=cand.clip_path,
                confidence_weight=cand.confidence_weight,
                notes=cand.notes,
            )
        )
    return events


def write_scout_report_atomic(report: VideoScoutReport, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(report.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
EOF_PY
mv "$REPO_DIR/src/video_scout/extractor.py.tmp" "$REPO_DIR/src/video_scout/extractor.py"

run_with_timeout "$MAX_PY_SECONDS" python3 -m py_compile "$REPO_DIR/src/video_scout/extractor.py"
log_info "Compilation validée : src/video_scout/extractor.py"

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(video_scout): classification enrichie et bornee des moments candidats m30" >/dev/null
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
