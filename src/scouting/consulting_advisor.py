from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ITEMS = 100
WORKLOAD_THRESHOLD = 85.0
MINUTES_14D_THRESHOLD = 240.0


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, data: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _is_player_alert(player: dict[str, Any]) -> bool:
  wl = float(player.get("workload_index") or 0.0)
  m14 = float(player.get("minutes_14d") or 0.0)
  return wl >= WORKLOAD_THRESHOLD or m14 >= MINUTES_14D_THRESHOLD


def build_consulting_section(payload: dict[str, Any]) -> dict[str, Any]:
  club_id = str(payload.get("club_id") or "default_club")
  players = payload.get("players") if isinstance(payload.get("players"), list) else []
  gaps = payload.get("gaps") if isinstance(payload.get("gaps"), list) else []
  candidates = payload.get("candidates") if isinstance(payload.get("candidates"), list) else []

  alert_players = [
      str(p.get("full_name") or p.get("player_id") or "Joueur")
      for p in players[:MAX_ITEMS]
      if isinstance(p, dict) and _is_player_alert(p)
  ]

  consulting_notes: list[dict[str, Any]] = []
  mission_estimates: list[dict[str, Any]] = []

  for idx, g in enumerate(gaps[:MAX_ITEMS], start=1):
    if not isinstance(g, dict):
      continue
    gap_id = str(g.get("gap_id") or f"gap_{idx}")
    title = str(g.get("title") or gap_id)
    severity = str(g.get("severity") or "modere").lower()
    target_pos = str(g.get("target_position") or "GEN").upper()
    rec_needed = bool(g.get("recruitment_needed"))

    matching_cands = [
        c for c in candidates[:MAX_ITEMS]
        if isinstance(c, dict) and str(c.get("position") or "").upper() == target_pos
    ]
    top_cand = matching_cands[0] if matching_cands else (candidates[0] if candidates and isinstance(candidates[0], dict) else {})
    top_cand_name = str(top_cand.get("full_name") or "Aucun profil ciblé") if top_cand else "Aucun profil ciblé"
    top_fit = float(top_cand.get("fit_score") or 75.0) if top_cand else 75.0

    is_critical = severity == "critique" or len(alert_players) > 0
    estimated_days = 3 if is_critical else 2
    estimated_fee_usd = 1200 if is_critical else 750

    note = {
        "note_id": f"cn_{idx}_{gap_id}",
        "club_id": club_id,
        "gap_id": gap_id,
        "priority": "haute" if is_critical else "normale",
        "recommendation": (
            f"Stabiliser la charge ({', '.join(alert_players) if alert_players else 'effectif cible'}), "
            f"appliquer le plan '{g.get('training_action') or 'séance ciblée'}' "
            f"et évaluer '{top_cand_name}' (fit {top_fit}/100, recrutement={'oui' if rec_needed else 'non'})."
        ),
    }
    consulting_notes.append(note)

    mission_estimates.append(
        {
            "mission_id": f"ms_{idx}_{gap_id}",
            "club_id": club_id,
            "scope": f"Audit charge + lacune {target_pos} + shortlist scouting",
            "estimated_days": estimated_days,
            "estimated_amount_usd": estimated_fee_usd,
            "deliverables": [
                "Diagnostic charge 14j & alertes",
                "Plan d'entraînement & dosage",
                "Shortlist scouting & rapport club",
            ],
        }
    )

  return {
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "alert_players": alert_players,
      "consulting_notes": consulting_notes,
      "mission_estimates": mission_estimates,
  }


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not payload_path.exists():
    print(f"WARN: payload absent ({payload_path})")
    return 0

  payload = json.loads(payload_path.read_text(encoding="utf-8"))
  if not isinstance(payload, dict):
    print("ERR: payload JSON invalide")
    return 1

  consulting_block = build_consulting_section(payload)
  payload["consulting_advisor"] = consulting_block
  write_json_atomic(payload_path, payload)
  print(
      f"OK: consulting_advisor -> {len(consulting_block['consulting_notes'])} note(s), {len(consulting_block['mission_estimates'])} estimation(s)"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
