from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ITEMS = 100


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_text_atomic(target_path: Path, content: str) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(content, encoding="utf-8")
  tmp_path.replace(target_path)


def build_report_markdown(payload: dict[str, Any]) -> str:
  club_id = str(payload.get("club_id") or "default_club")
  players = payload.get("players") if isinstance(payload.get("players"), list) else []
  gaps = payload.get("gaps") if isinstance(payload.get("gaps"), list) else []
  candidates = payload.get("candidates") if isinstance(payload.get("candidates"), list) else []
  sessions = payload.get("sessions") if isinstance(payload.get("sessions"), list) else []

  lines: list[str] = [
      f"# Rapport Club — {club_id}",
      f"- Généré (UTC) : {utc_now_iso()}",
      f"- Effectif analysé : {min(len(players), MAX_ITEMS)}",
      f"- Séances / Matchs : {min(len(sessions), MAX_ITEMS)}",
      f"- Lacunes identifiées : {min(len(gaps), MAX_ITEMS)}",
      f"- Candidats scouting : {min(len(candidates), MAX_ITEMS)}",
      "",
      "## Effectif & Charge (14j)",
  ]

  for p in players[:MAX_ITEMS]:
    if not isinstance(p, dict):
      continue
    name = p.get("full_name") or p.get("player_id") or "Joueur"
    pos = p.get("primary_position") or "GEN"
    mins = p.get("minutes_14d", 0)
    load = p.get("workload_index", 0)
    plan = p.get("individual_training_plan") or "Plan individuel à calibrer."
    lines.append(f"- **{name}** ({pos}) — 14j: {mins} min | Charge: {load}/100 | Plan: {plan}")

  lines.append("")
  lines.append("## Lacunes & Recrutement")
  for g in gaps[:MAX_ITEMS]:
    if not isinstance(g, dict):
      continue
    title = g.get("title") or g.get("gap_id") or "Lacune"
    sev = str(g.get("severity") or "modere").upper()
    pos = g.get("target_position") or "GEN"
    rec = "Oui" if g.get("recruitment_needed") else "Non"
    lines.append(f"- **[{sev}] {title}** — Poste: {pos} | Recrutement requis: {rec}")

  lines.append("")
  lines.append("## Candidats Scouting")
  for c in candidates[:MAX_ITEMS]:
    if not isinstance(c, dict):
      continue
    cname = c.get("full_name") or c.get("candidate_id") or "Candidat"
    cpos = c.get("position") or "GEN"
    fit = c.get("fit_score", 0)
    lines.append(f"- **{cname}** ({cpos}) — Fit score: {fit}/100")

  return "\n".join(lines) + "\n"


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  json_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not json_path.exists():
    print(f"WARN: payload absent ({json_path})")
    return 0

  payload = json.loads(json_path.read_text(encoding="utf-8"))
  if not isinstance(payload, dict):
    print("ERR: payload JSON non objet")
    return 1

  md = build_report_markdown(payload)
  out_md = repo_arg / "web_delegal" / "public" / "data" / "club_report_latest.md"
  write_text_atomic(out_md, md)
  print(f"OK: rapport club généré -> {out_md}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
