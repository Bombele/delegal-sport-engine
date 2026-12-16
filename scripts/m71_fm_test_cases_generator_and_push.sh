#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=15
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
  "$REPO_DIR/src/scouting" \
  "$REPO_DIR/web_delegal/public/data"

cat <<'EOF_GEN_PY' > "$REPO_DIR/src/scouting/generate_fm_test_cases.py.tmp"
from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_PLAYERS = 40
MAX_GAPS = 20
MAX_CANDIDATES = 30

COUNTRY_SCENARIOS: dict[str, dict[str, Any]] = {
    "belgique": {
        "region": "Belgique",
        "club_id": "tempo_overijse_lab",
        "club_name": "Tempo Overijse (Cas Test BE)",
        "focus": "Rotation effectif, gestion charge 14j et développement postes clés",
        "players": [
            {
                "club_id": "tempo_overijse_lab",
                "player_id": "be_01",
                "full_name": "Lucas Peeters",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 255,
                "workload_index": 87.0,
            },
            {
                "club_id": "tempo_overijse_lab",
                "player_id": "be_02",
                "full_name": "Bram Janssens",
                "primary_position": "DC",
                "status": "disponible",
                "minutes_14d": 175,
                "workload_index": 68.0,
            },
        ],
        "gap": {
            "club_id": "tempo_overijse_lab",
            "gap_id": "g_be_01",
            "domain": "physique_tactique",
            "severity": "critique",
            "title": "Baisse d'intensité au pressing axial après la 70e minute",
            "evidence_count": 3,
            "confidence_score": 0.84,
            "target_position": "MDC",
            "training_action": "Séquences de replacement axial et sorties sous pression à intensité contrôlée.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_be_01",
            "full_name": "Théo Vandenberghe",
            "position": "MDC",
            "current_club_or_level": "2e Division / Formation BE",
            "fit_score": 84.5,
            "status": "a_evaluer",
        },
    },
    "france": {
        "region": "France",
        "club_id": "fr_tactical_lab",
        "club_name": "Club Ligue / Formation FR (Cas Test FR)",
        "focus": "Intensité haute, densité match/réserve et lacune poste ciblée",
        "players": [
            {
                "club_id": "fr_tactical_lab",
                "player_id": "fr_01",
                "full_name": "Yanis Moreau",
                "primary_position": "DC",
                "status": "incertain",
                "minutes_14d": 270,
                "workload_index": 90.0,
            },
            {
                "club_id": "fr_tactical_lab",
                "player_id": "fr_02",
                "full_name": "Enzo Laurent",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 160,
                "workload_index": 64.0,
            },
        ],
        "gap": {
            "club_id": "fr_tactical_lab",
            "gap_id": "g_fr_01",
            "domain": "tactique_transition",
            "severity": "modere",
            "title": "Transitions défensives sur pertes de balle en zone médiane",
            "evidence_count": 4,
            "confidence_score": 0.86,
            "target_position": "DC",
            "training_action": "Coordination charnière centrale et couverture profondeur sur transition rapide.",
            "recruitment_needed": False,
        },
        "candidate": {
            "candidate_id": "cand_fr_01",
            "full_name": "Noah Diallo",
            "position": "DC",
            "current_club_or_level": "National / Espoirs FR",
            "fit_score": 87.0,
            "status": "a_evaluer",
        },
    },
    "argentine": {
        "region": "Argentine",
        "club_id": "ar_scouting_lab",
        "club_name": "Club Primera / Reserva AR (Cas Test AR)",
        "focus": "Scouting potentiel, duos d'intensité et gestion charge",
        "players": [
            {
                "club_id": "ar_scouting_lab",
                "player_id": "ar_01",
                "full_name": "Facundo Herrera",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 220,
                "workload_index": 79.0,
            },
        ],
        "gap": {
            "club_id": "ar_scouting_lab",
            "gap_id": "g_ar_01",
            "domain": "creation_tempo",
            "severity": "modere",
            "title": "Fluidité de sortie de balle face au bloc haut adverse",
            "evidence_count": 3,
            "confidence_score": 0.81,
            "target_position": "MIL",
            "training_action": "Jeu court sous pression et orientations de réception entre les lignes.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_ar_01",
            "full_name": "Tomás Giménez",
            "position": "MIL",
            "current_club_or_level": "Primera / Reserva AR",
            "fit_score": 85.0,
            "status": "a_evaluer",
        },
    },
    "afrique_du_sud": {
        "region": "Afrique du Sud",
        "club_id": "za_afrique_lab",
        "club_name": "Club Premiership / Academy ZA (Cas Test ZA)",
        "focus": "Rythme élevé, fraîcheur en fin de match et scouting régional",
        "players": [
            {
                "club_id": "za_afrique_lab",
                "player_id": "za_01",
                "full_name": "Sipho Nkosi",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 245,
                "workload_index": 85.5,
            },
        ],
        "gap": {
            "club_id": "za_afrique_lab",
            "gap_id": "g_za_01",
            "domain": "endurance_bloc",
            "severity": "critique",
            "title": "Maintien de la distance entre les lignes dans le dernier quart d'heure",
            "evidence_count": 3,
            "confidence_score": 0.82,
            "target_position": "MDC",
            "training_action": "Travail aérobie spécifique avec consignes de bloc médian.",
            "recruitment_needed": False,
        },
        "candidate": {
            "candidate_id": "cand_za_01",
            "full_name": "Thabo Mokoena",
            "position": "MDC",
            "current_club_or_level": "Premiership / Reserve ZA",
            "fit_score": 83.0,
            "status": "a_evaluer",
        },
    },
}


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target_path.with_name(f"{target_path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(target_path)


def build_multi_country_payload(selected_countries: list[str]) -> dict[str, Any]:
    normalized: list[str] = []
    for c in selected_countries:
        key = str(c or "").strip().lower().replace(" ", "_")
        if key in COUNTRY_SCENARIOS and key not in normalized:
            normalized.append(key)
    if not normalized:
        normalized = ["belgique", "france", "argentine", "afrique_du_sud"]

    active_cases: list[dict[str, Any]] = []
    players: list[dict[str, Any]] = []
    sessions: list[dict[str, Any]] = []
    events: list[dict[str, Any]] = []
    gaps: list[dict[str, Any]] = []
    candidates: list[dict[str, Any]] = []

    for idx, key in enumerate(normalized, start=1):
        sc = COUNTRY_SCENARIOS[key]
        club_id = str(sc["club_id"])
        active_cases.append(
            {
                "case_id": f"fm_case_{idx}_{key}",
                "region": sc["region"],
                "club_id": club_id,
                "club_name": sc["club_name"],
                "focus": sc["focus"],
                "source_mode": "fm_test_simulation",
            }
        )
        for p in sc["players"]:
            if len(players) < MAX_PLAYERS:
                players.append(dict(p))
        sessions.append(
            {
                "club_id": club_id,
                "session_id": f"s_fm_{idx}",
                "session_type": "match",
                "date_iso": "2026-12-16",
                "opponent_or_focus": f"{sc['club_name']} — {sc['focus']}",
                "has_video": True,
                "source_type": "fm_test_case",
                "confidence_weight": 0.85,
            }
        )
        events.append(
            {
                "club_id": club_id,
                "event_id": f"e_fm_{idx}",
                "session_id": f"s_fm_{idx}",
                "match_minute": 74 + idx,
                "category": "perte_balle_haute",
                "zone_tag": "axe_central",
                "confidence_weight": 0.84,
            }
        )
        if len(gaps) < MAX_GAPS:
            gaps.append(dict(sc["gap"]))
        if len(candidates) < MAX_CANDIDATES:
            candidates.append(dict(sc["candidate"]))

    return {
        "schema_version": "1.0.0",
        "generated_at_utc": utc_now_iso(),
        "club_id": "fm_multi_country_lab",
        "test_countries": normalized,
        "active_cases": active_cases,
        "players": players,
        "sessions": sessions,
        "events": events,
        "gaps": gaps,
        "candidates": candidates,
    }


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    raw_countries = sys.argv[2:] if len(sys.argv) > 2 else ["belgique", "france", "argentine", "afrique_du_sud"]
    payload = build_multi_country_payload(raw_countries)
    out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    write_json_atomic(out_path, payload)
    print(
        f"OK: cas de test FM generes ({', '.join(payload['test_countries'])}) -> {len(payload['players'])} joueur(s), {len(payload['gaps'])} lacune(s), {len(payload['candidates'])} candidat(s)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
EOF_GEN_PY
mv "$REPO_DIR/src/scouting/generate_fm_test_cases.py.tmp" "$REPO_DIR/src/scouting/generate_fm_test_cases.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/generate_fm_test_cases.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/generate_fm_test_cases.py" "$REPO_DIR" belgique france argentine afrique_du_sud
if [ -f "$REPO_DIR/src/scouting/training_recommendations.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/training_recommendations.py" "$REPO_DIR" "2.0"
fi
log_info "Cas de test multi-pays générés et enrichis."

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(scouting): generateur cas de test multi-pays fm m71" >/dev/null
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
