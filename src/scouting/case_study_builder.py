from __future__ import annotations

import json
import re
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any

MAX_ROSTER = 25


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _slug_id(raw: str) -> str:
  s = re.sub(r"[^a-zA-Z0-9_-]+", "_", str(raw or "club_poc").strip().lower()).strip("_")
  return s or "club_poc"


def build_case_study_bundle(club_label: str, competition: str = "Ligue / Tournoi POC") -> dict[str, dict[str, Any]]:
  label = str(club_label or "Club POC").strip() or "Club POC"
  cid = _slug_id(label)
  today = datetime.now(timezone.utc).date()

  roster_spec = [
      ("01", "Gardien Titulaire", "GB", "disponible", 190, 71.0, 80.0, 79.0, 77.0, 78.0, 18),
      ("02", "Latéral Droit", "DD", "disponible", 244, 85.5, 78.0, 79.0, 82.0, 72.5, 5),
      ("03", "Défenseur Central A", "DC", "disponible", 238, 83.0, 76.0, 80.0, 81.0, 73.0, 9),
      ("04", "Défenseur Central B", "DC", "incertain", 215, 79.5, 75.0, 78.0, 80.0, 71.5, 4),
      ("05", "Latéral Gauche", "DG", "disponible", 225, 81.0, 77.0, 79.0, 80.0, 74.0, 14),
      ("06", "Milieu Récupérateur", "MDC", "disponible", 252, 86.0, 79.0, 82.0, 79.0, 71.0, 6),
      ("07", "Milieu Relayeur", "MC", "disponible", 220, 80.0, 81.0, 81.0, 79.0, 75.0, 11),
      ("08", "Milieu Offensif / Relayeur", "MIL", "disponible", 185, 73.0, 82.0, 80.0, 76.0, 77.5, 16),
      ("09", "Ailier Droit", "MOD", "disponible", 195, 75.0, 80.0, 78.0, 79.0, 76.0, 8),
      ("10", "Ailier Gauche", "MOG", "blesse", 80, 58.0, 81.0, 77.0, 75.0, 67.0, 3),
      ("11", "Avant-Centre", "AC", "disponible", 230, 81.5, 82.0, 80.0, 79.0, 74.5, 12),
  ]

  players: list[dict[str, Any]] = []
  contract_profiles: list[dict[str, Any]] = []
  op_statuses: list[dict[str, Any]] = []

  for num, role_lbl, pos, st, mins, wl, tech, tact, phys, fresh, months_rem in roster_spec[:MAX_ROSTER]:
    pid = f"{cid}_p{num}"
    full_name = f"{role_lbl} ({label})"
    players.append(
        {
            "club_id": cid,
            "player_id": pid,
            "full_name": full_name,
            "primary_position": pos,
            "status": st,
            "minutes_14d": mins,
            "workload_index": wl,
            "playstyle": "etude_cas_poc",
            "weakest_criterion": "endurance_fraicheur" if fresh < 74.0 else "physique",
            "ratings": {
                "technique": tech,
                "tactique": tact,
                "physique": phys,
                "endurance_fraicheur": fresh,
            },
            "individual_training_plan": (
                "Décharge et protocole encadré."
                if st in ("blesse", "incertain") or wl >= 85.0
                else "Entretien charge et coordination tactique."
            ),
        }
    )

    end_d = today + timedelta(days=int(months_rem * 30.4))
    contract_profiles.append(
        {
            "profile_id": pid,
            "profile_kind": "roster_player",
            "full_name": full_name,
            "position": pos,
            "contract_type": "contrat_club",
            "contract_end_iso": end_d.isoformat(),
            "months_remaining": months_rem,
            "expiring_within_6m": bool(months_rem <= 6),
            "transfer_status": "negociation_ouverte" if months_rem <= 6 else "sous_contrat",
        }
    )

    max_wl = 45.0 if st == "blesse" else (72.0 if st == "incertain" else 85.0)
    op_statuses.append(
        {
            "player_id": pid,
            "full_name": full_name,
            "position": pos,
            "operational_status": st,
            "current_workload_index": wl,
            "recommended_max_workload": max_wl,
            "exceeds_recommended_cap": bool(wl > max_wl),
            "operational_guidance": (
                "Arrêt collectif et reprise encadrée."
                if st == "blesse"
                else ("Volume adapté et contrôle quotidien." if st == "incertain" else "Charge normale sous seuil 85.")
            ),
        }
    )

  d1 = today - timedelta(days=6)
  d2 = today - timedelta(days=3)
  d3 = today + timedelta(days=3)
  matches = [
      {
          "order": 1,
          "match_id": f"{cid}_m1",
          "date_iso": d1.isoformat(),
          "competition": competition,
          "opponent": "Adversaire J-6",
          "rest_days_since_previous": None,
          "tight_turnaround_alert": False,
      },
      {
          "order": 2,
          "match_id": f"{cid}_m2",
          "date_iso": d2.isoformat(),
          "competition": competition,
          "opponent": "Adversaire J-3",
          "rest_days_since_previous": (d2 - d1).days,
          "tight_turnaround_alert": bool((d2 - d1).days < 4),
      },
      {
          "order": 3,
          "match_id": f"{cid}_m3",
          "date_iso": d3.isoformat(),
          "competition": competition,
          "opponent": "Prochain Match J+3",
          "rest_days_since_previous": (d3 - d2).days,
          "tight_turnaround_alert": bool((d3 - d2).days < 4),
      },
  ]

  events = [
      {
          "club_id": cid,
          "event_id": f"{cid}_ev1",
          "session_id": f"{cid}_s1",
          "match_minute": 34,
          "category": "transition_offensive",
          "zone_tag": "couloir_gauche",
          "confidence_weight": 0.85,
      },
      {
          "club_id": cid,
          "event_id": f"{cid}_ev2",
          "session_id": f"{cid}_s1",
          "match_minute": 74,
          "category": "perte_balle_haute",
          "zone_tag": "axe_central",
          "confidence_weight": 0.88,
      },
  ]

  clips = [
      {
          "clip_id": "clip_001",
          "event_id": f"{cid}_ev1",
          "session_id": f"{cid}_s1",
          "match_minute": 34,
          "anchor_sec": 34 * 60,
          "start_sec": max(0, 34 * 60 - 10),
          "end_sec": 34 * 60 + 15,
          "duration_sec": 25,
          "category": "transition_offensive",
          "zone_tag": "couloir_gauche",
          "confidence_weight": 0.85,
      },
      {
          "clip_id": "clip_002",
          "event_id": f"{cid}_ev2",
          "session_id": f"{cid}_s1",
          "match_minute": 74,
          "anchor_sec": 74 * 60,
          "start_sec": max(0, 74 * 60 - 10),
          "end_sec": 74 * 60 + 15,
          "duration_sec": 25,
          "category": "perte_balle_haute",
          "zone_tag": "axe_central",
          "confidence_weight": 0.88,
      },
  ]

  main_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "source_mode": "case_study_poc",
      "active_cases": [
          {
              "case_id": f"case_{cid}",
              "region": "Étude POC",
              "club_id": cid,
              "club_name": f"{label} ({competition})",
              "focus": "Audit d'initiative propre : charge 14j, calendrier serré, contrats et séquences vidéo",
              "source_mode": "case_study_poc",
          }
      ],
      "players": players,
      "sessions": [
          {
              "club_id": cid,
              "session_id": f"{cid}_s1",
              "session_type": "match",
              "date_iso": d2.isoformat(),
              "opponent_or_focus": f"Match d'audit — {label}",
              "has_video": True,
              "source_type": "case_study_poc",
              "confidence_weight": 0.86,
          }
      ],
      "events": events,
      "gaps": [
          {
              "club_id": cid,
              "gap_id": f"{cid}_g1",
              "domain": "fraicheur_et_rotation",
              "severity": "critique",
              "title": "Enchaînement rapproché et fraîcheur sur l'axe / couloirs",
              "evidence_count": 3,
              "confidence_score": 0.86,
              "target_position": "MDC",
              "training_action": "Gestion des rotations et séances courtes à haute intensité ciblée.",
              "recruitment_needed": True,
          }
      ],
      "candidates": [
          {
              "candidate_id": f"{cid}_cand1",
              "full_name": f"Profil Ciblé MDC ({competition})",
              "position": "MDC",
              "current_club_or_level": competition,
              "fit_score": 87.5,
              "status": "a_evaluer",
          }
      ],
  }

  schedule_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "tight_turnaround_threshold_days": 4,
      "matches_count": len(matches),
      "tight_turnaround_alerts_count": sum(1 for m in matches if m["tight_turnaround_alert"]),
      "matches": matches,
  }

  contracts_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "short_window_months": 6,
      "profiles_count": len(contract_profiles),
      "expiring_within_6m_count": sum(1 for c in contract_profiles if c["expiring_within_6m"]),
      "profiles": contract_profiles,
  }

  op_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "allowed_statuses": ["disponible", "incertain", "blesse"],
      "players_count": len(op_statuses),
      "injured_count": sum(1 for o in op_statuses if o["operational_status"] == "blesse"),
      "uncertain_count": sum(1 for o in op_statuses if o["operational_status"] == "incertain"),
      "exceeds_cap_count": sum(1 for o in op_statuses if o["exceeds_recommended_cap"]),
      "statuses": op_statuses,
  }

  clips_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": cid,
      "pre_seconds": 10,
      "post_seconds": 15,
      "clips_count": len(clips),
      "cameras_count": 1,
      "camera_offsets": [
          {
              "camera_id": "cam_principale",
              "session_id": f"{cid}_s1",
              "sync_offset_sec": 0.0,
              "has_video": True,
          }
      ],
      "clips": clips,
  }

  return {
      "delegal_sport_latest.json": main_payload,
      "schedule_window_latest.json": schedule_payload,
      "contracts_transfer_latest.json": contracts_payload,
      "operational_status_latest.json": op_payload,
      "video_clips_sync_latest.json": clips_payload,
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  club_label = sys.argv[2] if len(sys.argv) > 2 else "Atlético Nacional S.A."
  competition = sys.argv[3] if len(sys.argv) > 3 else "Primera A / Audit POC"

  bundle = build_case_study_bundle(club_label, competition=competition)
  data_dir = repo_arg / "web_delegal" / "public" / "data"
  for fname, content in bundle.items():
    write_json_atomic(data_dir / fname, content)

  print(f"OK: base étude de cas générée pour '{club_label}' ({len(bundle)} fichiers JSON mis à jour)")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
