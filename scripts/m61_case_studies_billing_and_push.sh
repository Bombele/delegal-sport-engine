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
  "$REPO_DIR/data/case_studies" \
  "$REPO_DIR/data/catalog" \
  "$REPO_DIR/data/incoming" \
  "$REPO_DIR/src/scouting" \
  "$REPO_DIR/web_delegal/public/data"

cat <<'EOF_CASE_PY' > "$REPO_DIR/src/scouting/build_case_studies.py.tmp"
from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from src.scouting.catalog_store import read_csv_safe, upsert_club_catalog, write_csv_atomic
from src.scouting.ingest_candidates import run_ingestion


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target_path.with_name(f"{target_path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(target_path)


def merge_scouting_csv(csv_path: Path, extra_rows: list[dict[str, str]]) -> None:
    fieldnames = [
        "candidate_id",
        "full_name",
        "position",
        "current_club_or_level",
        "minutes_played",
        "age",
        "source",
        "status",
    ]
    existing = read_csv_safe(csv_path)
    by_id: dict[str, dict[str, str]] = {}
    for r in existing:
        cid = str(r.get("candidate_id") or "").strip()
        if cid:
            by_id[cid] = {col: str(r.get(col) or "").strip() for col in fieldnames}
    for r in extra_rows:
        cid = str(r.get("candidate_id") or "").strip()
        if cid:
            by_id[cid] = {col: str(r.get(col) or "").strip() for col in fieldnames}
    write_csv_atomic(csv_path, fieldnames, list(by_id.values()))


def build_cases(repo_dir: Path) -> int:
    now_iso = utc_now_iso()
    clubs_csv = repo_dir / "data" / "catalog" / "clubs.csv"
    scouting_csv = repo_dir / "data" / "incoming" / "scouting_candidates.csv"
    web_latest_json = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    cases_json_path = repo_dir / "data" / "case_studies" / "cases_billing_sim.json"

    cases_data: list[dict[str, Any]] = [
        {
            "case_id": "case_rdc_tpm",
            "region": "RDC",
            "club_id": "tp_mazembe",
            "club_name": "TP Mazembe",
            "competition_context": "Linafoot / Compétitions Interclubs CAF",
            "video_workflow_status": "prets_pour_indexation_ffmpeg_et_evenements",
            "billing_simulation": {
                "offer_type": "Audit Match + Diagnostic Charge & Recrutement",
                "billing_mode": "forfait_mission",
                "estimated_amount_usd": 1200.0,
                "currency": "USD",
                "simulation_status": "simulation_interne_a_valider",
                "deliverables": [
                    "Payload JSON structuré (sessions, events, gaps, candidates)",
                    "Suivi de charge 14 jours et alertes fatigue/blessure",
                    "Shortlist de candidats scorés selon les lacunes ciblées",
                ],
            },
            "players": [
                {
                    "player_id": "tpm_01",
                    "full_name": "Joël Beya",
                    "primary_position": "MDC",
                    "status": "disponible",
                    "minutes_14d": 265,
                    "workload_index": 88.0,
                },
                {
                    "player_id": "tpm_02",
                    "full_name": "Kevin Mundeko",
                    "primary_position": "DC",
                    "status": "disponible",
                    "minutes_14d": 240,
                    "workload_index": 82.0,
                },
                {
                    "player_id": "tpm_03",
                    "full_name": "Patient Mwamba",
                    "primary_position": "MIL",
                    "status": "incertain",
                    "minutes_14d": 180,
                    "workload_index": 76.0,
                },
            ],
            "sessions": [
                {
                    "session_id": "s_tpm_01",
                    "session_type": "match",
                    "date_iso": "2026-12-12",
                    "opponent_or_focus": "TP Mazembe — Analyse Match CAF / Linafoot",
                    "has_video": True,
                    "source_type": "match_video_pipeline",
                    "confidence_weight": 0.85,
                }
            ],
            "events": [
                {
                    "event_id": "e_tpm_01",
                    "session_id": "s_tpm_01",
                    "match_minute": 79,
                    "category": "perte_balle_haute",
                    "zone_tag": "axe_central",
                    "confidence_weight": 0.85,
                },
                {
                    "event_id": "e_tpm_02",
                    "session_id": "s_tpm_01",
                    "match_minute": 84,
                    "category": "but_encaisse",
                    "zone_tag": "couloir_droit",
                    "confidence_weight": 0.85,
                },
            ],
            "gaps": [
                {
                    "gap_id": "g_tpm_01",
                    "domain": "tactique_physique",
                    "severity": "critique",
                    "title": "Protection axe central et transitions en fin de match",
                    "evidence_count": 4,
                    "confidence_score": 0.85,
                    "target_position": "MDC/DC",
                    "training_action": "Blocs compacts sous fatigue + sorties de balle sous pression.",
                    "recruitment_needed": True,
                }
            ],
            "candidates": [
                {
                    "candidate_id": "c_tpm_01",
                    "full_name": "Glody Likonza",
                    "position": "MDC",
                    "current_club_or_level": "Linafoot / Sélection RDC",
                    "minutes_played": 1620,
                    "age": 26,
                    "source": "case_study_rdc",
                    "status": "a_evaluer",
                }
            ],
        },
        {
            "case_id": "case_ven_caracas",
            "region": "Venezuela",
            "club_id": "caracas_fc",
            "club_name": "Caracas FC",
            "competition_context": "Liga FUTVE / Compétitions Sud-Américaines",
            "video_workflow_status": "prets_pour_indexation_ffmpeg_et_evenements",
            "billing_simulation": {
                "offer_type": "Mission Intégration Données & Diagnostic Club",
                "billing_mode": "mission_1_3_jours_ou_pilote",
                "estimated_amount_usd": 950.0,
                "currency": "USD",
                "simulation_status": "simulation_interne_a_valider",
                "deliverables": [
                    "Normalisation CSV/effectifs et ingestion dans le catalogue persistant",
                    "Identification des zones et minutes critiques sur séquence match",
                    "Tableau de bord décisionnel prêt pour l'encadrement sportif",
                ],
            },
            "players": [
                {
                    "player_id": "ven_01",
                    "full_name": "Brayan Rodríguez",
                    "primary_position": "DC",
                    "status": "disponible",
                    "minutes_14d": 250,
                    "workload_index": 86.0,
                },
                {
                    "player_id": "ven_02",
                    "full_name": "Vicente Rodríguez",
                    "primary_position": "MDC",
                    "status": "disponible",
                    "minutes_14d": 210,
                    "workload_index": 75.0,
                },
            ],
            "sessions": [
                {
                    "session_id": "s_ven_01",
                    "session_type": "match",
                    "date_iso": "2026-12-13",
                    "opponent_or_focus": "Caracas FC — Analyse Match Liga FUTVE",
                    "has_video": True,
                    "source_type": "match_video_pipeline",
                    "confidence_weight": 0.82,
                }
            ],
            "events": [
                {
                    "event_id": "e_ven_01",
                    "session_id": "s_ven_01",
                    "match_minute": 68,
                    "category": "tir_cadre",
                    "zone_tag": "surface_adverse",
                    "confidence_weight": 0.82,
                }
            ],
            "gaps": [
                {
                    "gap_id": "g_ven_01",
                    "domain": "tactique",
                    "severity": "modere",
                    "title": "Solidité défensive sur transitions rapides",
                    "evidence_count": 3,
                    "confidence_score": 0.82,
                    "target_position": "DC/DEF",
                    "training_action": "Cadrage porteur et repli axial coordonné.",
                    "recruitment_needed": True,
                }
            ],
            "candidates": [
                {
                    "candidate_id": "c_ven_01",
                    "full_name": "Rubert Quijada",
                    "position": "DC",
                    "current_club_or_level": "Liga FUTVE",
                    "minutes_played": 1510,
                    "age": 27,
                    "source": "case_study_venezuela",
                    "status": "a_evaluer",
                }
            ],
        },
        {
            "case_id": "case_bel_overijse",
            "region": "Belgique",
            "club_id": "tempo_overijse",
            "club_name": "Tempo Overijse",
            "competition_context": "Football National Belge",
            "video_workflow_status": "prets_pour_indexation_ffmpeg_et_evenements",
            "billing_simulation": {
                "offer_type": "Pack Scouting & Analyse Vidéo Match",
                "billing_mode": "forfait_dossier",
                "estimated_amount_eur": 850.0,
                "currency": "EUR",
                "simulation_status": "simulation_interne_a_valider",
                "deliverables": [
                    "Indexation des moments clés et évaluation des lacunes de poste",
                    "Calcul automatisé du fit_score sur les candidats externes",
                    "Export JSON et synthèse partageable au staff technique",
                ],
            },
            "players": [
                {
                    "player_id": "bel_01",
                    "full_name": "Joren Peeters",
                    "primary_position": "DEF",
                    "status": "disponible",
                    "minutes_14d": 190,
                    "workload_index": 72.0,
                },
                {
                    "player_id": "bel_02",
                    "full_name": "Siebe De Vries",
                    "primary_position": "MIL",
                    "status": "disponible",
                    "minutes_14d": 245,
                    "workload_index": 85.0,
                },
            ],
            "sessions": [
                {
                    "session_id": "s_bel_01",
                    "session_type": "match",
                    "date_iso": "2026-12-14",
                    "opponent_or_focus": "Tempo Overijse — Séquence Match National",
                    "has_video": False,
                    "source_type": "staff_match_review_no_video",
                    "confidence_weight": 0.65,
                }
            ],
            "events": [
                {
                    "event_id": "e_bel_01",
                    "session_id": "s_bel_01",
                    "match_minute": 75,
                    "category": "perte_balle_haute",
                    "zone_tag": "couloir_gauche",
                    "confidence_weight": 0.65,
                }
            ],
            "gaps": [
                {
                    "gap_id": "g_bel_01",
                    "domain": "tactique",
                    "severity": "modere",
                    "title": "Sécurisation couloir gauche et volume entre-lignes",
                    "evidence_count": 2,
                    "confidence_score": 0.75,
                    "target_position": "DEF/MIL",
                    "training_action": "Compensation latérale et ressort propre sous pressing.",
                    "recruitment_needed": False,
                }
            ],
            "candidates": [
                {
                    "candidate_id": "c_bel_01",
                    "full_name": "Bram Vermeulen",
                    "position": "DEF",
                    "current_club_or_level": "National Belge",
                    "minutes_played": 1380,
                    "age": 24,
                    "source": "case_study_belgique",
                    "status": "a_evaluer",
                }
            ],
        },
    ]

    bundle = {
        "schema_version": "1.0.0",
        "generated_at_utc": now_iso,
        "cases_count": len(cases_data),
        "cases": cases_data,
    }
    write_json_atomic(cases_json_path, bundle)

    merged_players: list[dict[str, Any]] = []
    merged_sessions: list[dict[str, Any]] = []
    merged_events: list[dict[str, Any]] = []
    merged_gaps: list[dict[str, Any]] = []
    scouting_csv_rows: list[dict[str, str]] = []

    for cs in cases_data:
        upsert_club_catalog(
            clubs_csv,
            club_name=str(cs["club_name"]),
            country=str(cs["region"]),
            division_or_level=str(cs["competition_context"]),
            sport="football",
            source=str(cs["case_id"]),
        )
        for p in cs["players"]:
            p_copy = dict(p)
            p_copy["club_id"] = cs["club_id"]
            merged_players.append(p_copy)
        for s in cs["sessions"]:
            s_copy = dict(s)
            s_copy["club_id"] = cs["club_id"]
            merged_sessions.append(s_copy)
        for e in cs["events"]:
            e_copy = dict(e)
            e_copy["club_id"] = cs["club_id"]
            merged_events.append(e_copy)
        for g in cs["gaps"]:
            g_copy = dict(g)
            g_copy["club_id"] = cs["club_id"]
            merged_gaps.append(g_copy)
        for c in cs["candidates"]:
            scouting_csv_rows.append(
                {
                    "candidate_id": str(c["candidate_id"]),
                    "full_name": str(c["full_name"]),
                    "position": str(c["position"]),
                    "current_club_or_level": str(c["current_club_or_level"]),
                    "minutes_played": str(c["minutes_played"]),
                    "age": str(c["age"]),
                    "source": str(c["source"]),
                    "status": str(c["status"]),
                }
            )

    merge_scouting_csv(scouting_csv, scouting_csv_rows)

    latest_payload = {
        "schema_version": "1.0.0",
        "generated_at_utc": now_iso,
        "club_id": "multi_club_cases_rdc_ven_bel",
        "active_cases": [
            {
                "case_id": cs["case_id"],
                "region": cs["region"],
                "club_id": cs["club_id"],
                "club_name": cs["club_name"],
                "billing_simulation": cs["billing_simulation"],
            }
            for cs in cases_data
        ],
        "players": merged_players,
        "sessions": merged_sessions,
        "events": merged_events,
        "gaps": merged_gaps,
        "candidates": [],
    }
    write_json_atomic(web_latest_json, latest_payload)

    rc = run_ingestion(repo_dir)
    if rc != 0:
        return rc

    print(f"OK: {len(cases_data)} dossiers multi-clubs generes dans {cases_json_path.relative_to(repo_dir)}")
    print(f"OK: payload actif mis a jour dans {web_latest_json.relative_to(repo_dir)}")
    return 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    return build_cases(repo_arg)


if __name__ == "__main__":
    raise SystemExit(main())
EOF_CASE_PY
mv "$REPO_DIR/src/scouting/build_case_studies.py.tmp" "$REPO_DIR/src/scouting/build_case_studies.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/build_case_studies.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/build_case_studies.py" "$REPO_DIR"
log_info "Dossiers multi-clubs (RDC / Venezuela / Belgique) générés et synchronisés."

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(cases): dossiers multi-clubs rdc ven bel et facturation m61" >/dev/null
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
