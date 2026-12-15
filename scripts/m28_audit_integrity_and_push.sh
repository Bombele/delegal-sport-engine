#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
CLUB_ID="${3:-pilot_club}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=25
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

if ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  log_err "git et python3 sont requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p "$REPO_DIR/data/outputs/audit"

log_info "Audit syntaxique (py_compile) sur $REPO_DIR/src..."
if [ -d "$REPO_DIR/src" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" python3 -m compileall -q "$REPO_DIR/src"
fi
log_info "Compilation syntaxique src/ validée."

AUDIT_OUT="$REPO_DIR/data/outputs/audit/${CLUB_ID}_integrity_audit.json"
log_info "Vérification des modules et génération du rapport d'intégrité : $AUDIT_OUT"

PYTHONPATH="$REPO_DIR" run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" "$CLUB_ID" "$AUDIT_OUT" <<'EOF_PY'
import importlib
import json
import sys
from pathlib import Path

repo_root = Path(sys.argv[1]).resolve()
club_id = sys.argv[2]
audit_file = Path(sys.argv[3])

modules_to_check = [
    "src.core_schema.models",
    "src.ingestion.normalizer",
    "src.reconciliation.engine",
    "src.video_scout.extractor",
    "src.diagnostics.engine",
    "src.recruitment.profiler",
    "src.delegal_bridge.exporter",
    "src.retention.purger",
    "src.pipeline.runner",
]

module_results = []
all_ok = True

for mod_name in modules_to_check:
    mod_path = repo_root / Path(*mod_name.split(".")).with_suffix(".py")
    exists = mod_path.exists() and mod_path.is_file()
    imported = False
    error_msg = ""
    if exists:
        try:
            importlib.import_module(mod_name)
            imported = True
        except Exception as exc:
            error_msg = str(exc)
            all_ok = False
    else:
        error_msg = "fichier manquant"
        all_ok = False

    module_results.append({
        "module": mod_name,
        "path": str(mod_path),
        "exists": exists,
        "imported": imported,
        "error": error_msg,
    })

key_artifacts = [
    repo_root / "web_delegal" / "index.html",
    repo_root / "web_delegal" / "pages" / "sport" / "index.html",
    repo_root / "web_delegal" / "src" / "sport_ui.js",
    repo_root / "web_delegal" / "public" / "data" / "delegal_sport_latest.json",
]

artifacts_status = [
    {
        "path": str(p),
        "present_non_empty": p.exists() and p.is_file() and p.stat().st_size > 0,
        "size_bytes": p.stat().st_size if (p.exists() and p.is_file()) else 0,
    }
    for p in key_artifacts
]

report = {
    "club_id": club_id,
    "all_modules_healthy": all_ok,
    "modules_checked": len(module_results),
    "modules": module_results,
    "artifacts": artifacts_status,
}

audit_file.parent.mkdir(parents=True, exist_ok=True)
tmp_file = audit_file.with_name(f".{audit_file.name}.tmp")
with tmp_file.open("w", encoding="utf-8") as handle:
    handle.write(json.dumps(report, ensure_ascii=False, indent=2))
    handle.flush()
tmp_file.replace(audit_file)

print(json.dumps({
    "club_id": club_id,
    "all_modules_healthy": all_ok,
    "modules_checked": len(module_results),
    "audit_file": str(audit_file),
}, ensure_ascii=False, indent=2))

if not all_ok:
    sys.exit(1)
EOF_PY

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "chore(audit): controle complet integrite modules et artefacts m28" >/dev/null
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
