from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_SQUAD = 40


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def build_atletico_nacional_payload() -> dict[str, Any]:
  # Base issue des captures FM Atlético Nacional S.A. (saison 2026)
  squad_rows = [
      ("nal_01", "Franco Armani", "GB", "disponible", 1980, 72.0, 81, 80, 78, 76, "gardien_relance", "technique"),
      ("nal_25", "Luis Marquínez", "GB", "disponible", 900, 66.0, 76, 74, 75, 79, "gardien_ligne", "technique"),
      ("nal_44", "Kevin Cataño", "GB", "incertain", 360, 62.0, 73, 72, 73, 74, "gardien_reserve", "endurance_fraicheur"),
      ("nal_06", "Andrés Román", "DD", "disponible", 3410, 86.5, 79, 80, 83, 71.0, "lateral_offensif", "endurance_fraicheur"),
      ("nal_27", "Yeicar Perlaza", "DD", "disponible", 1350, 76.0, 76, 76, 79, 75.5, "lateral_equilibre", "physique"),
      ("nal_20", "Milton Casco", "DG", "disponible", 2520, 82.0, 80, 82, 77, 72.0, "lateral_interieur", "endurance_fraicheur"),
      ("nal_33", "Samuel Velásquez", "DG", "disponible", 1642, 77.0, 77, 77, 78, 76.0, "lateral_couloir", "physique"),
      ("nal_16", "William Tesillo", "DC", "disponible", 3074, 84.0, 77, 81, 80, 72.5, "defenseur_relance", "endurance_fraicheur"),
      ("nal_04", "César Haydar", "DC", "disponible", 2092, 79.0, 75, 78, 81, 75.0, "stoppeur_duels", "technique"),
      ("nal_03", "Néider Parra", "DC", "disponible", 1729, 76.5, 75, 76, 79, 77.0, "defenseur_jeune", "tactique"),
      ("nal_15", "Andrés Reyes", "DC", "blesse", 1052, 58.0, 74, 77, 80, 66.0, "defenseur_axial", "endurance_fraicheur"),
      ("nal_05", "Cristián Uribe", "DD", "blesse", 450, 54.0, 73, 74, 76, 68.0, "lateral_formation", "physique"),
      ("nal_21", "Jorman Campuzano", "MDC", "disponible", 2708, 86.0, 79, 82, 80, 70.5, "sentinelle_recuperation", "endurance_fraicheur"),
      ("nal_08", "Mateus Uribe", "MC", "disponible", 1994, 81.5, 81, 82, 80, 73.0, "relayeur_box_to_box", "endurance_fraicheur"),
      ("nal_80", "Juan Zapata", "MDC", "disponible", 1566, 77.5, 76, 78, 79, 75.0, "milieu_defensif", "technique"),
      ("nal_14", "Elkin Rivero", "MDC", "disponible", 980, 72.0, 75, 76, 77, 77.5, "milieu_recuperation", "tactique"),
      ("nal_10", "Edwin Cardona", "MC", "disponible", 1899, 79.0, 86, 84, 72, 74.0, "createur_entre_lignes", "physique"),
      ("nal_19", "Juan Manuel Rengifo", "MC", "disponible", 2560, 82.5, 80, 79, 78, 75.5, "milieu_projection", "tactique"),
      ("nal_22", "Elías Cabrera", "MC", "disponible", 1177, 74.0, 78, 77, 76, 76.5, "relayeur_technique", "physique"),
      ("nal_29", "Andrés Sarmiento", "MOG", "disponible", 2463, 83.0, 81, 79, 81, 73.5, "ailier_percussion", "endurance_fraicheur"),
      ("nal_99", "Ian Poveda", "MOD", "disponible", 1290, 75.5, 82, 78, 79, 76.0, "ailier_dribleur", "endurance_fraicheur"),
      ("nal_07", "Marlos Moreno", "MOG", "disponible", 1778, 78.5, 81, 78, 81, 74.5, "ailier_transition", "tactique"),
      ("nal_13", "Nicolás Rodríguez", "MOG", "disponible", 1439, 76.0, 79, 77, 78, 76.0, "ailier_couloir", "technique"),
      ("nal_30", "Kevin Parra", "MOD", "disponible", 840, 71.0, 78, 75, 79, 78.0, "ailier_jeune", "tactique"),
      ("nal_09", "Alfredo Morelos", "AC", "disponible", 2634, 84.5, 81, 80, 83, 72.0, "avant_centre_pivot", "endurance_fraicheur"),
      ("nal_17", "Cristian Arango", "AC", "disponible", 2100, 81.0, 83, 82, 81, 74.5, "attaquant_mobile", "physique"),
      ("nal_32", "Emilio Aristizábal", "AC", "blesse", 620, 56.0, 76, 75, 77, 67.0, "avant_centre_jeune", "endurance_fraicheur"),
  ]

  players: list[dict[str, Any]] = []
  for pid, name, pos, st, mins, wl, tech, tact, phys, fresh, style, weak in squad_rows[:MAX_SQUAD]:
    players.append(
        {
            "club_id": "atletico_nacional",
            "player_id": pid,
            "full_name": name,
            "primary_position": pos,
            "status": st,
            "minutes_14d": mins,
            "workload_index": wl,
            "playstyle": style,
            "weakest_criterion": weak,
            "ratings": {
                "technique": tech,
                "tactique": tact,
                "physique": phys,
                "endurance_fraicheur": fresh,
            },
            "individual_training_plan": (
                "Protocole de reprise et décharge contrôlée."
                if st in ("blesse", "incertain") or wl >= 85.0
                else "Entretien de la fraîcheur et coordination tactique."
            ),
        }
    )

  return {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": "atletico_nacional",
      "source_mode": "fm_squad_benchmark",
      "active_cases": [
          {
              "case_id": "case_nal_2026",
              "region": "Colombie / Liga BetPlay",
              "club_id": "atletico_nacional",
              "club_name": "Atlético Nacional S.A.",
              "focus": "Benchmark effectif FM 2026 : rotation défense/milieu, charge et transitions",
              "source_mode": "fm_squad_benchmark",
          }
      ],
      "players": players,
      "sessions": [
          {
              "club_id": "atletico_nacional",
              "session_id": "nal_s_01",
              "session_type": "match",
              "date_iso": "2026-12-13",
              "opponent_or_focus": "Once Caldas — Analyse transitions & coups de pied arrêtés",
              "has_video": True,
              "source_type": "fm_squad_benchmark",
              "confidence_weight": 0.88,
          }
      ],
      "events": [
          {
              "club_id": "atletico_nacional",
              "event_id": "nal_ev_01",
              "session_id": "nal_s_01",
              "match_minute": 28,
              "category": "transition_rapide",
              "zone_tag": "couloir_droit",
              "confidence_weight": 0.86,
          },
          {
              "club_id": "atletico_nacional",
              "event_id": "nal_ev_02",
              "session_id": "nal_s_01",
              "match_minute": 67,
              "category": "bloc_milieu_sous_pression",
              "zone_tag": "axe_central",
              "confidence_weight": 0.84,
          },
      ],
      "gaps": [
          {
              "club_id": "atletico_nacional",
              "gap_id": "nal_gap_01",
              "domain": "rotation_et_fraicheur",
              "severity": "critique",
              "title": "Charge élevée sur latéraux / sentinelle et absences en défense centrale",
              "evidence_count": 4,
              "confidence_score": 0.87,
              "target_position": "DC",
              "training_action": "Alternance des charges sur 72h et gestion des retours de blessure.",
              "recruitment_needed": True,
          }
      ],
      "candidates": [
          {
              "candidate_id": "nal_cand_01",
              "full_name": "Défenseur Central Gaucher — Profil Relance & Duels",
              "position": "DC",
              "current_club_or_level": "Primera A / Marché Sud-Américain",
              "fit_score": 88.5,
              "status": "a_evaluer",
          }
      ],
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  payload = build_atletico_nacional_payload()
  write_json_atomic(out_path, payload)
  print(f"OK: base Atlético Nacional injectée -> {len(payload['players'])} joueurs dans {out_path}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
