#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=15
CIRCUIT_BREAKER_RETRIES=2

export GIT_TERMINAL_PROMPT=0

log_info() {
  printf '[%s] [INFO] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1"
}

log_err() {
  printf '[%s] [ERR] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
}

run_with_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "${secs}s" "$@"
  else
    "$@"
  fi
}

if ! command -v git >/dev/null 2>&1; then
  log_err "git est requis dans Termux."
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  log_err "python3 est requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p "$REPO_DIR/scripts"

cat <<'EOF_HEALTH_PY' > "$REPO_DIR/scripts/check_ecosystem_health.py.tmp"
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
EOF_HEALTH_PY
mv "$REPO_DIR/scripts/check_ecosystem_health.py.tmp" "$REPO_DIR/scripts/check_ecosystem_health.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/scripts/check_ecosystem_health.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
log_info "Audit de santé de l'écosystème terminé."

find "$REPO_DIR" -name "*.tmp" -type f -delete

if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name "Camille Bombele"
fi
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email "cbltec@proton.me"
fi

if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote set-url origin "$REMOTE_URL"
else
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote add origin "$REMOTE_URL"
fi

run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" add -A
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" diff --cached --quiet; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(health): controle integrite ecosysteme et rapports m65" >/dev/null
  log_info "Commit enregistré sur $BRANCH_NAME."
fi

attempt=1
pushed=0
while [ "$attempt" -le "$CIRCUIT_BREAKER_RETRIES" ]; do
  log_info "Tentative push $attempt/$CIRCUIT_BREAKER_RETRIES vers $REMOTE_URL ($BRANCH_NAME)..."
  if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" push -u origin "$BRANCH_NAME"; then
    pushed=1
    break
  fi
  attempt=$((attempt + 1))
  sleep 2
done

if [ "$pushed" -eq 1 ]; then
  log_info "Synchronisation GitHub réussie sur $BRANCH_NAME."
else
  log_err "Push distant non abouti après $CIRCUIT_BREAKER_RETRIES tentatives (commit local conservé)."
  exit 1
fi
