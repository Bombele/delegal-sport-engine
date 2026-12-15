from __future__ import annotations

import hashlib
import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import (
    GapSeverity,
    MAX_BATCH_RECORDS,
    RecruitmentCandidateRecord,
)
from src.diagnostics.engine import DiagnosticsReport


MAX_RECRUITMENT_ITEMS = MAX_BATCH_RECORDS
MAX_RECRUITMENT_SECONDS = 30.0
MAX_CANDIDATES_OUTPUT = 100


@dataclass
class RecruitmentNeed:
    need_id: str
    club_id: str
    linked_gap_id: str
    position: str
    priority: str  # "haute", "moyenne", "basse"
    profile_summary: str
    confidence_score: float


@dataclass
class RecruitmentPlan:
    club_id: str
    needs: list[RecruitmentNeed] = field(default_factory=list)
    candidates: list[RecruitmentCandidateRecord] = field(default_factory=list)
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        return {
            "club_id": self.club_id,
            "summary": {
                "needs_count": len(self.needs),
                "candidates_count": len(self.candidates),
                "timed_out": self.timed_out,
            },
            "needs": [asdict(n) for n in self.needs],
            "candidates": [asdict(c) for c in self.candidates],
        }


def _normalize_pos(pos: str) -> str:
    return (pos or "GEN").strip().upper()


def _positions_match(need_pos: str, cand_pos: str, secondary_positions: list[str] | None = None) -> tuple[bool, float]:
    n_pos = _normalize_pos(need_pos)
    c_pos = _normalize_pos(cand_pos)
    sec_list = [_normalize_pos(p) for p in (secondary_positions or []) if str(p).strip()]

    if n_pos == "GEN" or not n_pos:
        return True, 0.5
    if n_pos == c_pos:
        return True, 1.0
    if "/" in n_pos and c_pos in {part.strip() for part in n_pos.split("/")}:
        return True, 0.85
    if n_pos in sec_list:
        return True, 0.75
    if "/" in n_pos and any(part.strip() in sec_list for part in n_pos.split("/")):
        return True, 0.65
    return False, 0.0


def build_recruitment_plan(
    report: DiagnosticsReport,
    prospect_profiles: list[dict[str, Any]] | None = None,
    max_items: int = MAX_RECRUITMENT_ITEMS,
    max_seconds: float = MAX_RECRUITMENT_SECONDS,
) -> RecruitmentPlan:
    """
    Transforme les lacunes nécessitant un recrutement en besoins structurés et évalue
    les profils candidats de façon bornée en temps et en volume.
    """
    start_ts = time.monotonic()
    plan = RecruitmentPlan(club_id=report.club_id)

    def timed_out() -> bool:
        return (time.monotonic() - start_ts) >= max_seconds

    # 1. Extraction des besoins depuis les lacunes marquées recruitment_needed
    for gap in (report.gaps or [])[:max_items]:
        if timed_out():
            plan.timed_out = True
            break
        if not gap.recruitment_needed:
            continue

        pos = _normalize_pos(gap.target_position or "GEN")
        if gap.severity == GapSeverity.CRITIQUE:
            prio = "haute"
        elif gap.severity == GapSeverity.MODERE:
            prio = "moyenne"
        else:
            prio = "basse"

        digest = hashlib.sha256(f"{report.club_id}:{gap.gap_id}:{pos}".encode("utf-8")).hexdigest()[:10]
        need_id = f"need_{digest}"
        summary = (
            f"Compensar '{gap.title}' sur le poste {pos} "
            f"(preuve={gap.evidence_count}, axe={gap.training_action or 'intégration tactique'})"
        )
        plan.needs.append(
            RecruitmentNeed(
                need_id=need_id,
                club_id=report.club_id,
                linked_gap_id=gap.gap_id,
                position=pos,
                priority=prio,
                profile_summary=summary[:512],
                confidence_score=gap.confidence_score,
            )
        )

    # 2. Évaluation et scoring borné des candidats externes fournis
    raw_prospects = (prospect_profiles or [])[:max_items]
    for idx, raw in enumerate(raw_prospects, start=1):
        if timed_out():
            plan.timed_out = True
            break
        if len(plan.candidates) >= MAX_CANDIDATES_OUTPUT:
            break
        if not isinstance(raw, dict):
            continue

        full_name = str(raw.get("full_name") or raw.get("name") or f"Candidat_{idx}").strip()
        cand_pos = _normalize_pos(str(raw.get("position") or raw.get("primary_position") or "GEN"))
        sec_pos_raw = raw.get("secondary_positions") or []
        sec_pos = (
            sec_pos_raw
            if isinstance(sec_pos_raw, list)
            else [p.strip() for p in str(sec_pos_raw).replace("|", ";").replace(",", ";").split(";") if p.strip()]
        )
        level = str(raw.get("current_club_or_level") or raw.get("level") or "Non précisé").strip()
        availability_score = max(0.0, min(1.0, float(raw.get("availability_score", 0.75) or 0.75)))
        experience_score = max(0.0, min(1.0, float(raw.get("experience_score", 0.70) or 0.70)))

        best_need: RecruitmentNeed | None = None
        best_pos_factor = 0.0

        for need in plan.needs:
            matched, factor = _positions_match(need.position, cand_pos, sec_pos)
            if matched and factor >= best_pos_factor:
                best_pos_factor = factor
                best_need = need

        if best_need is not None:
            prio_bonus = 0.10 if best_need.priority == "haute" else (0.05 if best_need.priority == "moyenne" else 0.0)
            raw_score = ((best_pos_factor * 0.55) + (experience_score * 0.25) + (availability_score * 0.20) + prio_bonus) * 100.0
            fit_score = round(max(0.0, min(100.0, raw_score)), 2)
            linked_gap = best_need.linked_gap_id
            status = "cible_prioritaire" if fit_score >= 70.0 else "a_evaluer"
        else:
            fit_score = round(max(0.0, min(100.0, ((experience_score * 0.5) + (availability_score * 0.5)) * 60.0)), 2)
            linked_gap = ""
            status = "hors_besoin_immediat"

        cid_raw = str(raw.get("candidate_id") or "").strip()
        if not cid_raw:
            digest = hashlib.sha256(f"{report.club_id}:{full_name}:{cand_pos}:{idx}".encode("utf-8")).hexdigest()[:10]
            cid_raw = f"cand_{digest}"

        notes_val = str(raw.get("notes") or "").strip()
        if best_need is not None:
            notes_val = f"Besoin lié: {best_need.need_id} ({best_need.position}). {notes_val}".strip()

        plan.candidates.append(
            RecruitmentCandidateRecord(
                candidate_id=cid_raw,
                club_id=report.club_id,
                full_name=full_name,
                position=cand_pos,
                current_club_or_level=level,
                fit_score=fit_score,
                linked_gap_id=linked_gap,
                status=status,
                notes=notes_val[:2000],
            )
        )

    plan.candidates.sort(key=lambda c: c.fit_score, reverse=True)
    return plan


def write_recruitment_plan_atomic(plan: RecruitmentPlan, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(plan.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
