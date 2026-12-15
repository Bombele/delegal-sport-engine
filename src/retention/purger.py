from __future__ import annotations

import json
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any

from src.ingestion.normalizer import DEFAULT_THRESHOLDS, load_thresholds


MAX_PURGE_ITEMS = 5000
MAX_PURGE_SECONDS = 30.0

DEFAULT_RETENTION_CFG: dict[str, Any] = {
    "retain_raw_video_days": 14,
    "retain_keyframes_days": 90,
    "retain_clips_days": 60,
    "retain_diagnostics_days": 180,
    "purge_tmp_older_than_hours": 1,
}


@dataclass
class PurgeReport:
    repo_root: str
    dry_run: bool
    scanned_files: int = 0
    deleted_files: int = 0
    reclaimed_bytes: int = 0
    deleted_paths: list[str] = field(default_factory=list)
    skipped_reasons: list[str] = field(default_factory=list)
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        return {
            "repo_root": self.repo_root,
            "dry_run": self.dry_run,
            "summary": {
                "scanned_files": self.scanned_files,
                "deleted_files": self.deleted_files,
                "reclaimed_bytes": self.reclaimed_bytes,
                "reclaimed_mb": round(self.reclaimed_bytes / (1024 * 1024), 4),
                "timed_out": self.timed_out,
            },
            "deleted_paths": list(self.deleted_paths[:500]),
            "skipped_reasons": list(self.skipped_reasons[:200]),
        }


def _iter_target_files(root_dir: Path, max_items: int) -> list[Path]:
    if not root_dir.exists() or not root_dir.is_dir():
        return []
    files: list[Path] = []
    for item in root_dir.rglob("*"):
        if len(files) >= max_items:
            break
        if item.is_file() and item.name != ".gitkeep":
            files.append(item)
    return files


def _process_bucket(
    bucket_dir: Path,
    max_age_seconds: float,
    now_ts: float,
    dry_run: bool,
    report: PurgeReport,
    start_ts: float,
    max_seconds: float,
    max_items: int,
) -> None:
    if not bucket_dir.exists():
        return
    for file_path in _iter_target_files(bucket_dir, max_items):
        if (time.monotonic() - start_ts) >= max_seconds:
            report.timed_out = True
            break
        if report.scanned_files >= max_items:
            break

        report.scanned_files += 1
        try:
            stat = file_path.stat()
            age_sec = max(0.0, now_ts - stat.st_mtime)
            if age_sec < max_age_seconds:
                continue

            size_bytes = int(stat.st_size)
            if not dry_run:
                file_path.unlink()
            report.deleted_files += 1
            report.reclaimed_bytes += size_bytes
            if len(report.deleted_paths) < 500:
                report.deleted_paths.append(str(file_path))
        except Exception as exc:
            if len(report.skipped_reasons) < 200:
                report.skipped_reasons.append(f"{file_path.name}: {exc}")


def run_retention_purge(
    repo_root: Path,
    thresholds_path: Path | None = None,
    dry_run: bool = False,
    max_items: int = MAX_PURGE_ITEMS,
    max_seconds: float = MAX_PURGE_SECONDS,
) -> PurgeReport:
    """
    Applique la politique de rétention bornée sur vidéos brutes, keyframes, clips,
    diagnostics anciens et résidus temporaires (*.tmp) pour maîtriser le stockage.
    """
    start_ts = time.monotonic()
    now_ts = time.time()

    cfg = load_thresholds(thresholds_path)
    video_cfg = (cfg.get("video_processing") or {}) if isinstance(cfg, dict) else {}
    ret_cfg = (cfg.get("retention") or {}) if isinstance(cfg, dict) else {}

    raw_video_days = max(1.0, float(video_cfg.get("retain_raw_video_days", ret_cfg.get("retain_raw_video_days", DEFAULT_RETENTION_CFG["retain_raw_video_days"]))))
    keyframes_days = max(1.0, float(video_cfg.get("retain_keyframes_days", ret_cfg.get("retain_keyframes_days", DEFAULT_RETENTION_CFG["retain_keyframes_days"]))))
    clips_days = max(1.0, float(ret_cfg.get("retain_clips_days", DEFAULT_RETENTION_CFG["retain_clips_days"])))
    diag_days = max(1.0, float(ret_cfg.get("retain_diagnostics_days", DEFAULT_RETENTION_CFG["retain_diagnostics_days"])))
    tmp_hours = max(0.05, float(ret_cfg.get("purge_tmp_older_than_hours", DEFAULT_RETENTION_CFG["purge_tmp_older_than_hours"])))

    report = PurgeReport(repo_root=str(repo_root), dry_run=bool(dry_run))

    buckets: list[tuple[Path, float]] = [
        (repo_root / "data" / "incoming" / "matches", raw_video_days * 86400.0),
        (repo_root / "data" / "staging" / "keyframes", keyframes_days * 86400.0),
        (repo_root / "data" / "staging" / "clips", clips_days * 86400.0),
        (repo_root / "data" / "outputs" / "diagnostics", diag_days * 86400.0),
    ]

    for b_dir, max_age in buckets:
        if report.timed_out or report.scanned_files >= max_items:
            break
        _process_bucket(
            bucket_dir=b_dir,
            max_age_seconds=max_age,
            now_ts=now_ts,
            dry_run=bool(dry_run),
            report=report,
            start_ts=start_ts,
            max_seconds=max_seconds,
            max_items=max_items,
        )

    # Nettoyage borné des résidus *.tmp dans l'arborescence
    if not report.timed_out and report.scanned_files < max_items:
        tmp_max_age = tmp_hours * 3600.0
        tmp_candidates: list[Path] = []
        for p in repo_root.rglob("*.tmp"):
            if len(tmp_candidates) >= 500:
                break
            if p.is_file():
                tmp_candidates.append(p)

        for tmp_file in tmp_candidates:
            if (time.monotonic() - start_ts) >= max_seconds:
                report.timed_out = True
                break
            if report.scanned_files >= max_items:
                break
            report.scanned_files += 1
            try:
                st = tmp_file.stat()
                if (now_ts - st.st_mtime) >= tmp_max_age:
                    sz = int(st.st_size)
                    if not dry_run:
                        tmp_file.unlink()
                    report.deleted_files += 1
                    report.reclaimed_bytes += sz
                    if len(report.deleted_paths) < 500:
                        report.deleted_paths.append(str(tmp_file))
            except Exception as exc:
                if len(report.skipped_reasons) < 200:
                    report.skipped_reasons.append(f"{tmp_file.name}: {exc}")

    return report


def write_purge_report_atomic(report: PurgeReport, target_file: Path) -> Path:
    target_file.parent.mkdir(parents=True, exist_ok=True)
    tmp_file = target_file.with_name(f".{target_file.name}.tmp")
    payload = json.dumps(report.to_dict(), ensure_ascii=False, indent=2)
    with tmp_file.open("w", encoding="utf-8") as handle:
        handle.write(payload)
        handle.flush()
    tmp_file.replace(target_file)
    return target_file
