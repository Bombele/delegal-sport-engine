from __future__ import annotations

import json
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import Any


MAX_BATCH_RECORDS = 5000
MAX_STRING_LEN = 256
MAX_NOTES_LEN = 2000


class UserRole(str, Enum):
    ADMIN_SPORTIF = "admin_sportif"
    COACH_STAFF = "coach_staff"
    LECTURE = "lecture"


class PlayerStatus(str, Enum):
    DISPONIBLE = "disponible"
    INCERTAIN = "incertain"
    BLESSE = "blesse"
    SUSPENDU = "suspendu"
    INDISPONIBLE = "indisponible"


class PreferredFoot(str, Enum):
    DROIT = "droit"
    GAUCHE = "gauche"
    DEUX_PIEDS = "deux_pieds"


class DataSourceType(str, Enum):
    VIDEO_TAGGED_MATCH = "video_tagged_match"
    VIDEO_TAGGED_KEY_TRAINING = "video_tagged_key_training"
    STAFF_MATCH_REVIEW_NO_VIDEO = "staff_match_review_no_video"
    MANUAL_ENTRY_ONLY = "manual_entry_only"


class EventCategory(str, Enum):
    BUT_MARQUE = "but_marque"
    BUT_ENCAISSE = "but_encaisse"
    PERTE_DANGEREUSE = "perte_dangereuse"
    TRANSITION_OFFENSIVE = "transition_offensive"
    TRANSITION_DEFENSIVE = "transition_defensive"
    PHASE_ARRETEE = "phase_arrete"
    ACTION_CLE_JOUEUR = "action_cle_joueur"


class GapDomain(str, Enum):
    TACTIQUE = "tactique"
    PHYSIQUE_CHARGE = "physique_charge"
    EFFECTIF_DOUBLURE = "effectif_doublure"
    EFFICACITE_ZONE = "efficacite_zone"


class GapSeverity(str, Enum):
    FAIBLE = "faible"
    MODERE = "modere"
    CRITIQUE = "critique"


def _utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _clean_str(value: Any, max_len: int = MAX_STRING_LEN, field_name: str = "field") -> str:
    if value is None:
        return ""
    text = str(value).strip()
    if len(text) > max_len:
        raise ValueError(f"Champ '{field_name}' dépasse la longueur maximale autorisée ({max_len}).")
    return text


def _bounded_float(
    value: Any,
    min_val: float,
    max_val: float,
    field_name: str,
    default: float = 0.0,
) -> float:
    if value is None:
        return default
    num = float(value)
    if num < min_val or num > max_val:
        raise ValueError(f"Champ '{field_name}' hors bornes [{min_val}, {max_val}] : {num}")
    return round(num, 4)


def _bounded_int(
    value: Any,
    min_val: int,
    max_val: int,
    field_name: str,
    default: int = 0,
) -> int:
    if value is None:
        return default
    num = int(value)
    if num < min_val or num > max_val:
        raise ValueError(f"Champ '{field_name}' hors bornes [{min_val}, {max_val}] : {num}")
    return num


@dataclass
class AccessProfile:
    user_id: str
    full_name: str
    role: UserRole = UserRole.LECTURE
    club_id: str = "default_club"
    active: bool = True

    def __post_init__(self) -> None:
        self.user_id = _clean_str(self.user_id, 128, "user_id")
        self.full_name = _clean_str(self.full_name, 128, "full_name")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.role = UserRole(self.role)
        if not self.user_id:
            raise ValueError("user_id est obligatoire.")


@dataclass
class PlayerRecord:
    player_id: str
    club_id: str
    full_name: str
    primary_position: str
    secondary_positions: list[str] = field(default_factory=list)
    preferred_foot: PreferredFoot = PreferredFoot.DROIT
    status: PlayerStatus = PlayerStatus.DISPONIBLE
    minutes_14d: float = 0.0
    workload_index: float = 0.0
    injury_flag: bool = False
    notes: str = ""

    def __post_init__(self) -> None:
        self.player_id = _clean_str(self.player_id, 128, "player_id")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.full_name = _clean_str(self.full_name, 128, "full_name")
        self.primary_position = _clean_str(self.primary_position, 64, "primary_position")
        self.secondary_positions = [
            _clean_str(pos, 64, "secondary_positions[]")
            for pos in (self.secondary_positions or [])[:8]
            if _clean_str(pos, 64, "secondary_positions[]")
        ]
        self.preferred_foot = PreferredFoot(self.preferred_foot)
        self.status = PlayerStatus(self.status)
        self.minutes_14d = _bounded_float(self.minutes_14d, 0.0, 2000.0, "minutes_14d", 0.0)
        self.workload_index = _bounded_float(self.workload_index, 0.0, 100.0, "workload_index", 0.0)
        self.injury_flag = bool(self.injury_flag)
        self.notes = _clean_str(self.notes, MAX_NOTES_LEN, "notes")
        if not self.player_id or not self.full_name:
            raise ValueError("player_id et full_name sont obligatoires.")


@dataclass
class MatchOrSessionRecord:
    session_id: str
    club_id: str
    session_type: str
    date_iso: str
    opponent_or_focus: str
    formation: str = ""
    goals_for: int = 0
    goals_against: int = 0
    has_video: bool = False
    source_type: DataSourceType = DataSourceType.STAFF_MATCH_REVIEW_NO_VIDEO
    confidence_weight: float = 0.65
    notes: str = ""

    def __post_init__(self) -> None:
        self.session_id = _clean_str(self.session_id, 128, "session_id")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.session_type = _clean_str(self.session_type, 32, "session_type").lower()
        if self.session_type not in {"match", "training"}:
            raise ValueError("session_type doit être 'match' ou 'training'.")
        self.date_iso = _clean_str(self.date_iso, 64, "date_iso")
        self.opponent_or_focus = _clean_str(self.opponent_or_focus, 160, "opponent_or_focus")
        self.formation = _clean_str(self.formation, 32, "formation")
        self.goals_for = _bounded_int(self.goals_for, 0, 50, "goals_for", 0)
        self.goals_against = _bounded_int(self.goals_against, 0, 50, "goals_against", 0)
        self.has_video = bool(self.has_video)
        self.source_type = DataSourceType(self.source_type)
        self.confidence_weight = _bounded_float(
            self.confidence_weight, 0.0, 1.0, "confidence_weight", 0.65
        )
        self.notes = _clean_str(self.notes, MAX_NOTES_LEN, "notes")
        if not self.session_id or not self.date_iso:
            raise ValueError("session_id et date_iso sont obligatoires.")


@dataclass
class VideoEventRecord:
    event_id: str
    session_id: str
    club_id: str
    timestamp_sec: float
    match_minute: int
    category: EventCategory
    player_id: str = ""
    zone_tag: str = ""
    outcome: str = ""
    clip_path: str = ""
    confidence_weight: float = 1.0
    notes: str = ""

    def __post_init__(self) -> None:
        self.event_id = _clean_str(self.event_id, 128, "event_id")
        self.session_id = _clean_str(self.session_id, 128, "session_id")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.timestamp_sec = _bounded_float(self.timestamp_sec, 0.0, 14400.0, "timestamp_sec", 0.0)
        self.match_minute = _bounded_int(self.match_minute, 0, 150, "match_minute", 1)
        self.category = EventCategory(self.category)
        self.player_id = _clean_str(self.player_id, 128, "player_id")
        self.zone_tag = _clean_str(self.zone_tag, 64, "zone_tag")
        self.outcome = _clean_str(self.outcome, 64, "outcome")
        self.clip_path = _clean_str(self.clip_path, 256, "clip_path")
        self.confidence_weight = _bounded_float(
            self.confidence_weight, 0.0, 1.0, "confidence_weight", 1.0
        )
        self.notes = _clean_str(self.notes, MAX_NOTES_LEN, "notes")
        if not self.event_id or not self.session_id:
            raise ValueError("event_id et session_id sont obligatoires.")


@dataclass
class DiagnosticGapRecord:
    gap_id: str
    club_id: str
    domain: GapDomain
    severity: GapSeverity
    title: str
    evidence_count: int
    confidence_score: float
    target_position: str = ""
    training_action: str = ""
    recruitment_needed: bool = False
    validated_by_coach: bool = False

    def __post_init__(self) -> None:
        self.gap_id = _clean_str(self.gap_id, 128, "gap_id")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.domain = GapDomain(self.domain)
        self.severity = GapSeverity(self.severity)
        self.title = _clean_str(self.title, 180, "title")
        self.evidence_count = _bounded_int(self.evidence_count, 0, 100000, "evidence_count", 0)
        self.confidence_score = _bounded_float(
            self.confidence_score, 0.0, 1.0, "confidence_score", 0.5
        )
        self.target_position = _clean_str(self.target_position, 64, "target_position")
        self.training_action = _clean_str(self.training_action, 512, "training_action")
        self.recruitment_needed = bool(self.recruitment_needed)
        self.validated_by_coach = bool(self.validated_by_coach)
        if not self.gap_id or not self.title:
            raise ValueError("gap_id et title sont obligatoires.")


@dataclass
class RecruitmentCandidateRecord:
    candidate_id: str
    club_id: str
    full_name: str
    position: str
    current_club_or_level: str
    fit_score: float
    linked_gap_id: str = ""
    status: str = "shortlisted"
    notes: str = ""

    def __post_init__(self) -> None:
        self.candidate_id = _clean_str(self.candidate_id, 128, "candidate_id")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        self.full_name = _clean_str(self.full_name, 128, "full_name")
        self.position = _clean_str(self.position, 64, "position")
        self.current_club_or_level = _clean_str(
            self.current_club_or_level, 128, "current_club_or_level"
        )
        self.fit_score = _bounded_float(self.fit_score, 0.0, 100.0, "fit_score", 0.0)
        self.linked_gap_id = _clean_str(self.linked_gap_id, 128, "linked_gap_id")
        self.status = _clean_str(self.status, 64, "status")
        self.notes = _clean_str(self.notes, MAX_NOTES_LEN, "notes")
        if not self.candidate_id or not self.full_name:
            raise ValueError("candidate_id et full_name sont obligatoires.")


@dataclass
class DelegalSportPayload:
    schema_version: str = "1.0.0"
    generated_at_utc: str = field(default_factory=_utc_now_iso)
    club_id: str = "default_club"
    players: list[PlayerRecord] = field(default_factory=list)
    sessions: list[MatchOrSessionRecord] = field(default_factory=list)
    events: list[VideoEventRecord] = field(default_factory=list)
    gaps: list[DiagnosticGapRecord] = field(default_factory=list)
    candidates: list[RecruitmentCandidateRecord] = field(default_factory=list)
    audit_users: list[AccessProfile] = field(default_factory=list)

    def __post_init__(self) -> None:
        self.schema_version = _clean_str(self.schema_version, 32, "schema_version")
        self.generated_at_utc = _clean_str(self.generated_at_utc, 64, "generated_at_utc")
        self.club_id = _clean_str(self.club_id, 128, "club_id")
        for collection_name, items in (
            ("players", self.players),
            ("sessions", self.sessions),
            ("events", self.events),
            ("gaps", self.gaps),
            ("candidates", self.candidates),
            ("audit_users", self.audit_users),
        ):
            if len(items) > MAX_BATCH_RECORDS:
                raise ValueError(
                    f"Collection '{collection_name}' dépasse la limite bornée ({MAX_BATCH_RECORDS})."
                )

    def to_dict(self) -> dict[str, Any]:
        raw = asdict(self)
        for p in raw["players"]:
            p["preferred_foot"] = (
                p["preferred_foot"].value if isinstance(p["preferred_foot"], Enum) else p["preferred_foot"]
            )
            p["status"] = p["status"].value if isinstance(p["status"], Enum) else p["status"]
        for s in raw["sessions"]:
            s["source_type"] = (
                s["source_type"].value if isinstance(s["source_type"], Enum) else s["source_type"]
            )
        for e in raw["events"]:
            e["category"] = e["category"].value if isinstance(e["category"], Enum) else e["category"]
        for g in raw["gaps"]:
            g["domain"] = g["domain"].value if isinstance(g["domain"], Enum) else g["domain"]
            g["severity"] = g["severity"].value if isinstance(g["severity"], Enum) else g["severity"]
        for u in raw["audit_users"]:
            u["role"] = u["role"].value if isinstance(u["role"], Enum) else u["role"]
        return raw

    def to_json(self, indent: int = 2) -> str:
        return json.dumps(self.to_dict(), ensure_ascii=False, indent=indent)

    def write_atomic_json(self, target_path: Path) -> Path:
        target_path.parent.mkdir(parents=True, exist_ok=True)
        tmp_path = target_path.with_name(f".{target_path.name}.tmp")
        payload_str = self.to_json(indent=2)
        with tmp_path.open("w", encoding="utf-8") as handle:
            handle.write(payload_str)
            handle.flush()
        tmp_path.replace(target_path)
        return target_path
