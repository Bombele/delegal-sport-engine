#!/usr/bin/env bash
set -euo pipefail

VIDEO_SRC="${1:-}"
REPO_DIR="${2:-$HOME/delegal-sport-engine}"
REMOTE_URL="${3:-https://github.com/Bombele/delegal-sport-engine.git}"
CLUB_ID="${4:-pilot_club}"
CF_OUT_DIR="${5:-$HOME/delegal-sport-engine/web_delegal/dist}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_RUN_SECONDS=60
MAX_VIDEO_MB=250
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
  run_with_timeout 30 cp "$src" "$tmp_dst"
  mv "$tmp_dst" "$dst"
}

find_recent_video_in_dir() {
  local dir="$1"
  [ -d "$dir" ] || return 1
  local best_file=""
  local best_mtime=0
  for f in "$dir"/*.mp4 "$dir"/*.MP4 "$dir"/*.mov "$dir"/*.MOV "$dir"/*.mkv "$dir"/*.avi "$dir"/*.webm; do
    [ -f "$f" ] || continue
    [ "$(basename "$f")" = "sample_match_probe.mp4" ] && continue
    local mtime
    mtime=$(stat -c %Y "$f" 2>/dev/null || echo 0)
    if [ "$mtime" -ge "$best_mtime" ]; then
      best_mtime="$mtime"
      best_file="$f"
    fi
  done
  if [ -n "$best_file" ]; then
    printf '%s\n' "$best_file"
    return 0
  fi
  return 1
}

if ! command -v git >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  log_err "git et python3 sont requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

MATCHES_DIR="$REPO_DIR/data/incoming/matches"
mkdir -p \
  "$MATCHES_DIR" \
  "$REPO_DIR/web_delegal/public/data" \
  "$CF_OUT_DIR/public/data" \
  "$CF_OUT_DIR/pages/sport" \
  "$CF_OUT_DIR/src"

if [ -z "$VIDEO_SRC" ]; then
  for search_dir in "/sdcard/Download" "/storage/emulated/0/Download" "$MATCHES_DIR"; do
    found="$(find_recent_video_in_dir "$search_dir" || true)"
    if [ -n "$found" ]; then
      VIDEO_SRC="$found"
      break
    fi
  done
fi

MAX_VIDEOS_RUN=0
if [ -n "$VIDEO_SRC" ]; then
  if [ ! -f "$VIDEO_SRC" ]; then
    log_err "Fichier vidéo spécifié introuvable : $VIDEO_SRC"
    exit 1
  fi
  VIDEO_BYTES=$(wc -c < "$VIDEO_SRC" 2>/dev/null || echo 0)
  MAX_VIDEO_BYTES=$((MAX_VIDEO_MB * 1024 * 1024))
  if [ "$VIDEO_BYTES" -le 0 ] || [ "$VIDEO_BYTES" -gt "$MAX_VIDEO_BYTES" ]; then
    log_err "Taille vidéo hors bornes (${VIDEO_BYTES} octets, max ${MAX_VIDEO_MB} Mo)."
    exit 1
  fi
  TARGET_VIDEO="$MATCHES_DIR/$(basename "$VIDEO_SRC")"
  if [ "$VIDEO_SRC" != "$TARGET_VIDEO" ]; then
    log_info "Copie atomique de la vidéo réelle vers : $TARGET_VIDEO (${VIDEO_BYTES} octets)..."
    copy_file_atomic "$VIDEO_SRC" "$TARGET_VIDEO"
  fi
  MAX_VIDEOS_RUN=1
  log_info "Mode vidéo actif (max_videos=1) sur : $TARGET_VIDEO"
else
  log_info "Aucune vidéo réelle détectée : exécution en mode dégradé sans vidéo (max_videos=0)."
fi

PYTHONPATH="$REPO_DIR" run_with_timeout "$MAX_RUN_SECONDS" python3 "$REPO_DIR/src/pipeline/runner.py" \
  --repo-root "$REPO_DIR" \
  --club-id "$CLUB_ID" \
  --max-videos "$MAX_VIDEOS_RUN" \
  --max-seconds "$MAX_RUN_SECONDS"

WEB_PAYLOAD="$REPO_DIR/web_delegal/public/data/delegal_sport_latest.json"
if [ ! -s "$WEB_PAYLOAD" ]; then
  log_err "Payload généré absent ou vide : $WEB_PAYLOAD"
  exit 1
fi

copy_file_atomic "$REPO_DIR/web_delegal/index.html" "$CF_OUT_DIR/index.html"
copy_file_atomic "$REPO_DIR/web_delegal/pages/sport/index.html" "$CF_OUT_DIR/pages/sport/index.html"
copy_file_atomic "$REPO_DIR/web_delegal/src/sport_ui.js" "$CF_OUT_DIR/src/sport_ui.js"
copy_file_atomic "$WEB_PAYLOAD" "$CF_OUT_DIR/public/data/delegal_sport_latest.json"
if [ -f "$REPO_DIR/web_delegal/wrangler.jsonc" ]; then
  copy_file_atomic "$REPO_DIR/web_delegal/wrangler.jsonc" "$CF_OUT_DIR/wrangler.jsonc"
fi

log_info "Bundle Cloudflare mis à jour : $CF_OUT_DIR/public/data/delegal_sport_latest.json"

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(pipeline): execution bornee avec repli sans video et maj bundle cf m26" >/dev/null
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
