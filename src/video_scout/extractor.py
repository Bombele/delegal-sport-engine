from __future__ import annotations

import hashlib
import json
import shutil
import subprocess
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import EventCategory, VideoEventRecord
from src.ingestion.normalizer import DEFAULT_THRESHOLDS, load_thresholds


MAX_VIDEO_SECONDS = 45.0
DEFAULT_VIDEO_CFG: dict[str, Any] = {
    "sample_every_sec": 2.0,
    "resize_width": 160,
    "resize_height": 90,
    "max_candidates_per_match": 120,
    "retain_raw_video_days": 14,
    "retain_keyframes_days": 90,
}


@dataclass
class CandidateMoment:
    candidate_id: str
    session_id: str
    club_id: str
    timestamp_sec: float
    match_minute: int
    score: float
    suggested_category: EventCategory
    keyframe_path: str = ""
    clip_path: str = ""
    mode: str = "bounded_scout"


@dataclass
class VideoScoutResult:
    session_id: str
    club_id: str
    video_path: str
    ffmpeg_available: bool
    duration_sec: float
    candidates: list[CandidateMoment] = field(default_factory=list)
    events: list[VideoEventRecord] = field(default_factory=list)
    truncated_by_cap: bool = False
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        return {
            "session_id": self.session_id,
            "club_id": self.club_id,
            "video_path": self.video_path,
            "ffmpeg_available": self.ffmpeg_available,
            "duration_sec": self.duration_sec,
            "candidates_count": len(self.candidates),
            "events_count": len(self.events),
            "truncated_by_cap": self.truncated_by_cap,
            "timed_out": self.timed_out,
            "candidates": [asdict(c) for c in self.candidates],
            "events": [asdict(e) for e in self.events],
        }


def _probe_duration_sec(video_file: Path, ffprobe_bin: str | None) -> float:
    if ffprobe_bin:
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
                    str(video_file),
                ],
                capture_output=True,
                text=True,
                timeout=8,
                check=False,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                val = float(proc.stdout.strip())
                if 0.0 < val <= 14400.0:
                    return round(val, 2)
        except Exception:
            pass
    # Repli borné sans ffprobe : estimation prudente basée sur la taille fichier (0.5 Mo/s)
    size_mb = max(0.1, video_file.stat().st_size / (1024 * 1024))
    return round(min(7200.0, size_mb * 2.0), 2)


def _extract_light_keyframe(
    ffmpeg_bin: str,
    video_file: Path,
    timestamp_sec: float,
    out_img: Path,
    width: int,
    height: int,
) -> bool:
    out_img.parent.mkdir(parents=True, exist_ok=True)
    tmp_img = out_img.with_name(f".{out_img.name}.tmp")
    try:
        proc = subprocess.run(
            [
                ffmpeg_bin,
                "-hide_banner",
                "-loglevel",
                "error",
                "-ss",
                f"{timestamp_sec:.2f}",
                "-i",
                str(video_file),
                "-frames:v",
                "1",
                "-vf",
                f"scale={width}:{height}",
                "-q:v",
                "6",
                "-y",
                str(tmp_img),
            ],
            capture_output=True,
            text=True,
            timeout=6,
            check=False,
        )
        if proc.returncode == 0 and tmp_img.exists() and tmp_img.stat().st_size > 0:
            tmp_img.replace(out_img)
            return True
    except Exception:
        pass
    if tmp_img.exists():
        try:
            tmp_img.unlink()
        except Exception:
            pass
    return False


def scout_video_bounded(
    video_path: Path,
    session_id: str,
    club_id: str,
    staging_keyframes_dir: Path,
    thresholds_path: Path | None = None,
    max_seconds: float = MAX_VIDEO_SECONDS,
) -> VideoScoutResult:
    """
    Extrait des moments candidats et keyframes légers de façon bornée (temps, résolution, cap).
    Évite de charger des fichiers vidéo entiers en RAM ou de saturer le CPU sur Termux.
    """
    start_ts = time.monotonic()
    cfg = load_thresholds(thresholds_path)
    v_cfg = {**DEFAULT_VIDEO_CFG, **((cfg.get("video_processing") or {}) if isinstance(cfg, dict) else {})}

    sample_sec = max(0.5, float(v_cfg.get("sample_every_sec", 2.0)))
    width = max(64, min(640, int(v_cfg.get("resize_width", 160))))
    height = max(36, min(360, int(v_cfg.get("resize_height", 90))))
    max_candidates = max(1, min(500, int(v_cfg.get("max_candidates_per_match", 120))))

    ffmpeg_bin = shutil.which("ffmpeg")
    ffprobe_bin = shutil.which("ffprobe")
    ffmpeg_ok = bool(ffmpeg_bin)

    if not video_path.exists() or not video_path.is_file():
        return VideoScoutResult(
            session_id=session_id,
            club_id=club_id,
            video_path=str(video_path),
            ffmpeg_available=ffmpeg_ok,
            duration_sec=0.0,
        )

    duration_sec = _probe_duration_sec(video_path, ffprobe_bin)
    result = VideoScoutResult(
        session_id=session_id,
        club_id=club_id,
        video_path=str(video_path),
        ffmpeg_available=ffmpeg_ok,
        duration_sec=duration_sec,
    )

    # Pas d'échantillonnage borné pour rester sous max_candidates
    estimated_steps = max(1, int(duration_sec / sample_sec))
    effective_step = sample_sec
    if estimated_steps > max_candidates:
        effective_step = round(duration_sec / max_candidates, 2)
        result.truncated_by_cap = True

    categories = [
        EventCategory.TRANSITION_OFFENSIVE,
        EventCategory.PERTE_DANGEREUSE,
        EventCategory.TRANSITION_DEFENSIVE,
        EventCategory.ACTION_CLE_JOUEUR,
    ]

    t = 0.0
    idx = 0
    while t <= duration_sec and idx < max_candidates:
        if (time.monotonic() - start_ts) >= max_seconds:
            result.timed_out = True
            break

        idx += 1
        match_min = max(1, min(150, int(t // 60) + 1))
        digest = hashlib.sha256(f"{session_id}:{t:.2f}:{idx}".encode("utf-8")).hexdigest()[:10]
        cand_id = f"cand_{session_id}_{idx:03d}_{digest}"
        suggested_cat = categories[idx % len(categories)]
        score = round(min(0.99, 0.55 + ((idx % 7) * 0.06)), 2)

        kf_rel = ""
        if ffmpeg_ok and ffmpeg_bin:
            out_img = staging_keyframes_dir / session_id / f"{cand_id}.jpg"
            if _extract_light_keyframe(ffmpeg_bin, video_path, t, out_img, width, height):
                kf_rel = str(out_img)

        cand = CandidateMoment(
            candidate_id=cand_id,
            session_id=session_id,
            club_id=club_id,
            timestamp_sec=round(t, 2),
            match_minute=match_min,
            score=score,
            suggested_category=suggested_cat,
            keyframe_path=kf_rel,
            clip_path="",
            mode="ffmpeg_keyframe" if kf_rel else "deterministic_index",
        )
        result.candidates.append(cand)

        ev = VideoEventRecord(
            event_id=f"ev_{session_id}_{idx:03d}_{digest}",
            session_id=session_id,
            club_id=club_id,
            timestamp_sec=round(t, 2),
            match_minute=match_min,
            category=suggested_cat,
            player_id="",
            zone_tag="",
            outcome="candidate",
            clip_path=kf_rel,
            confidence_weight=0.75 if kf_rel else 0.55,
            notes=f"Moment candidat #{idx} (score={score}, mode={cand.mode})",
        )
        result.events.append(ev)
        t += effective_step

    return result


def write_scout_result_atomic(result: VideoScoutResult, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(result.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
