from __future__ import annotations

import csv
import json
import sys
from pathlib import Path
from typing import Any


MAX_FILES_SCAN = 200


def check_json_file(path: Path, required_list_keys: list[str], issues: list[str]) -> None:
    if not path.exists():
        issues.append(f"MISSING_JSON: {path}")
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        issues.append(f"INVALID_JSON: {path} ({exc})")
        return
    if not isinstance(data, dict):
        issues.append(f"ROOT_NOT_DICT: {path}")
        return
    for key in required_list_keys:
        if not isinstance(data.get(key), list):
            issues.append(f"MISSING_LIST_KEY '{key}' in {path}")


def check_csv_file(path: Path, issues: list[str]) -> int:
    if not path.exists():
        issues.append(f"MISSING_CSV: {path}")
        return 0
    try:
        with path.open("r", encoding="utf-8", newline="") as fh:
            reader = csv.DictReader(fh)
            rows = list(reader)
            return len(rows)
    except (OSError, csv.Error) as exc:
        issues.append(f"INVALID_CSV: {path} ({exc})")
        return 0


def run_health_check(repo_dir: Path) -> int:
    issues: list[str] = []
    warnings: list[str] = []

    latest_json = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    cases_json = repo_dir / "data" / "case_studies" / "cases_billing_sim.json"
    report_json = repo_dir / "data" / "reports" / "club_brief_latest.json"
    report_md = repo_dir / "data" / "reports" / "club_brief_latest.md"
    clubs_csv = repo_dir / "data" / "catalog" / "clubs.csv"
    candidates_csv = repo_dir / "data" / "incoming" / "scouting_candidates.csv"

    check_json_file(latest_json, ["players", "sessions", "events", "gaps", "candidates"], issues)
    check_json_file(cases_json, ["cases"], issues)
    check_json_file(report_json, ["cases"], issues)

    if not report_md.exists() or report_md.stat().st_size == 0:
        warnings.append(f"EMPTY_OR_MISSING_MD: {report_md}")

    clubs_count = check_csv_file(clubs_csv, issues)
    cands_count = check_csv_file(candidates_csv, issues)

    tmp_files: list[str] = []
    scanned = 0
    for p in repo_dir.rglob("*.tmp"):
        scanned += 1
        if scanned > MAX_FILES_SCAN:
            break
        if p.is_file():
            tmp_files.append(str(p.relative_to(repo_dir)))

    if tmp_files:
        issues.append(f"LEFT_TMP_FILES: {', '.join(tmp_files)}")

    print(
        f"HEALTH_SUMMARY: clubs={clubs_count} candidates={cands_count} issues={len(issues)} warnings={len(warnings)}"
    )
    for w in warnings:
        print(f"WARN: {w}")
    for i in issues:
        print(f"ISSUE: {i}", file=sys.stderr)

    return 1 if issues else 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    return run_health_check(repo_arg)


if __name__ == "__main__":
    raise SystemExit(main())
