from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_PLAYERS = 24


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def build_poc_club_payload(club_id: str = "atletico_nacional") -> dict[str, Any]:
  cid = str(club_id or "atletico_nacional").strip() or "atletico_nacional"
  roster = [
      ("p_01", "Franco Armani", "GB", "disponible", 210, 72.0, 82.0, 81.0, 78.0, 77.0),
      ("p_02", "Andrés Román", "DD", "disponible", 246, 85.0, 79.0, 80.0, 83.0, 73.5),
      ("p_03", "William Tesillo", "DC", "disponible", 240, 83.5, 77.0, 81.0, 81.0, 74.0),
      ("p_04", "César Haydar", "DC", "disponible", 195, 76.0, 75.0, 79.0, 80.0, 77.0),
      ("p_05", "Samuel Velásquez", "DG", "incertain", 232, 82.0, 76.0, 78.0, 79.0, 72.0),
      ("p_06", "Jorman Campuzano", "MDC", "disponible", 254, 86.5, 79.0, 82.0, 80.0, 72.0),
      ("p_07", "Mateus Uribe", "MC", "disponible", 228, 81.0, 81.0, 82.0, 80.0, 75.5),
      ("p_08", "Juan Rengifo", "MIL", "disponible", 180, 71.0, 82.0, 80.0, 75.0, 78.0),
      ("p_09", "Yerson Perlaza", "MOD", "disponible", 190, 74.5, 80.0, 78.0, 79.0, 76.5),
      ("p_10", "Kévin Parra", "MOG", "blesse", 95, 62.0, 81.0, 77.0, 74.0, 68.0),
      ("p_11", "Cristian Arango", "AC", "disponible", 235, 80.5, 83.0, 81.0, 80.0, 76.0),
      ("p_12", "Andrés Reyes", "DC", "blesse", 60, 58.0, 74.0, 76.0, 77.0, 67.0),
  ]

  players: list[dict[str, Any]] = []
  for pid, name, pos, status, mins, wl, tech, tact, phys, fresh in roster[:MAX_PLAYERS]:
    players.append(
        {
            "club_id": cid,
            "player_id": pid,
            "full_name": name,
            "primary_position": pos,
            "status": status,
            "minutes_14d": mins,
            "workload_index": wl,
            "playstyle": "rotation_et_intensite_club",
            "weakest_criterion": "endurance_fraicheur" if fresh < 75.0 else "physique",
            "ratings": {
                "technique": tech,
                "tactique": tact,
                "physique": phys,
                "endurance_fraicheur": fresh,
            },
            "individual_training_plan": (
                "Récupération active et décharge partielle."
                if status in ("blesse", "incertain") or wl >= 85.0
                else "Maintien rythme et sorties verticales."
            ),
        }
    )

  return {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "source_mode": "poc_benchmark_roster",
      "active_cases": [
          {
              "case_id": f"poc_case_{cid}",
              "region": "Colombie",
              "club_id": cid,
              "club_name": "Atlético Nacional S.A. (Audit POC)",
              "focus": "Audit effectif multi-postes, statuts blessure/incertitude, charge 14j et recrutement",
              "source_mode": "poc_benchmark_roster",
          }
      ],
      "players": players,
      "sessions": [
          {
              "club_id": cid,
              "session_id": "s_poc_01",
              "session_type": "match",
              "date_iso": "2026-12-16",
              "opponent_or_focus": "Audit POC — Rotation effectif & transitions",
              "has_video": True,
              "source_type": "poc_benchmark",
              "confidence_weight": 0.88,
          }
      ],
      "events": [
          {
              "club_id": cid,
              "event_id": "e_poc_01",
              "session_id": "s_poc_01",
              "match_minute": 72,
              "category": "perte_balle_haute",
              "zone_tag": "axe_central",
              "confidence_weight": 0.86,
          },
          {
              "club_id": cid,
              "event_id": "e_poc_02",
              "session_id": "s_poc_01",
              "match_minute": 81,
              "category": "transition_defensive",
              "zone_tag": "couloir_droit",
              "confidence_weight": 0.84,
          },
      ],
      "gaps": [
          {
              "club_id": cid,
              "gap_id": "g_poc_01",
              "domain": "rotation_effectif",
              "severity": "critique",
              "title": "Densité défensive et fraîcheur au milieu après la 70e minute",
              "evidence_count": 4,
              "confidence_score": 0.88,
              "target_position": "MDC",
              "training_action": "Rotation ciblée et séquences de repli axial dosées.",
              "recruitment_needed": True,
          }
      ],
      "candidates": [
          {
              "candidate_id": "cand_poc_01",
              "full_name": "Juan Pablo Ramírez",
              "position": "MDC",
              "current_club_or_level": "Primera A / Cantera Colombie",
              "fit_score": 89.0,
              "status": "a_evaluer",
          },
          {
              "candidate_id": "cand_poc_02",
              "full_name": "Sebastián Guzmán",
              "position": "DC",
              "current_club_or_level": "Primera A / Défenseurs Colombie",
              "fit_score": 85.5,
              "status": "a_evaluer",
          },
      ],
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  club_arg = sys.argv[2] if len(sys.argv) > 2 else "atletico_nacional"
  payload = build_poc_club_payload(club_arg)
  out_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  write_json_atomic(out_path, payload)
  print(f"OK: poc_club_dataset ({club_arg}) -> {len(payload['players'])} joueur(s)")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
