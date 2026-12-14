#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
MAX_CMD_SECONDS=60

log_info() {
  printf '[%s] [INFO] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1"
}

log_err() {
  printf '[%s] [ERR] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
}

run_with_timeout() {
  local seconds="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "${seconds}s" "$@"
  else
    "$@"
  fi
}

for bin_name in git python3; do
  if ! command -v "$bin_name" >/dev/null 2>&1; then
    log_err "Binaire requis absent dans Termux : $bin_name."
    exit 1
  fi
done

mkdir -p \
  "$REPO_DIR/config" \
  "$REPO_DIR/data/incoming/matches" \
  "$REPO_DIR/data/incoming/training" \
  "$REPO_DIR/data/incoming/rosters" \
  "$REPO_DIR/data/staging/keyframes" \
  "$REPO_DIR/data/staging/clips" \
  "$REPO_DIR/data/staging/normalized" \
  "$REPO_DIR/data/outputs/delegal_payloads" \
  "$REPO_DIR/data/outputs/diagnostics" \
  "$REPO_DIR/data/outputs/audit" \
  "$REPO_DIR/scripts" \
  "$REPO_DIR/src/core_schema" \
  "$REPO_DIR/src/ingestion" \
  "$REPO_DIR/src/reconciliation" \
  "$REPO_DIR/src/video_scout" \
  "$REPO_DIR/src/diagnostics" \
  "$REPO_DIR/src/recruitment" \
  "$REPO_DIR/src/delegal_bridge" \
  "$REPO_DIR/src/retention"

log_info "Vérification de structure terminée pour : $REPO_DIR"
