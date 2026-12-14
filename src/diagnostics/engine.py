from __future__ import annotations

import hashlib
import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import (
    DiagnosticGapRecord,
    EventCategory,
    GapDomain,
    GapSeverity,
    MAX_BATCH_RECORDS,
    PlayerStatus,
)
from src.ingestion.normalizer import DEFAULT_THRESHOLDS, load_thresholds
from src.reconciliation.engine import ReconciledState


MAX_DIAG_ITEMS = MAX_BATCH_RECORDS
MAX_DIAG_SECONDS = 30.0
MAX_GAPS_GENERATED = 200


@dataclass
class DiagnosticsReport:
    club_id: str
    gaps: list[DiagnosticGapRecord] = field(default_factory=list)
    training_priorities: list[str] = field(default_factory=list)
    recruitment_triggers: list[str] = field(default_factory=list)
    weighted_confidence_avg: float = 0.0
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        return {
            "club_id": self.club_id,
            "summary": {
                "gaps_count": len(self.gaps),
                "training_priorities_count": len(self.training_priorities),
                "recruitment_triggers_count": len(self.recruitment_triggers),
                "weighted_confidence_avg": self.weighted_confidence_avg,
                "timed_out": self.timed_out,
            },
            "gaps": [asdict(g) for g in self.gaps],
            "training_priorities": list(self.training_priorities),
            "recruitment_triggers": list(self.recruitment_triggers),
        }


def _make_gap_id(club_id: str, domain: str, key: str) -> str:
    digest = hashlib.sha256(f"{club_id}:{domain}:{key}".encode("utf-8")).hexdigest()[:10]
    return f"gap_{domain[:4]}_{digest}"


def _severity_from_count(count: int, min_threshold: int) -> GapSeverity:
    if count >= max(min_threshold * 3, min_threshold + 4):
        return GapSeverity.CRITIQUE
    if count >= max(min_threshold + 1, 2):
        return GapSeverity.MODERE
    return GapSeverity.FAIBLE


def run_diagnostics(
    state: ReconciledState,
    thresholds_path: Path | None = None,
    max_items: int = MAX_DIAG_ITEMS,
    max_seconds: float = MAX_DIAG_SECONDS,
) -> DiagnosticsReport:
    """
    Croise effectif, séances, événements et alertes de charge pour produire des lacunes,
    axes d'entraînement et déclencheurs de recrutement de façon bornée.
    """
    start_ts = time.monotonic()
    cfg = load_thresholds(thresholds_path)
    tac_cfg = cfg.get("tactical_diagnostics", DEFAULT_THRESHOLDS["tactical_diagnostics"])
    late_start_min = int(tac_cfg.get("late_goal_window_start_min", 75))
    min_events_alert = max(1, int(tac_cfg.get("min_events_for_gap_alert", 3)))

    report = DiagnosticsReport(
        club_id=state.club_id,
        weighted_confidence_avg=state.weighted_confidence_avg,
    )

    def timed_out() -> bool:
        return (time.monotonic() - start_ts) >= max_seconds

    def add_gap(gap: DiagnosticGapRecord) -> None:
        if len(report.gaps) < MAX_GAPS_GENERATED:
            report.gaps.append(gap)
            if gap.training_action and gap.training_action not in report.training_priorities:
                report.training_priorities.append(gap.training_action)
            if gap.recruitment_needed:
                trigger = f"{gap.target_position or 'POSTE_A_DEFINIR'}: {gap.title}"
                if trigger not in report.recruitment_triggers:
                    report.recruitment_triggers.append(trigger)

    base_conf = max(0.25, min(1.0, state.weighted_confidence_avg if state.weighted_confidence_avg > 0 else 0.65))

    # 1. Lacunes tactiques & fin de match / pertes dangereuses
    late_conceded = 0
    dangerous_losses = 0
    zone_counts: dict[str, int] = {}

    for ev in (state.events or [])[:max_items]:
        if timed_out():
            report.timed_out = True
            break
        if ev.category == EventCategory.BUT_ENCAISSE and ev.match_minute >= late_start_min:
            late_conceded += 1
        elif ev.category == EventCategory.PERTE_DANGEREUSE:
            dangerous_losses += 1
            z = (ev.zone_tag or "zone_non_specifiee").strip()
            zone_counts[z] = zone_counts.get(z, 0) + 1

    if late_conceded >= min_events_alert and not timed_out():
        add_gap(
            DiagnosticGapRecord(
                gap_id=_make_gap_id(state.club_id, "tactique", "late_goals"),
                club_id=state.club_id,
                domain=GapDomain.TACTIQUE,
                severity=_severity_from_count(late_conceded, min_events_alert),
                title=f"Buts encaissés en fin de match (>= {late_start_min}e min)",
                evidence_count=late_conceded,
                confidence_score=round(min(1.0, base_conf + 0.1), 4),
                target_position="DEF/MIL",
                training_action="Séquences bloc bas/médian sous fatigue (75'-90') et gestion des transitions défensives.",
                recruitment_needed=late_conceded >= (min_events_alert * 2),
                validated_by_coach=False,
            )
        )

    if dangerous_losses >= min_events_alert and not timed_out():
        add_gap(
            DiagnosticGapRecord(
                gap_id=_make_gap_id(state.club_id, "tactique", "dangerous_losses"),
                club_id=state.club_id,
                domain=GapDomain.TACTIQUE,
                severity=_severity_from_count(dangerous_losses, min_events_alert),
                title="Pertes de balle dangereuses récurrentes",
                evidence_count=dangerous_losses,
                confidence_score=round(base_conf, 4),
                target_position="MIL/DEF",
                training_action="Jeux de position sous pression et circuits de sortie de balle propres.",
                recruitment_needed=False,
                validated_by_coach=False,
            )
        )

    for zone_name, z_count in sorted(zone_counts.items(), key=lambda x: x[1], reverse=True)[:5]:
        if timed_out():
            report.timed_out = True
            break
        if z_count >= min_events_alert and zone_name != "zone_non_specifiee":
            add_gap(
                DiagnosticGapRecord(
                    gap_id=_make_gap_id(state.club_id, "zone", zone_name),
                    club_id=state.club_id,
                    domain=GapDomain.EFFICACITE_ZONE,
                    severity=_severity_from_count(z_count, min_events_alert),
                    title=f"Vulnérabilité répétée dans la zone : {zone_name}",
                    evidence_count=z_count,
                    confidence_score=round(base_conf, 4),
                    target_position=zone_name,
                    training_action=f"Travail ciblé d'occupation et de couverture sur la zone {zone_name}.",
                    recruitment_needed=False,
                    validated_by_coach=False,
                )
            )

    # 2. Lacunes charge & fatigue effectif
    critical_workload = [w for w in (state.workload_alerts or [])[:max_items] if w.risk_level == "critique"]
    if critical_workload and not timed_out():
        add_gap(
            DiagnosticGapRecord(
                gap_id=_make_gap_id(state.club_id, "charge", "critical_fatigue"),
                club_id=state.club_id,
                domain=GapDomain.PHYSIQUE_CHARGE,
                severity=GapSeverity.CRITIQUE if len(critical_workload) >= 2 else GapSeverity.MODERE,
                title=f"Surcharge ou blessure active sur {len(critical_workload)} joueur(s)",
                evidence_count=len(critical_workload),
                confidence_score=0.95,
                target_position=critical_workload[0].primary_position or "EFFECTIF",
                training_action="Rotation d'effectif, adaptation de charge individualisée et prévention musculaire.",
                recruitment_needed=len(critical_workload) >= 3,
                validated_by_coach=False,
            )
        )

    # 3. Lacunes effectif / manque de doublure par poste
    available_by_pos: dict[str, int] = {}
    for p in (state.players or [])[:max_items]:
        if timed_out():
            report.timed_out = True
            break
        pos = (p.primary_position or "GEN").strip().upper()
        if p.status == PlayerStatus.DISPONIBLE and not p.injury_flag:
            available_by_pos[pos] = available_by_pos.get(pos, 0) + 1
        else:
            available_by_pos.setdefault(pos, 0)

    for pos, avail_count in sorted(available_by_pos.items()):
        if timed_out():
            report.timed_out = True
            break
        if avail_count <= 1:
            add_gap(
                DiagnosticGapRecord(
                    gap_id=_make_gap_id(state.club_id, "doublure", pos),
                    club_id=state.club_id,
                    domain=GapDomain.EFFECTIF_DOUBLURE,
                    severity=GapSeverity.CRITIQUE if avail_count == 0 else GapSeverity.MODERE,
                    title=f"Manque de doublure disponible au poste {pos} ({avail_count} dispo)",
                    evidence_count=max(1, 2 - avail_count),
                    confidence_score=0.9,
                    target_position=pos,
                    training_action=f"Polyvalence d'un joueur d'effectif sur le poste {pos} en séance.",
                    recruitment_needed=True,
                    validated_by_coach=False,
                )
            )

    return report


def write_diagnostics_report_atomic(report: DiagnosticsReport, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(report.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
