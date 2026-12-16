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
