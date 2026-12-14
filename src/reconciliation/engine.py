from __future__ import annotations

import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import (
    MAX_BATCH_RECORDS,
    MatchOrSessionRecord,
    PlayerRecord,
    PlayerStatus,
    VideoEventRecord,
)
from src.ingestion.normalizer import DEFAULT_THRESHOLDS, IngestionBundle, load_thresholds


MAX_RECONCILE_ITEMS = MAX_BATCH_RECORDS
MAX_RECONCILE_SECONDS = 30.0


@dataclass
class WorkloadAlert:
    player_id: str
    full_name: str
    primary_position: str
    minutes_14d: float
    workload_index: float
    risk_level: str  # "normal", "vigilance", "critique"
    reason: str


@dataclass
class ReconciledState:
    club_id: str
    players: list[PlayerRecord] = field(default_factory=list)
    sessions: list[MatchOrSessionRecord] = field(default_factory=list)
    events: list[VideoEventRecord] = field(default_factory=list)
    workload_alerts: list[WorkloadAlert] = field(default_factory=list)
    weighted_confidence_avg: float = 0.0
    duplicate_players_merged: int = 0
    duplicate_sessions_merged: int = 0
    unlinked_events_count: int = 0
    degraded_sessions_count: int = 0

    def to_dict(self) -> dict[str, Any]:
        return {
            "club_id": self.club_id,
            "summary": {
                "players_count": len(self.players),
                "sessions_count": len(self.sessions),
                "events_count": len(self.events),
                "workload_alerts_count": len(self.workload_alerts),
                "weighted_confidence_avg": self.weighted_confidence_avg,
                "duplicate_players_merged": self.duplicate_players_merged,
                "duplicate_sessions_merged": self.duplicate_sessions_merged,
                "unlinked_events_count": self.unlinked_events_count,
                "degraded_sessions_count": self.degraded_sessions_count,
            },
            "players": [asdict(p) for p in self.players],
            "sessions": [asdict(s) for s in self.sessions],
            "events": [asdict(e) for e in self.events],
            "workload_alerts": [asdict(w) for w in self.workload_alerts],
        }


def _merge_player(existing: PlayerRecord, incoming: PlayerRecord) -> PlayerRecord:
    """Fusionne deux entrées d'un même joueur sans perdre d'information ni dépasser les bornes."""
    merged_sec = list(dict.fromkeys((existing.secondary_positions or []) + (incoming.secondary_positions or [])))[:8]
    max_minutes = round(max(existing.minutes_14d, incoming.minutes_14d), 4)
    max_workload = round(max(existing.workload_index, incoming.workload_index), 4)
    injury_flag = bool(existing.injury_flag or incoming.injury_flag)

    # Priorité de statut si blessure ou indisponibilité déclarée
    status_priority = {
        PlayerStatus.BLESSE: 4,
        PlayerStatus.INDISPONIBLE: 3,
        PlayerStatus.SUSPENDU: 2,
        PlayerStatus.INCERTAIN: 1,
        PlayerStatus.DISPONIBLE: 0,
    }
    chosen_status = (
        incoming.status
        if status_priority.get(incoming.status, 0) > status_priority.get(existing.status, 0)
        else existing.status
    )
    if injury_flag and chosen_status == PlayerStatus.DISPONIBLE:
        chosen_status = PlayerStatus.INCERTAIN

    notes_parts = [part for part in (existing.notes, incoming.notes) if part]
    combined_notes = " | ".join(dict.fromkeys(notes_parts))[:2000]

    return PlayerRecord(
        player_id=existing.player_id,
        club_id=existing.club_id or incoming.club_id,
        full_name=incoming.full_name or existing.full_name,
        primary_position=incoming.primary_position or existing.primary_position,
        secondary_positions=merged_sec,
        preferred_foot=incoming.preferred_foot or existing.preferred_foot,
        status=chosen_status,
        minutes_14d=max_minutes,
        workload_index=max_workload,
        injury_flag=injury_flag,
        notes=combined_notes,
    )


def _merge_session(existing: MatchOrSessionRecord, incoming: MatchOrSessionRecord) -> MatchOrSessionRecord:
    """Fusionne deux entrées d'une même séance/match en conservant la meilleure confiance et l'état vidéo."""
    has_video = bool(existing.has_video or incoming.has_video)
    if incoming.confidence_weight > existing.confidence_weight:
        chosen_src = incoming.source_type
        chosen_conf = incoming.confidence_weight
    else:
        chosen_src = existing.source_type
        chosen_conf = existing.confidence_weight

    notes_parts = [part for part in (existing.notes, incoming.notes) if part]
    if has_video:
        notes_parts = [n.replace("[MODE_DEGRADE_SANS_VIDEO]", "").strip() for n in notes_parts]
    combined_notes = " | ".join(dict.fromkeys([n for n in notes_parts if n]))[:2000]

    return MatchOrSessionRecord(
        session_id=existing.session_id,
        club_id=existing.club_id or incoming.club_id,
        session_type=existing.session_type,
        date_iso=incoming.date_iso or existing.date_iso,
        opponent_or_focus=incoming.opponent_or_focus or existing.opponent_or_focus,
        formation=incoming.formation or existing.formation,
        goals_for=max(existing.goals_for, incoming.goals_for),
        goals_against=max(existing.goals_against, incoming.goals_against),
        has_video=has_video,
        source_type=chosen_src,
        confidence_weight=chosen_conf,
        notes=combined_notes,
    )


def _evaluate_workload(player: PlayerRecord, workload_cfg: dict[str, Any]) -> WorkloadAlert:
    max_min_14d = float(workload_cfg.get("max_minutes_14d", 270.0))
    high_fatigue_min_14d = float(workload_cfg.get("high_fatigue_minutes_14d", 220.0))
    max_wl_index = float(workload_cfg.get("max_workload_index", 85.0))

    reasons: list[str] = []
    risk = "normal"

    if player.injury_flag or player.status == PlayerStatus.BLESSE:
        risk = "critique"
        reasons.append("blessure ou statut blessé actif")
    if player.minutes_14d >= max_min_14d or player.workload_index >= max_wl_index:
        risk = "critique"
        reasons.append(f"dépassement seuil charge (min_14d={player.minutes_14d}, idx={player.workload_index})")
    elif player.minutes_14d >= high_fatigue_min_14d or player.workload_index >= (max_wl_index * 0.8):
        if risk != "critique":
            risk = "vigilance"
        reasons.append(f"vigilance fatigue (min_14d={player.minutes_14d}, idx={player.workload_index})")

    if not reasons:
        reasons.append("charge dans les bornes normales")

    return WorkloadAlert(
        player_id=player.player_id,
        full_name=player.full_name,
        primary_position=player.primary_position,
        minutes_14d=player.minutes_14d,
        workload_index=player.workload_index,
        risk_level=risk,
        reason="; ".join(reasons),
    )


def reconcile_bundle(
    bundle: IngestionBundle,
    thresholds_path: Path | None = None,
    max_items: int = MAX_RECONCILE_ITEMS,
    max_seconds: float = MAX_RECONCILE_SECONDS,
) -> ReconciledState:
    """
    Réconcilie joueurs, séances et événements, calcule la confiance moyenne pondérée
    et génère les alertes de charge/fatigue de façon bornée.
    """
    start_ts = time.monotonic()
    cfg = load_thresholds(thresholds_path)
    workload_cfg = cfg.get("workload", DEFAULT_THRESHOLDS["workload"])

    state = ReconciledState(club_id=bundle.club_id)
    player_map: dict[str, PlayerRecord] = {}
    session_map: dict[str, MatchOrSessionRecord] = {}

    def timed_out() -> bool:
        return (time.monotonic() - start_ts) >= max_seconds

    # 1. Réconciliation effectif
    for p in (bundle.players or [])[:max_items]:
        if timed_out():
            break
        key = p.player_id.strip().lower()
        if key in player_map:
            player_map[key] = _merge_player(player_map[key], p)
            state.duplicate_players_merged += 1
        else:
            player_map[key] = p

    state.players = list(player_map.values())

    # 2. Réconciliation séances / matchs
    for s in (bundle.sessions or [])[:max_items]:
        if timed_out():
            break
        key = s.session_id.strip().lower()
        if key in session_map:
            session_map[key] = _merge_session(session_map[key], s)
            state.duplicate_sessions_merged += 1
        else:
            session_map[key] = s

    state.sessions = list(session_map.values())
    state.degraded_sessions_count = sum(1 for s in state.sessions if not s.has_video)

    # 3. Rattachement événements aux séances et pondération confiance
    valid_session_keys = {s.session_id.strip().lower() for s in state.sessions}
    conf_weights: list[float] = []

    for s in state.sessions:
        conf_weights.append(float(s.confidence_weight))

    for ev in (bundle.events or [])[:max_items]:
        if timed_out():
            break
        s_key = ev.session_id.strip().lower()
        if s_key not in valid_session_keys:
            state.unlinked_events_count += 1
            continue
        state.events.append(ev)
        conf_weights.append(float(ev.confidence_weight))

    if conf_weights:
        state.weighted_confidence_avg = round(sum(conf_weights) / len(conf_weights), 4)
    else:
        state.weighted_confidence_avg = 0.0

    # 4. Évaluation charge et fatigue
    for p in state.players:
        if timed_out():
            break
        alert = _evaluate_workload(p, workload_cfg)
        if alert.risk_level in {"vigilance", "critique"}:
            state.workload_alerts.append(alert)

    return state


def write_reconciled_state_atomic(state: ReconciledState, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(state.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
