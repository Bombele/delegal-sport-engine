#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : 100% d'alertes charge (27/27) et absence de lot test dans data/incoming/players_import.csv
# Solution : lecture bornée de config/thresholds.json + règle d'alerte stricte + injection lot test + synchro dist + push Git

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

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p "$REPO_DIR/data/incoming" "$REPO_DIR/src/scouting"

# 1. Injection idempotente d'un lot test dans data/incoming/players_import.csv
cat <<'EOF_CSV_TEST' > "$REPO_DIR/data/incoming/players_import.csv.tmp"
player_id,club_id,full_name,primary_position,status,minutes_14d,workload_index
test_crit_01,atletico_nacional,Mateo Uribe Test,MDC,disponible,295,92.0
test_ok_02,atletico_nacional,Samuel Martinez Test,MC,disponible,140,64.0
EOF_CSV_TEST
mv "$REPO_DIR/data/incoming/players_import.csv.tmp" "$REPO_DIR/data/incoming/players_import.csv"
log_info "Lot test injecté dans data/incoming/players_import.csv (2 joueurs)."

# 2. Calibration des alertes de charge dans src/scouting/pro_sources_sync.py selon config/thresholds.json
if [ -f "$REPO_DIR/src/scouting/pro_sources_sync.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" <<'PY_CALIBRATE'
from pathlib import Path
import sys

repo = Path(sys.argv[1]).resolve()
target = repo / "src" / "scouting" / "pro_sources_sync.py"
src = target.read_text(encoding="utf-8")

old_block = """  alerts = [
      p for p in player_rows
      if float(p.get("workload_index") or 0.0) >= 85.0 or float(p.get("minutes_14d") or 0.0) >= 240.0
  ]"""

new_block = """  thresholds_cfg = _read_json_dict(repo_arg / "config" / "thresholds.json")
  wl_cfg = thresholds_cfg.get("workload") if isinstance(thresholds_cfg.get("workload"), dict) else {}
  max_minutes_14d = float(wl_cfg.get("max_minutes_14d") or 270.0)
  max_workload_idx = float(wl_cfg.get("max_workload_index") or 85.0)

  alerts = [
      p for p in player_rows
      if float(p.get("workload_index") or 0.0) >= max_workload_idx
      and float(p.get("minutes_14d") or 0.0) >= max_minutes_14d
  ]"""

if old_block in src:
  src = src.replace(old_block, new_block, 1)
  tmp = target.with_name(f"{target.name}.tmp")
  tmp.write_text(src, encoding="utf-8")
  tmp.replace(target)
  print("OK: calibration seuils appliquée sur pro_sources_sync.py")
elif "max_workload_idx" in src:
  print("OK: calibration seuils déjà présente sur pro_sources_sync.py")
else:
  print("WARN: bloc alerts non trouvé, vérification manuelle requise")
PY_CALIBRATE
  run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/pro_sources_sync.py"
fi

# 3. Exécution bornée de pro_sources_sync.py
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
  "$REPO_DIR/src/scouting/pro_sources_sync.py" "$REPO_DIR" "$CLUB_QUERY" "$API_TEAM_ID"

# 4. Validation, index, synchro dist/ et santé
if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi
if [ -d "$REPO_DIR/web_delegal/dist" ]; then
  mkdir -p "$REPO_DIR/web_delegal/dist/public/data"
  cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
fi
if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi

find "$REPO_DIR" -name "*.tmp" -type f -delete

# 5. Commit & push Git avec disjoncteur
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "fix(scouting): calibration seuils charge et lot test csv m129" >/dev/null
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
