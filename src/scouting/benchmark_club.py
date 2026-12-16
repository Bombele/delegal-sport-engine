from __future__ import annotations

import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ROWS = 200


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_text_atomic(target_path: Path, content: str) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(content, encoding="utf-8")
  tmp_path.replace(target_path)


def _slug_club(raw_club: str) -> str:
  s = re.sub(r"[^a-zA-Z0-9_-]+", "_", str(raw_club or "club").strip().lower()).strip("_")
  return s or "club"


def _val_or_zero(mapping: dict[str, Any], key: str) -> Any:
  val = mapping.get(key)
  return 0 if val is None else val


def build_benchmark_markdown(payload: dict[str, Any], club_label: str) -> str:
  players = payload.get("players") if isinstance(payload.get("players"), list) else []
  gaps = payload.get("gaps") if isinstance(payload.get("gaps"), list) else []
  candidates = payload.get("candidates") if isinstance(payload.get("candidates"), list) else []
  sessions = payload.get("sessions") if isinstance(payload.get("sessions"), list) else []
  events = payload.get("events") if isinstance(payload.get("events"), list) else []

  p_slice = [p for p in players[:MAX_ROWS] if isinstance(p, dict)]
  g_slice = [g for g in gaps[:MAX_ROWS] if isinstance(g, dict)]
  c_slice = [c for c in candidates[:MAX_ROWS] if isinstance(c, dict)]

  workloads = [float(p.get("workload_index") or 0.0) for p in p_slice]
  avg_load = round(sum(workloads) / len(workloads), 1) if workloads else 0.0
  avail_count = sum(1 for p in p_slice if str(p.get("status") or "disponible").lower() == "disponible")
  alert_count = sum(
      1
      for p in p_slice
      if float(p.get("workload_index") or 0.0) >= 85.0
      or int(p.get("minutes_14d") or 0) >= 240
      or str(p.get("status") or "").lower() in ("blesse", "incertain")
  )

  lines = [
      f"# Benchmark Club — {club_label}",
      f"- Généré (UTC) : {utc_now_iso()}",
      f"- Effectif suivi : {len(p_slice)} (Disponibles : {avail_count} | Alertes/Indispos : {alert_count})",
      f"- Charge moyenne 14j : {avg_load}/100",
      f"- Séances/Matchs : {len(sessions)} | Événements : {len(events)} | Lacunes : {len(g_slice)} | Candidats : {len(c_slice)}",
      "",
      "## 1. Synthèse Effectif & Charge",
  ]
  for p in p_slice[:25]:
    wl = _val_or_zero(p, "workload_index")
    mins = _val_or_zero(p, "minutes_14d")
    lines.append(
        f"- **{p.get('full_name') or p.get('player_id') or 'Joueur'}** ({p.get('primary_position') or 'GEN'}) — "
        f"Statut: {p.get('status') or 'disponible'} | Charge: {wl}/100 | 14j: {mins} min"
    )

  lines.extend(["", "## 2. Lacunes & Actions"])
  if g_slice:
    for g in g_slice[:20]:
      lines.append(
          f"- **[{str(g.get('severity') or 'modere').upper()}] {g.get('title') or g.get('gap_id') or 'Lacune'}** — "
          f"Poste: {g.get('target_position') or 'GEN'} | Recrutement: {'Oui' if g.get('recruitment_needed') else 'Non'}"
      )
  else:
    lines.append("- Aucune lacune critique enregistrée dans le jeu courant.")

  lines.extend(["", "## 3. Pistes Scouting"])
  if c_slice:
    for c in c_slice[:20]:
      fit = _val_or_zero(c, "fit_score")
      lines.append(
          f"- **{c.get('full_name') or c.get('candidate_id') or 'Candidat'}** ({c.get('position') or 'GEN'}) — "
          f"Fit: {fit}/100 ({c.get('current_club_or_level') or 'N/A'})"
      )
  else:
    lines.append("- Aucun candidat listé dans le jeu courant.")

  lines.append("")
  return "\n".join(lines)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  club_arg = sys.argv[2] if len(sys.argv) > 2 else ""

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not payload_path.exists():
    print(f"ERR: payload introuvable -> {payload_path}")
    return 1

  payload = json.loads(payload_path.read_text(encoding="utf-8"))
  if not isinstance(payload, dict):
    print("ERR: format payload invalide")
    return 1

  club_label = club_arg.strip() or str(payload.get("club_id") or "club")
  slug = _slug_club(club_label)
  md = build_benchmark_markdown(payload, club_label)
  out_path = repo_arg / "web_delegal" / "public" / "data" / f"benchmark_{slug}_latest.md"
  write_text_atomic(out_path, md)
  print(f"OK: benchmark généré -> {out_path}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
