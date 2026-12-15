#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
CF_OUT_DIR="${3:-$HOME/delegal-sport-engine/web_delegal/dist}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=20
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

copy_file_atomic() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  local tmp_dst
  tmp_dst="$(dirname "$dst")/.$(basename "$dst").tmp.$$"
  run_with_timeout 20 cp "$src" "$tmp_dst"
  mv "$tmp_dst" "$dst"
}

if ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  log_err "git et python3 sont requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

WEB_DIR="$REPO_DIR/web_delegal"
for req_file in "$WEB_DIR/index.html" "$WEB_DIR/pages/sport/index.html" "$WEB_DIR/src/sport_ui.js"; do
  if [ ! -s "$req_file" ]; then
    log_err "Fichier interface manquant ou vide : $req_file"
    exit 1
  fi
done

log_info "Nettoyage des fichiers doublons/temporaires et audit de structure de web_delegal..."
find "$WEB_DIR" -maxdepth 4 -type f \( -name "*(*).html" -o -name "*.tmp" -o -name "*.bak" \) -delete

run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$WEB_DIR" "$CF_OUT_DIR" <<'EOF_PY'
import json
import sys
from pathlib import Path

web_dir = Path(sys.argv[1]).resolve()
cf_out_dir = Path(sys.argv[2]).resolve()

duplicates = []
for p in web_dir.rglob("*"):
    if p.is_file() and ("(" in p.name or p.name.endswith(".tmp")):
        duplicates.append(str(p.relative_to(web_dir)))

expected_files = [
    web_dir / "index.html",
    web_dir / "pages" / "sport" / "index.html",
    web_dir / "src" / "sport_ui.js",
]
missing = [str(p.relative_to(web_dir)) for p in expected_files if not p.is_file() or p.stat().st_size == 0]

print(json.dumps({
    "web_dir": str(web_dir),
    "cf_out_dir": str(cf_out_dir),
    "duplicates_remaining": duplicates,
    "missing_required_files": missing,
}, ensure_ascii=False, indent=2))

if missing:
    sys.exit(1)
EOF_PY

rm -rf "$CF_OUT_DIR"
mkdir -p \
  "$CF_OUT_DIR/pages/sport" \
  "$CF_OUT_DIR/src" \
  "$CF_OUT_DIR/public/data"

copy_file_atomic "$WEB_DIR/index.html" "$CF_OUT_DIR/index.html"
copy_file_atomic "$WEB_DIR/pages/sport/index.html" "$CF_OUT_DIR/pages/sport/index.html"
copy_file_atomic "$WEB_DIR/src/sport_ui.js" "$CF_OUT_DIR/src/sport_ui.js"

if [ -s "$WEB_DIR/public/data/delegal_sport_latest.json" ]; then
  copy_file_atomic "$WEB_DIR/public/data/delegal_sport_latest.json" "$CF_OUT_DIR/public/data/delegal_sport_latest.json"
fi
if [ -f "$WEB_DIR/wrangler.jsonc" ]; then
  copy_file_atomic "$WEB_DIR/wrangler.jsonc" "$CF_OUT_DIR/wrangler.jsonc"
fi

log_info "Bundle Cloudflare reconstruit proprement dans : $CF_OUT_DIR"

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "chore(web_delegal): suppression doublons et reconstruction propre dist m32" >/dev/null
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
