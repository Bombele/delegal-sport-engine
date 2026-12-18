#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : affichage limité à 3 joueurs dans l'UI malgré 27 joueurs dans delegal_sport_latest.json
# Solution : audit UI/JSON + sécurisation du chargement multi-chemins de delegal_sport_latest.json + synchro dist + push borné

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

# 1. Régénérer la base 27 joueurs Atlético Nacional
if [ -f "$REPO_DIR/src/scouting/atletico_nacional_seed.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/atletico_nacional_seed.py" "$REPO_DIR"
fi

# 2. Auditer et renforcer le chargement de delegal_sport_latest.json dans web_delegal/src/sport_ui.js
run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" <<'PY_AUDIT_UI_LOADER'
import json
from pathlib import Path
import sys

repo = Path(sys.argv[1]).resolve()
js_path = repo / "web_delegal" / "src" / "sport_ui.js"
json_path = repo / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"

players_count = 0
if json_path.exists():
  raw = json.loads(json_path.read_text(encoding="utf-8"))
  if isinstance(raw, dict) and isinstance(raw.get("players"), list):
    players_count = len(raw["players"])

print(f"AUDIT_JSON_PLAYERS_COUNT: {players_count}")

if js_path.exists():
  js = js_path.read_text(encoding="utf-8", errors="replace")
  helper_fn = """
async function loadLatestSportDatasetFromPaths() {
  const candidates = [
    "../../public/data/delegal_sport_latest.json",
    "./public/data/delegal_sport_latest.json",
    "/public/data/delegal_sport_latest.json",
    "/web_delegal/public/data/delegal_sport_latest.json"
  ];
  for (const url of candidates) {
    try {
      const resp = await fetch(url, { cache: "no-store" });
      if (!resp.ok) continue;
      const payload = await resp.json();
      if (payload && Array.isArray(payload.players) && payload.players.length > 0) {
        return payload;
      }
    } catch (_err) {
      // essayer le chemin suivant
    }
  }
  return null;
}
"""
  if "loadLatestSportDatasetFromPaths" not in js:
    js = helper_fn + "\n" + js
    tmp_js = js_path.with_name(f"{js_path.name}.tmp")
    tmp_js.write_text(js, encoding="utf-8")
    tmp_js.replace(js_path)
    print("AUDIT_JS_LOADER_INJECTED: True")
  else:
    print("AUDIT_JS_LOADER_INJECTED: AlreadyPresent")
PY_AUDIT_UI_LOADER

# 3. Synchroniser web_delegal/dist/ avec web_delegal/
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

if command -v node >/dev/null 2>&1 && [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" node --check "$REPO_DIR/web_delegal/src/sport_ui.js"
  log_info "Syntaxe JS validée : web_delegal/src/sport_ui.js"
fi

if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "fix(sport-ui): audit chargement multi-chemins delegal_sport_latest.json et synchro m125" >/dev/null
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
