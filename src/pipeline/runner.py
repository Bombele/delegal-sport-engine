from __future__ import annotations

import argparse
import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.core_schema.models import EventCategory, VideoEventRecord
from src.delegal_bridge.exporter import export_for_delegal_ui
from src.diagnostics.engine import run_diagnostics, write_diagnostics_report_atomic
from src.ingestion.normalizer import (
    IngestionBundle,
    normalize_inputs,
    write_normalized_bundle_atomic,
)
from src.reconciliation.engine import reconcile_bundle, write_reconciled_state_atomic
from src.recruitment.profiler import build_recruitment_plan, write_recruitment_plan_atomic
from src.retention.purger import run_retention_purge, write_purge_report_atomic
from src.video_scout.extractor import scout_video_bounded, write_scout_result_atomic


MAX_PIPELINE_SECONDS = 90.0
MAX_VIDEOS_PER_RUN = 5
VIDEO_EXTENSIONS = {".mp4", ".mov", ".mkv", ".avi", ".webm"}


@dataclass
class PipelineRunSummary:
    club_id: str
    repo_root: str
    status: str = "ok"
    timed_out: bool = False
    elapsed_sec: float = 0.0
    videos_scouted: int = 0
    events_added_from_video: int = 0
    payload_path: str = ""
    web_mirror_path: str = ""
    audit_report_path: str = ""
    counts: dict[str, int] = field(default_factory=dict)

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


def _find_candidate_videos(matches_dir: Path, max_videos: int) -> list[Path]:
    if not matches_dir.exists() or not matches_dir.is_dir():
        return []
    found: list[Path] = []
    for p in sorted(matches_dir.iterdir()):
        if len(found) >= max_videos:
            break
        if p.is_file() and p.suffix.lower() in VIDEO_EXTENSIONS:
            found.append(p)
    return found


def _load_prospects_if_present(rosters_dir: Path) -> list[dict[str, Any]]:
    prospects_file = rosters_dir / "prospects.json"
    if not prospects_file.exists() or not prospects_file.is_file():
        return []
    try:
        with prospects_file.open("r", encoding="utf-8") as handle:
            data = json.load(handle)
        if isinstance(data, list):
            return [item for item in data[:200] if isinstance(item, dict)]
        if isinstance(data, dict) and isinstance(data.get("candidates"), list):
            return [item for item in data["candidates"][:200] if isinstance(item, dict)]
    except Exception:
        return []
    return []


def run_pipeline(
    repo_root: Path,
    club_id: str = "default_club",
    thresholds_path: Path | None = None,
    max_videos: int = MAX_VIDEOS_PER_RUN,
    apply_purge: bool = False,
    max_seconds: float = MAX_PIPELINE_SECONDS,
) -> PipelineRunSummary:
    """
    Exécute le pipeline complet Delegal Sport de façon bornée en temps et en volume :
    1. Ingestion & normalisation (avec mode dégradé sans vidéo)
    2. Extraction bornée de moments candidats / keyframes vidéo (si vidéos présentes)
    3. Réconciliation & alertes de charge
    4. Diagnostic lacunes / entraînement / recrutement
    5. Profilage recrutement
    6. Export atomique vers data/outputs/delegal_payloads/ et web_delegal/public/data/
    7. Rétention / purge (dry_run par défaut sauf apply_purge=True)
    """
    start_ts = time.monotonic()
    effective_thresholds = thresholds_path or (repo_root / "config" / "thresholds.json")
    incoming_dir = repo_root / "data" / "incoming"
    staging_dir = repo_root / "data" / "staging"
    outputs_dir = repo_root / "data" / "outputs"
    web_data_dir = repo_root / "web_delegal" / "public" / "data"

    summary = PipelineRunSummary(club_id=club_id, repo_root=str(repo_root))

    def timed_out() -> bool:
        if (time.monotonic() - start_ts) >= max_seconds:
            summary.timed_out = True
            return True
        return False

    # 1. Ingestion et normalisation
    bundle: IngestionBundle = normalize_inputs(
        incoming_dir=incoming_dir,
        thresholds_path=effective_thresholds,
        club_id=club_id,
    )
    write_normalized_bundle_atomic(bundle, staging_dir / "normalized" / f"{club_id}_normalized.json")

    # 2. Analyse vidéo bornée sur les fichiers présents dans data/incoming/matches
    videos_added = 0
    if not timed_out():
        videos = _find_candidate_videos(incoming_dir / "matches", max_videos=max(0, max_videos))
        for vid_path in videos:
            if timed_out():
                break
            session_id = f"vid_{vid_path.stem}"
            scout_res = scout_video_bounded(
                video_path=vid_path,
                session_id=session_id,
                club_id=club_id,
                staging_keyframes_dir=staging_dir / "keyframes",
                thresholds_path=effective_thresholds,
            )
            write_scout_result_atomic(
                scout_res,
                staging_dir / "clips" / f"{session_id}_scout.json",
            )
            summary.videos_scouted += 1
            for ev in scout_res.events:
                if len(bundle.events) >= 5000:
                    break
                cat_val = ev.category.value if isinstance(ev.category, EventCategory) else str(ev.category)
                bundle.events.append(
                    VideoEventRecord(
                        event_id=ev.event_id,
                        session_id=ev.session_id,
                        club_id=ev.club_id,
                        timestamp_sec=ev.timestamp_sec,
                        match_minute=ev.match_minute,
                        category=EventCategory(cat_val),
                        player_id=ev.player_id,
                        zone_tag=ev.zone_tag,
                        outcome=ev.outcome,
                        clip_path=ev.clip_path,
                        confidence_weight=ev.confidence_weight,
                        notes=ev.notes,
                    )
                )
                videos_added += 1

    summary.events_added_from_video = videos_added

    # 3. Réconciliation
    reconciled = reconcile_bundle(bundle=bundle, thresholds_path=effective_thresholds)
    write_reconciled_state_atomic(
        reconciled,
        outputs_dir / "diagnostics" / f"{club_id}_reconciled.json",
    )

    # 4. Diagnostic
    diagnostics = run_diagnostics(state=reconciled, thresholds_path=effective_thresholds)
    write_diagnostics_report_atomic(
        diagnostics,
        outputs_dir / "diagnostics" / f"{club_id}_diagnostics.json",
    )

    # 5. Recrutement
    prospects = _load_prospects_if_present(incoming_dir / "rosters")
    recruitment_plan = build_recruitment_plan(report=diagnostics, prospect_profiles=prospects)
    write_recruitment_plan_atomic(
        recruitment_plan,
        outputs_dir / "diagnostics" / f"{club_id}_recruitment.json",
    )

    # 6. Export vers payloads & interface Delegal (Cloudflare)
    manifest = export_for_delegal_ui(
        state=reconciled,
        diagnostics=diagnostics,
        recruitment=recruitment_plan,
        outputs_payloads_dir=outputs_dir / "delegal_payloads",
        web_public_data_dir=web_data_dir,
    )
    summary.payload_path = manifest.payload_path
    summary.web_mirror_path = manifest.web_mirror_path
    summary.counts = {
        **manifest.counts,
        "videos_scouted": summary.videos_scouted,
        "events_added_from_video": summary.events_added_from_video,
    }

    # 7. Rétention / purge (dry_run par défaut sauf --apply-purge)
    purge_report = run_retention_purge(
        repo_root=repo_root,
        thresholds_path=effective_thresholds,
        dry_run=not apply_purge,
    )
    audit_file = outputs_dir / "audit" / f"{club_id}_purge_audit.json"
    write_purge_report_atomic(purge_report, audit_file)
    summary.audit_report_path = str(audit_file)

    summary.elapsed_sec = round(time.monotonic() - start_ts, 4)
    summary.status = "partial_timeout" if summary.timed_out else "ok"

    run_summary_file = outputs_dir / "audit" / f"{club_id}_pipeline_summary.json"
    tmp_sum = run_summary_file.with_name(f".{run_summary_file.name}.tmp")
    with tmp_sum.open("w", encoding="utf-8") as handle:
        handle.write(json.dumps(summary.to_dict(), ensure_ascii=False, indent=2))
        handle.flush()
    tmp_sum.replace(run_summary_file)

    return summary


def main() -> int:
    parser = argparse.ArgumentParser(description="Orchestrateur borné Delegal Sport")
    parser.add_argument("--repo-root", default=".", help="Racine du dépôt delegal-sport-engine")
    parser.add_argument("--club-id", default="default_club", help="Identifiant du club")
    parser.add_argument("--max-videos", type=int, default=MAX_VIDEOS_PER_RUN, help="Nombre max de vidéos analysées")
    parser.add_argument("--apply-purge", action="store_true", help="Supprime réellement les fichiers expirés")
    parser.add_argument("--max-seconds", type=float, default=MAX_PIPELINE_SECONDS, help="Budget temps global (s)")
    args = parser.parse_args()

    res = run_pipeline(
        repo_root=Path(args.repo_root).resolve(),
        club_id=args.club_id,
        max_videos=args.max_videos,
        apply_purge=args.apply_purge,
        max_seconds=args.max_seconds,
    )
    print(json.dumps(res.to_dict(), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
