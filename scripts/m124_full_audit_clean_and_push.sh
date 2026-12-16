#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : artefacts résiduels après audit complet et désynchronisation éventuelle après nettoyage
# Solution : run_full_audit_poc.sh + clean_artifacts.sh bornés + revalidation données/dist + push Git avec disjoncteur

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=35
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

if [ -f "$REPO_DIR/scripts/run_full_audit_poc.sh" ]; then
  log_info "Exécution de scripts/run_full_audit_poc.sh..."
  run_with_timeout "$MAX_CHECK_SECONDS" bash "$REPO_DIR/scripts/run_full_audit_poc.sh" "$REPO_DIR" || true
fi

if [ -f "$REPO_DIR/scripts/clean_artifacts.sh" ]; then
  log_info "Exécution de scripts/clean_artifacts.sh..."
  run_with_timeout "$MAX_CHECK_SECONDS" bash "$REPO_DIR/scripts/clean_artifacts.sh" "$REPO_DIR" || true
fi

if [ -f "$REPO_DIR/src/scouting/atletico_nacional_seed.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/atletico_nacional_seed.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi

if [ -d "$REPO_DIR/web_delegal/dist" ]; then
  mkdir -p \
    "$REPO_DIR/web_delegal/dist/pages/sport" \
    "$REPO_DIR/web_delegal/dist/src" \
    "$REPO_DIR/web_delegal/dist/public/data"
  [ -f "$REPO_DIR/web_delegal/index.html" ] && cp -f "$REPO_DIR/web_delegal/index.html" "$REPO_DIR/web_delegal/dist/index.html"
  [ -f "$REPO_DIR/web_delegal/pages/sport/index.html" ] && cp -f "$REPO_DIR/web_delegal/pages/sport/index.html" "$REPO_DIR/web_delegal/dist/pages/sport/index.html"
  [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ] && cp -f "$REPO_DIR/web_delegal/src/sport_ui.js" "$REPO_DIR/web_delegal/dist/src/sport_ui.js"
  cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
  log_info "web_delegal/ et web_delegal/dist/ synchronisés après nettoyage."
fi

if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "chore(audit+clean): controle global poc nettoyage artefacts et synchro m124" >/dev/null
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
