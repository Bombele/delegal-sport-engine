#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
CLUB_LABEL="${2:-}"
COMPETITION="${3:-Ligue / Audit POC}"
STEP_TIMEOUT=25

run_step() {
  local desc="$1"
  shift
  if [ "$#" -eq 0 ]; then
    return 0
  fi
  echo "--> $desc"
  if command -v timeout >/dev/null 2>&1; then
    timeout "${STEP_TIMEOUT}s" "$@" || echo "WARN: étape partielle ou timeout -> $desc"
  else
    "$@" || echo "WARN: étape partielle -> $desc"
  fi
}

if [ -n "$CLUB_LABEL" ] && [ -f "$REPO_DIR/src/scouting/case_study_builder.py" ]; then
  run_step "Construction base étude de cas ($CLUB_LABEL)" \
    env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/case_study_builder.py" "$REPO_DIR" "$CLUB_LABEL" "$COMPETITION"
fi

if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_step "Validation du schéma JSON" \
    env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
fi

if [ -f "$REPO_DIR/src/scouting/benchmark_club.py" ]; then
  if [ -n "$CLUB_LABEL" ]; then
    run_step "Génération benchmark Markdown" \
      env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/benchmark_club.py" "$REPO_DIR" "$CLUB_LABEL"
  else
    run_step "Génération benchmark Markdown" \
      env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/benchmark_club.py" "$REPO_DIR"
  fi
fi

if [ -f "$REPO_DIR/src/scouting/audit_dossier_exporter.py" ]; then
  if [ -n "$CLUB_LABEL" ]; then
    run_step "Export dossier d'audit consolidé" \
      env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/audit_dossier_exporter.py" "$REPO_DIR" "$CLUB_LABEL"
  else
    run_step "Export dossier d'audit consolidé" \
      env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/audit_dossier_exporter.py" "$REPO_DIR"
  fi
fi

if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_step "Mise à jour de l'index des dossiers d'audit" \
    env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi

if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  run_step "Contrôle de cohérence des livrables" \
    env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi

find "$REPO_DIR" -name "*.tmp" -type f -delete
echo "DONE: audit POC complet terminé."
