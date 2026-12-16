#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : fichier m119 absent dans scripts/ et absence de vérification directe des symboles FM + chemin ../../public/data/
# Solution : création de m120 + lecture rapport d'audit + contrôle UI/JSON + push Git avec timeout et disjoncteur

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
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

audit_file="$REPO_DIR/web_delegal/public/data/full_route_file_audit_latest.md"
if [ -f "$audit_file" ]; then
  log_info "Lecture du rapport d'audit : $audit_file"
  cat "$audit_file"
else
  log_err "Rapport d'audit introuvable : $audit_file"
fi

run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" <<'PY_CHECK_FM'
import json
from pathlib import Path
import sys

repo = Path(sys.argv[1]).resolve()
js_path = repo / "web_delegal" / "src" / "sport_ui.js"
html_path = repo / "web_delegal" / "pages" / "sport" / "index.html"
json_path = repo / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"

js_txt = js_path.read_text(encoding="utf-8", errors="replace") if js_path.exists() else ""
html_txt = html_path.read_text(encoding="utf-8", errors="replace") if html_path.exists() else ""

players_cnt = -1
if json_path.exists():
  data = json.loads(json_path.read_text(encoding="utf-8"))
  players_cnt = len(data.get("players", [])) if isinstance(data, dict) and isinstance(data.get("players"), list) else -1

print(f"CHECK_HTML_SRC: {'../../src/sport_ui.js' in html_txt}")
print(f"CHECK_JS_DATA_PATH: {'../../public/data/delegal_sport_latest.json' in js_txt}")
print(f"CHECK_JS_FM_BOARD: {'renderFmMatrixBoard' in js_txt}")
print(f"CHECK_JSON_PLAYERS: {players_cnt}")
PY_CHECK_FM

if command -v node >/dev/null 2>&1 && [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" node --check "$REPO_DIR/web_delegal/src/sport_ui.js"
  log_info "Syntaxe JS validée : web_delegal/src/sport_ui.js"
fi

if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "chore(audit): verification rapport routes ui et parite git m120" >/dev/null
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
