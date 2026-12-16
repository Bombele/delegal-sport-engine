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
    "atletico_nacional": {
        "region": "Colombie",
        "club_id": "atletico_nacional",
        "club_name": "Atlético Nacional (NAL)",
        "focus": "Rotation Primera A / coupes, intensité haute et scouting jeunes profils",
        "players": [
            {
                "club_id": "atletico_nacional",
                "player_id": "nal_01",
                "full_name": "Jorman Campuzano",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 252,
                "workload_index": 86.0,
            },
            {
                "club_id": "atletico_nacional",
                "player_id": "nal_02",
                "full_name": "William Tesillo",
                "primary_position": "DC",
                "status": "disponible",
                "minutes_14d": 238,
                "workload_index": 83.5,
            },
            {
                "club_id": "atletico_nacional",
                "player_id": "nal_03",
                "full_name": "Edwin Cardona",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 170,
                "workload_index": 67.5,
            },
        ],
        "gap": {
            "club_id": "atletico_nacional",
            "gap_id": "g_nal_01",
            "domain": "intensite_transitions",
            "severity": "critique",
            "title": "Maintien de l'intensité de pressing et sorties verticales après la 70e minute",
            "evidence_count": 4,
            "confidence_score": 0.88,
            "target_position": "MDC",
            "training_action": "Séquences de récupération axiale et relances verticales sous pression contrôlée.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_nal_01",
            "full_name": "Juan Pablo Ramírez",
            "position": "MDC",
            "current_club_or_level": "Primera A / Cantera Colombie",
            "fit_score": 89.5,
            "status": "a_evaluer",
        },
    },
    "millonarios": {
        "region": "Colombie",
        "club_id": "millonarios",
        "club_name": "Millonarios FC (Bogotá)",
        "focus": "Structuration jeu collectif, fraîcheur effectif et scouting milieux/aides",
        "players": [
            {
                "club_id": "millonarios",
                "player_id": "mil_01",
                "full_name": "David Mackalister Silva",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 244,
                "workload_index": 84.5,
            },
            {
                "club_id": "millonarios",
                "player_id": "mil_02",
                "full_name": "Andrés Llinás",
                "primary_position": "DC",
                "status": "disponible",
                "minutes_14d": 225,
                "workload_index": 79.0,
            },
        ],
        "gap": {
            "club_id": "millonarios",
            "gap_id": "g_mil_01",
            "domain": "intensite_transitions",
            "severity": "modere",
            "title": "Répétition des sorties courtes sous pressing haut après la 70e minute",
            "evidence_count": 3,
            "confidence_score": 0.84,
            "target_position": "MIL",
            "training_action": "Circuits de conservation et transitions rapides sous intensité contrôlée.",
            "recruitment_needed": False,
        },
        "candidate": {
            "candidate_id": "cand_mil_01",
            "full_name": "Daniel Ruiz",
            "position": "MIL",
            "current_club_or_level": "Primera A / Talents Colombie",
            "fit_score": 86.5,
            "status": "a_evaluer",
        },
    },
    "america_de_cali": {
        "region": "Colombie",
        "club_id": "america_de_cali",
        "club_name": "América de Cali",
        "focus": "Intensité offensive, gestion charge 14j et recrutement ciblé",
        "players": [
            {
                "club_id": "america_de_cali",
                "player_id": "ame_01",
                "full_name": "Juan Fernando Quintero",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 248,
                "workload_index": 85.5,
            },
            {
                "club_id": "america_de_cali",
                "player_id": "ame_02",
                "full_name": "Éder Álvarez Balanta",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 210,
                "workload_index": 77.0,
            },
        ],
        "gap": {
            "club_id": "america_de_cali",
            "gap_id": "g_ame_01",
            "domain": "equilibre_defensif",
            "severity": "critique",
            "title": "Équilibre défensif sur transitions adverses en fin de match",
            "evidence_count": 4,
            "confidence_score": 0.86,
            "target_position": "MDC",
            "training_action": "Couverture d'axe et repli rapide à intensité dosée.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_ame_01",
            "full_name": "Josen Escobar",
            "position": "MDC",
            "current_club_or_level": "Primera A / Promesses Colombie",
            "fit_score": 87.5,
            "status": "a_evaluer",
        },
    },
    "rsc_anderlecht": {
        "region": "Belgique",
        "club_id": "rsc_anderlecht",
        "club_name": "RSC Anderlecht (Club Unique)",
        "focus": "Rotation effectif D1 / Europe, intégration jeunes et intensité haute",
        "players": [
            {
                "club_id": "rsc_anderlecht",
                "player_id": "rsca_01",
                "full_name": "Yari Verschaeren",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 250,
                "workload_index": 86.5,
            },
            {
                "club_id": "rsc_anderlecht",
                "player_id": "rsca_02",
                "full_name": "Jan-Carlo Simic",
                "primary_position": "DC",
                "status": "disponible",
                "minutes_14d": 245,
                "workload_index": 85.0,
            },
            {
                "club_id": "rsc_anderlecht",
                "player_id": "rsca_03",
                "full_name": "Mario Stroeykens",
                "primary_position": "MIL",
                "status": "disponible",
                "minutes_14d": 165,
                "workload_index": 66.0,
            },
        ],
        "gap": {
            "club_id": "rsc_anderlecht",
            "gap_id": "g_rsca_01",
            "domain": "intensite_transitions",
            "severity": "critique",
            "title": "Maintien du pressing axial et transitions rapides après la 70e minute",
            "evidence_count": 4,
            "confidence_score": 0.87,
            "target_position": "MIL",
            "training_action": "Séquences de contre-pressing axial et sorties sous pression à dosage contrôlé.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_rsca_01",
            "full_name": "Enzo Sternal",
            "position": "MIL",
            "current_club_or_level": "Formation / Championnat Jeunes BE-FR",
            "fit_score": 88.0,
            "status": "a_evaluer",
        },
    },
    "overijse": {
        "region": "Belgique",
        "club_id": "tempo_overijse",
        "club_name": "Tempo Overijse (POC André)",
        "focus": "Preuve de concept légère : charge 14j, fraîcheur fin de match et dosage",
        "players": [
            {
                "club_id": "tempo_overijse",
                "player_id": "ovj_01",
                "full_name": "Joren Peeters",
                "primary_position": "DEF",
                "status": "disponible",
                "minutes_14d": 242,
                "workload_index": 85.5,
            },
            {
                "club_id": "tempo_overijse",
                "player_id": "ovj_02",
                "full_name": "Wout Vermeulen",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 170,
                "workload_index": 67.0,
            },
        ],
        "gap": {
            "club_id": "tempo_overijse",
            "gap_id": "g_ovj_01",
            "domain": "fraicheur_bloc",
            "severity": "modere",
            "title": "Gestion de la fatigue collective en fin de période",
            "evidence_count": 3,
            "confidence_score": 0.82,
            "target_position": "MDC",
            "training_action": "Blocs compacts et relances courtes sous fatigue modérée.",
            "recruitment_needed": False,
        },
        "candidate": {
            "candidate_id": "cand_ovj_01",
            "full_name": "Lander Claeys",
            "position": "MDC",
            "current_club_or_level": "Nationale / Région Bruxelloise & Brabant",
            "fit_score": 81.5,
            "status": "a_evaluer",
        },
    },
    "colombie": {
        "region": "Colombie",
        "club_id": "atletico_nacional",
        "club_name": "Atlético Nacional (NAL)",
        "focus": "Détection jeunes profils, projection progression et score d'adéquation",
        "players": [
            {
                "club_id": "atletico_nacional",
                "player_id": "co_01",
                "full_name": "Juan Arias",
                "primary_position": "MDC",
                "status": "disponible",
                "minutes_14d": 215,
                "workload_index": 78.0,
            },
        ],
        "gap": {
            "club_id": "atletico_nacional",
            "gap_id": "g_co_01",
            "domain": "scouting_projection",
            "severity": "modere",
            "title": "Couverture défensive et relance verticale sous pressing",
            "evidence_count": 3,
            "confidence_score": 0.83,
            "target_position": "MDC",
            "training_action": "Sorties verticales orientées et duels de récupération.",
            "recruitment_needed": True,
        },
        "candidate": {
            "candidate_id": "cand_co_01",
            "full_name": "Alejandro Restrepo",
            "position": "MDC",
            "current_club_or_level": "Primera A / Cantera Colombie",
            "fit_score": 89.0,
            "status": "a_evaluer",
        },
    },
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


def load_external_payload_if_present(raw_args: list[str]) -> dict[str, Any] | None:
    for arg in raw_args:
        cand = Path(arg)
        if cand.exists() and cand.is_file() and cand.suffix.lower() == ".json":
            loaded = json.loads(cand.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                loaded.setdefault("schema_version", "1.0.0")
                loaded.setdefault("generated_at_utc", utc_now_iso())
                loaded.setdefault("club_id", "custom_imported_club")
                loaded.setdefault("active_cases", [])
                loaded.setdefault("players", [])
                loaded.setdefault("sessions", [])
                loaded.setdefault("events", [])
                loaded.setdefault("gaps", [])
                loaded.setdefault("candidates", [])
                return loaded
    return None


def build_multi_country_payload(selected_countries: list[str]) -> dict[str, Any]:
    normalized: list[str] = []
    for c in selected_countries:
        key = str(c or "").strip().lower().replace(" ", "_")
        if key in ("nal", "nacional", "atletico_nacional_lab"):
            key = "atletico_nacional"
        elif key in ("anderlecht", "rsca"):
            key = "rsc_anderlecht"
        elif key in ("colombia", "colombie_scouting"):
            key = "colombie"
        elif key in ("tempo_overijse", "andre"):
            key = "overijse"
        if key in COUNTRY_SCENARIOS and key not in normalized:
            normalized.append(key)
    if not normalized:
        normalized = ["atletico_nacional", "rsc_anderlecht", "overijse"]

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
                "source_mode": "fm_single_or_multi_preset",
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
                "source_type": "fm_preset_case",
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

    scope_club_id = str(COUNTRY_SCENARIOS[normalized[0]]["club_id"]) if len(normalized) == 1 else "fm_multi_club_preset"

    return {
        "schema_version": "1.0.0",
        "generated_at_utc": utc_now_iso(),
        "club_id": scope_club_id,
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
    extra_args = sys.argv[2:] if len(sys.argv) > 2 else ["atletico_nacional"]
    imported = load_external_payload_if_present(extra_args)
    payload = imported if imported is not None else build_multi_country_payload(extra_args)
    out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    write_json_atomic(out_path, payload)
    print(
        f"OK: club_id={payload.get('club_id')} | presets={','.join(payload.get('test_countries', ['custom']))} -> {len(payload.get('players', []))} joueur(s), {len(payload.get('gaps', []))} lacune(s), {len(payload.get('candidates', []))} candidat(s)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
