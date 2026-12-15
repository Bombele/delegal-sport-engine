from __future__ import annotations

import csv
import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import (
    DataSourceType,
    EventCategory,
    MAX_BATCH_RECORDS,
    MatchOrSessionRecord,
    PlayerRecord,
    PlayerStatus,
    PreferredFoot,
    VideoEventRecord,
)


MAX_INGEST_ROWS = MAX_BATCH_RECORDS
MAX_INGEST_SECONDS = 30.0


DEFAULT_THRESHOLDS: dict[str, Any] = {
    "pilot_window": {
        "allow_missing_video": True,
        "source_confidence_weights": {
            "video_tagged_match": 1.0,
            "video_tagged_key_training": 0.85,
            "staff_match_review_no_video": 0.65,
            "manual_entry_only": 0.45,
        },
    },
    "workload": {
        "max_minutes_14d": 270.0,
        "high_fatigue_minutes_14d": 220.0,
        "max_workload_index": 85.0,
    },
    "tactical_diagnostics": {
        "late_goal_window_start_min": 75,
        "min_events_for_gap_alert": 3,
    },
    "video_processing": {
        "sample_every_sec": 2.0,
        "resize_width": 160,
        "resize_height": 90,
        "max_candidates_per_match": 120,
        "retain_raw_video_days": 14,
        "retain_keyframes_days": 90,
    },
    "retention": {
        "retain_raw_video_days": 14,
        "retain_keyframes_days": 90,
        "retain_clips_days": 60,
        "retain_diagnostics_days": 180,
        "purge_tmp_older_than_hours": 1,
    },
    "data_quality": {
        "max_reject_ratio": 0.15,
    },
}


@dataclass
class RejectedRow:
    source_file: str
    row_index: int
    reason: str


@dataclass
class IngestionBundle:
    club_id: str
    players: list[PlayerRecord] = field(default_factory=list)
    sessions: list[MatchOrSessionRecord] = field(default_factory=list)
    events: list[VideoEventRecord] = field(default_factory=list)
    rejected: list[RejectedRow] = field(default_factory=list)
    degraded_sessions_count: int = 0
    reject_ratio: float = 0.0
    quality_gate_ok: bool = True

    def to_dict(self) -> dict[str, Any]:
        return {
            "club_id": self.club_id,
            "counts": {
                "players": len(self.players),
                "sessions": len(self.sessions),
                "events": len(self.events),
                "rejected": len(self.rejected),
                "degraded_sessions": self.degraded_sessions_count,
            },
            "reject_ratio": self.reject_ratio,
            "quality_gate_ok": self.quality_gate_ok,
            "players": [asdict(p) for p in self.players],
            "sessions": [asdict(s) for s in self.sessions],
            "events": [asdict(e) for e in self.events],
            "rejected": [asdict(r) for r in self.rejected],
        }


def load_thresholds(thresholds_path: Path | None = None) -> dict[str, Any]:
    merged: dict[str, Any] = {
        "pilot_window": {
            **DEFAULT_THRESHOLDS["pilot_window"],
            "source_confidence_weights": dict(
                DEFAULT_THRESHOLDS["pilot_window"]["source_confidence_weights"]
            ),
        },
        "workload": dict(DEFAULT_THRESHOLDS["workload"]),
        "tactical_diagnostics": dict(DEFAULT_THRESHOLDS["tactical_diagnostics"]),
        "video_processing": dict(DEFAULT_THRESHOLDS["video_processing"]),
        "retention": dict(DEFAULT_THRESHOLDS["retention"]),
        "data_quality": dict(DEFAULT_THRESHOLDS["data_quality"]),
    }

    if thresholds_path is None or not thresholds_path.exists():
        return merged

    with thresholds_path.open("r", encoding="utf-8") as handle:
        loaded = json.load(handle)

    if not isinstance(loaded, dict):
        return merged

    for section_key in ("workload", "tactical_diagnostics", "video_processing", "retention", "data_quality"):
        section_val = loaded.get(section_key)
        if isinstance(section_val, dict):
            merged[section_key].update(section_val)

    pilot_val = loaded.get("pilot_window")
    if isinstance(pilot_val, dict):
        for k, v in pilot_val.items():
            if k != "source_confidence_weights":
                merged["pilot_window"][k] = v
        weights_val = pilot_val.get("source_confidence_weights")
        if isinstance(weights_val, dict):
            merged["pilot_window"]["source_confidence_weights"].update(weights_val)

    return merged


def _parse_bool(val: Any, default: bool = False) -> bool:
    if isinstance(val, bool):
        return val
    if val is None:
        return default
    s = str(val).strip().lower()
    if s in {"1", "true", "yes", "oui", "y", "vrai"}:
        return True
    if s in {"0", "false", "no", "non", "n", "faux", ""}:
        return False
    return default


def _parse_secondary_positions(val: Any) -> list[str]:
    if isinstance(val, list):
        raw_items = val
    elif val is None:
        raw_items = []
    else:
        raw_items = str(val).replace("|", ";").replace(",", ";").split(";")
    return [item.strip() for item in raw_items if str(item).strip()][:8]


def _read_rows_bounded(file_path: Path, max_rows: int = MAX_INGEST_ROWS) -> list[dict[str, Any]]:
    if not file_path.exists() or not file_path.is_file():
        return []
    suffix = file_path.suffix.lower()
    rows: list[dict[str, Any]] = []
    if suffix == ".json":
        with file_path.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
        if isinstance(data, list):
            items = data[:max_rows]
        elif isinstance(data, dict) and isinstance(data.get("records"), list):
            items = data["records"][:max_rows]
        else:
            raise ValueError(f"Structure JSON non supportée dans {file_path.name}")
        for idx, item in enumerate(items, start=1):
            if isinstance(item, dict):
                rows.append(item)
            else:
                raise ValueError(f"Ligne {idx} non objet dans {file_path.name}")
        return rows

    if suffix == ".csv":
        with file_path.open("r", encoding="utf-8", newline="") as handle:
            reader = csv.DictReader(handle)
            for idx, row in enumerate(reader, start=1):
                if idx > max_rows:
                    break
                rows.append(dict(row))
        return rows

    raise ValueError(f"Format non supporté pour {file_path.name} (attendu .json ou .csv)")


def _resolve_source_and_confidence(
    raw_source: Any,
    session_type: str,
    has_video: bool,
    allow_missing_video: bool,
    weights: dict[str, float],
) -> tuple[DataSourceType, float, bool]:
    """
    Détermine la source canonique et le poids de confiance.
    Retourne (source_type, confidence_weight, is_degraded_no_video).
    """
    normalized_source = str(raw_source or "").strip().lower()
    valid_sources = {item.value: item for item in DataSourceType}

    if not has_video:
        if not allow_missing_video:
            raise ValueError("Vidéo manquante et allow_missing_video=False dans la configuration.")
        if normalized_source == DataSourceType.MANUAL_ENTRY_ONLY.value:
            src = DataSourceType.MANUAL_ENTRY_ONLY
        else:
            src = DataSourceType.STAFF_MATCH_REVIEW_NO_VIDEO
        weight = float(weights.get(src.value, 0.65))
        return src, weight, True

    if normalized_source in valid_sources:
        src = valid_sources[normalized_source]
    elif session_type == "training":
        src = DataSourceType.VIDEO_TAGGED_KEY_TRAINING
    else:
        src = DataSourceType.VIDEO_TAGGED_MATCH

    weight = float(weights.get(src.value, 1.0))
    return src, weight, False


def normalize_inputs(
    incoming_dir: Path,
    thresholds_path: Path | None = None,
    club_id: str = "default_club",
    max_rows: int = MAX_INGEST_ROWS,
    max_seconds: float = MAX_INGEST_SECONDS,
) -> IngestionBundle:
    """
    Normalise les fichiers d'entrée (rosters, matches, training) avec garde-fous temps et volume.
    Gère le mode dégradé sans vidéo de façon explicite et pondérée.
    """
    start_ts = time.monotonic()
    cfg = load_thresholds(thresholds_path)
    pilot_cfg = cfg.get("pilot_window", {})
    quality_cfg = cfg.get("data_quality", {})

    allow_missing_video = _parse_bool(pilot_cfg.get("allow_missing_video"), True)
    weights = pilot_cfg.get(
        "source_confidence_weights",
        DEFAULT_THRESHOLDS["pilot_window"]["source_confidence_weights"],
    )
    max_reject_ratio = float(quality_cfg.get("max_reject_ratio", 0.15))

    bundle = IngestionBundle(club_id=club_id)
    total_attempts = 0

    def timed_out() -> bool:
        return (time.monotonic() - start_ts) >= max_seconds

    # 1. Effectif / Joueurs (data/incoming/rosters)
    rosters_dir = incoming_dir / "rosters"
    if rosters_dir.exists():
        for file_path in sorted(rosters_dir.iterdir()):
            if timed_out() or len(bundle.players) >= max_rows:
                break
            if file_path.suffix.lower() not in {".json", ".csv"}:
                continue
            try:
                rows = _read_rows_bounded(file_path, max_rows=max_rows - len(bundle.players))
            except Exception as exc:
                bundle.rejected.append(RejectedRow(file_path.name, 0, str(exc)))
                continue

            for idx, row in enumerate(rows, start=1):
                if timed_out():
                    break
                total_attempts += 1
                try:
                    foot_raw = str(row.get("preferred_foot") or "droit").strip().lower()
                    foot = (
                        PreferredFoot(foot_raw)
                        if foot_raw in {e.value for e in PreferredFoot}
                        else PreferredFoot.DROIT
                    )

                    status_raw = str(row.get("status") or "disponible").strip().lower()
                    status = (
                        PlayerStatus(status_raw)
                        if status_raw in {e.value for e in PlayerStatus}
                        else PlayerStatus.DISPONIBLE
                    )

                    player = PlayerRecord(
                        player_id=row.get("player_id") or row.get("id") or "",
                        club_id=row.get("club_id") or club_id,
                        full_name=row.get("full_name") or row.get("name") or "",
                        primary_position=row.get("primary_position") or row.get("position") or "GEN",
                        secondary_positions=_parse_secondary_positions(
                            row.get("secondary_positions")
                        ),
                        preferred_foot=foot,
                        status=status,
                        minutes_14d=row.get("minutes_14d", 0.0),
                        workload_index=row.get("workload_index", 0.0),
                        injury_flag=_parse_bool(row.get("injury_flag"), False),
                        notes=row.get("notes", ""),
                    )
                    bundle.players.append(player)
                except Exception as exc:
                    bundle.rejected.append(RejectedRow(file_path.name, idx, str(exc)))

    # 2. Matchs et Séances (data/incoming/matches et data/incoming/training)
    session_sources = [
        ("match", incoming_dir / "matches"),
        ("training", incoming_dir / "training"),
    ]
    for s_type, s_dir in session_sources:
        if not s_dir.exists() or timed_out():
            continue
        for file_path in sorted(s_dir.iterdir()):
            if timed_out() or len(bundle.sessions) >= max_rows:
                break
            if file_path.suffix.lower() not in {".json", ".csv"}:
                continue
            try:
                rows = _read_rows_bounded(file_path, max_rows=max_rows - len(bundle.sessions))
            except Exception as exc:
                bundle.rejected.append(RejectedRow(file_path.name, 0, str(exc)))
                continue

            for idx, row in enumerate(rows, start=1):
                if timed_out():
                    break
                total_attempts += 1
                try:
                    has_video = _parse_bool(row.get("has_video"), False)
                    src_type, conf_weight, is_degraded = _resolve_source_and_confidence(
                        raw_source=row.get("source_type"),
                        session_type=s_type,
                        has_video=has_video,
                        allow_missing_video=allow_missing_video,
                        weights=weights,
                    )
                    notes_val = str(row.get("notes") or "").strip()
                    if is_degraded and "[MODE_DEGRADE_SANS_VIDEO]" not in notes_val:
                        notes_val = f"[MODE_DEGRADE_SANS_VIDEO] {notes_val}".strip()

                    session = MatchOrSessionRecord(
                        session_id=row.get("session_id")
                        or row.get("match_id")
                        or row.get("id")
                        or "",
                        club_id=row.get("club_id") or club_id,
                        session_type=s_type,
                        date_iso=row.get("date_iso") or row.get("date") or "",
                        opponent_or_focus=row.get("opponent_or_focus")
                        or row.get("opponent")
                        or row.get("focus")
                        or "Session",
                        formation=row.get("formation") or "",
                        goals_for=row.get("goals_for", 0),
                        goals_against=row.get("goals_against", 0),
                        has_video=has_video,
                        source_type=src_type,
                        confidence_weight=conf_weight,
                        notes=notes_val,
                    )
                    bundle.sessions.append(session)
                    if is_degraded:
                        bundle.degraded_sessions_count += 1

                    raw_events = row.get("events")
                    if isinstance(raw_events, list):
                        for ev_idx, ev in enumerate(raw_events[:200], start=1):
                            if not isinstance(ev, dict):
                                continue
                            cat_raw = (
                                str(ev.get("category") or "action_cle_joueur").strip().lower()
                            )
                            cat = (
                                EventCategory(cat_raw)
                                if cat_raw in {e.value for e in EventCategory}
                                else EventCategory.ACTION_CLE_JOUEUR
                            )
                            event_rec = VideoEventRecord(
                                event_id=ev.get("event_id") or f"{session.session_id}_ev_{ev_idx}",
                                session_id=session.session_id,
                                club_id=session.club_id,
                                timestamp_sec=ev.get("timestamp_sec", 0.0),
                                match_minute=ev.get("match_minute", 1),
                                category=cat,
                                player_id=ev.get("player_id") or "",
                                zone_tag=ev.get("zone_tag") or "",
                                outcome=ev.get("outcome") or "",
                                clip_path=ev.get("clip_path") or "",
                                confidence_weight=conf_weight,
                                notes=ev.get("notes") or "",
                            )
                            bundle.events.append(event_rec)
                except Exception as exc:
                    bundle.rejected.append(RejectedRow(file_path.name, idx, str(exc)))

    if total_attempts > 0:
        bundle.reject_ratio = round(len(bundle.rejected) / total_attempts, 4)
    else:
        bundle.reject_ratio = 0.0
    bundle.quality_gate_ok = bundle.reject_ratio <= max_reject_ratio
    return bundle


def write_normalized_bundle_atomic(bundle: IngestionBundle, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(bundle.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
