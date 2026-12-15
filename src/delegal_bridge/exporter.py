from __future__ import annotations

import json
import time
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any

from src.core_schema.models import (
    AccessProfile,
    DelegalSportPayload,
    MAX_BATCH_RECORDS,
    UserRole,
)
from src.diagnostics.engine import DiagnosticsReport
from src.reconciliation.engine import ReconciledState
from src.recruitment.profiler import RecruitmentPlan


MAX_EXPORT_ITEMS = MAX_BATCH_RECORDS
MAX_EXPORT_SECONDS = 30.0


@dataclass
class ExportManifest:
    club_id: str
    schema_version: str
    payload_path: str
    web_mirror_path: str
    counts: dict[str, int]
    weighted_confidence_avg: float
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


def build_delegal_payload(
    state: ReconciledState,
    diagnostics: DiagnosticsReport,
    recruitment: RecruitmentPlan,
    audit_users: list[AccessProfile] | None = None,
    max_items: int = MAX_EXPORT_ITEMS,
    max_seconds: float = MAX_EXPORT_SECONDS,
) -> tuple[DelegalSportPayload, bool]:
    """
    Assemble le payload canonique destiné à l'interface Delegal (Cloudflare)
    de façon bornée en temps et en volume.
    """
    start_ts = time.monotonic()
    timed_out = False

    def check_timeout() -> bool:
        nonlocal timed_out
        if (time.monotonic() - start_ts) >= max_seconds:
            timed_out = True
            return True
        return False

    players = (state.players or [])[:max_items] if not check_timeout() else []
    sessions = (state.sessions or [])[:max_items] if not check_timeout() else []
    events = (state.events or [])[:max_items] if not check_timeout() else []
    gaps = (diagnostics.gaps or [])[:max_items] if not check_timeout() else []
    candidates = (recruitment.candidates or [])[:max_items] if not check_timeout() else []

    users: list[AccessProfile] = []
    if not check_timeout():
        if audit_users:
            users = list(audit_users)[:max_items]
        else:
            users = [
                AccessProfile(
                    user_id="admin_holding",
                    full_name="Administrateur Holding",
                    role=UserRole.ADMIN_SPORTIF,
                    club_id=state.club_id,
                    active=True,
                ),
                AccessProfile(
                    user_id="coach_staff",
                    full_name="Staff Technique",
                    role=UserRole.COACH_STAFF,
                    club_id=state.club_id,
                    active=True,
                ),
            ]

    payload = DelegalSportPayload(
        schema_version="1.0.0",
        club_id=state.club_id,
        players=players,
        sessions=sessions,
        events=events,
        gaps=gaps,
        candidates=candidates,
        audit_users=users,
    )
    return payload, timed_out


def export_for_delegal_ui(
    state: ReconciledState,
    diagnostics: DiagnosticsReport,
    recruitment: RecruitmentPlan,
    outputs_payloads_dir: Path,
    web_public_data_dir: Path,
    audit_users: list[AccessProfile] | None = None,
    max_items: int = MAX_EXPORT_ITEMS,
    max_seconds: float = MAX_EXPORT_SECONDS,
) -> ExportManifest:
    """
    Écrit le payload canonique de manière atomique vers data/outputs/delegal_payloads/
    et le miroir consommable par l'interface web_delegal (Cloudflare).
    """
    payload, timed_out = build_delegal_payload(
        state=state,
        diagnostics=diagnostics,
        recruitment=recruitment,
        audit_users=audit_users,
        max_items=max_items,
        max_seconds=max_seconds,
    )

    outputs_payloads_dir.mkdir(parents=True, exist_ok=True)
    web_public_data_dir.mkdir(parents=True, exist_ok=True)

    engine_out_file = outputs_payloads_dir / f"{state.club_id}_delegal_sport_latest.json"
    web_out_file = web_public_data_dir / "delegal_sport_latest.json"

    payload.write_atomic_json(engine_out_file)

    tmp_web = web_out_file.with_name(f".{web_out_file.name}.tmp")
    content_str = payload.to_json(indent=2)
    with tmp_web.open("w", encoding="utf-8") as handle:
        handle.write(content_str)
        handle.flush()
    tmp_web.replace(web_out_file)

    manifest = ExportManifest(
        club_id=state.club_id,
        schema_version=payload.schema_version,
        payload_path=str(engine_out_file),
        web_mirror_path=str(web_out_file),
        counts={
            "players": len(payload.players),
            "sessions": len(payload.sessions),
            "events": len(payload.events),
            "gaps": len(payload.gaps),
            "candidates": len(payload.candidates),
        },
        weighted_confidence_avg=state.weighted_confidence_avg,
        timed_out=timed_out,
    )

    manifest_file = outputs_payloads_dir / f"{state.club_id}_export_manifest.json"
    tmp_manifest = manifest_file.with_name(f".{manifest_file.name}.tmp")
    with tmp_manifest.open("w", encoding="utf-8") as handle:
        handle.write(json.dumps(manifest.to_dict(), ensure_ascii=False, indent=2))
        handle.flush()
    tmp_manifest.replace(manifest_file)

    return manifest
