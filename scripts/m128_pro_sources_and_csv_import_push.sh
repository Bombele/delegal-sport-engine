#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : blocage réseau Termux, fichiers CSV absents ou désynchronisation data/ <-> web_delegal/dist/
# Solution : gabarits CSV non destructifs + exécution bornée de pro_sources_sync.py + audit/santé + push Git avec disjoncteur

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
CLUB_QUERY="${2:-Atletico Nacional}"
API_TEAM_ID="${3:-1138}"
REMOTE_URL="https://github.com/Bombele/delegal-sport-engine.git"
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

mkdir -p \
  "$REPO_DIR/data/catalog" \
  "$REPO_DIR/data/incoming" \
  "$REPO_DIR/data/reports" \
  "$REPO_DIR/web_delegal/public/data"

# 1. Création non destructive des en-têtes CSV pour import manuel
if [ ! -s "$REPO_DIR/data/incoming/players_import.csv" ]; then
  printf 'player_id,club_id,full_name,primary_position,status,minutes_14d,workload_index\n' \
    > "$REPO_DIR/data/incoming/players_import.csv.tmp"
  mv "$REPO_DIR/data/incoming/players_import.csv.tmp" "$REPO_DIR/data/incoming/players_import.csv"
  log_info "Gabarit créé : data/incoming/players_import.csv"
fi

if [ ! -s "$REPO_DIR/data/incoming/scouting_candidates.csv" ]; then
  printf 'candidate_id,full_name,position,current_club_or_level,minutes_played,age,source,status\n' \
    > "$REPO_DIR/data/incoming/scouting_candidates.csv.tmp"
  mv "$REPO_DIR/data/incoming/scouting_candidates.csv.tmp" "$REPO_DIR/data/incoming/scouting_candidates.csv"
  log_info "Gabarit créé : data/incoming/scouting_candidates.csv"
fi

# 2. Exécution bornée de pro_sources_sync.py
if [ ! -f "$REPO_DIR/src/scouting/pro_sources_sync.py" ]; then
  log_err "Module manquant : $REPO_DIR/src/scouting/pro_sources_sync.py"
  exit 1
fi

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/pro_sources_sync.py"
log_info "Synchronisation sources gratuites + CSV locaux ($CLUB_QUERY)..."
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
  "$REPO_DIR/src/scouting/pro_sources_sync.py" "$REPO_DIR" "$CLUB_QUERY" "$API_TEAM_ID"

# 3. Validation schéma, index d'audit et contrôle de santé
if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
fi

if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi

# 4. Synchronisation web_delegal/ -> web_delegal/dist/
if [ -d "$REPO_DIR/web_delegal/dist" ]; then
  mkdir -p \
    "$REPO_DIR/web_delegal/dist/pages/sport" \
    "$REPO_DIR/web_delegal/dist/src" \
    "$REPO_DIR/web_delegal/dist/public/data"
  [ -f "$REPO_DIR/web_delegal/index.html" ] && cp -f "$REPO_DIR/web_delegal/index.html" "$REPO_DIR/web_delegal/dist/index.html"
  [ -f "$REPO_DIR/web_delegal/pages/sport/index.html" ] && cp -f "$REPO_DIR/web_delegal/pages/sport/index.html" "$REPO_DIR/web_delegal/dist/pages/sport/index.html"
  [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ] && cp -f "$REPO_DIR/web_delegal/src/sport_ui.js" "$REPO_DIR/web_delegal/dist/src/sport_ui.js"
  cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
  log_info "web_delegal/ et web_delegal/dist/ synchronisés."
fi

if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi

find "$REPO_DIR" -name "*.tmp" -type f -delete

# 5. Configuration Git et push avec disjoncteur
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(scouting): orchestration sync pro_sources + gabarits csv et synchro m128" >/dev/null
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
