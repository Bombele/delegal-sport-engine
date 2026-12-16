from __future__ import annotations

import json
import re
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


def _slug_club(raw_club: str) -> str:
  s = re.sub(r"[^a-zA-Z0-9_-]+", "_", str(raw_club or "club").strip().lower()).strip("_")
  return s or "club"


def _read_json_dict(path: Path) -> dict[str, Any]:
  if not path.exists() or not path.is_file():
    return {}
  try:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data if isinstance(data, dict) else {}
  except Exception:
    return {}


def build_audit_dossier_markdown(
    club_label: str,
    payload: dict[str, Any],
    sched: dict[str, Any],
    contracts: dict[str, Any],
    op_status: dict[str, Any],
    clips: dict[str, Any],
) -> str:
  players = [p for p in (payload.get("players") if isinstance(payload.get("players"), list) else [])[:MAX_ITEMS] if isinstance(p, dict)]
  gaps = [g for g in (payload.get("gaps") if isinstance(payload.get("gaps"), list) else [])[:MAX_ITEMS] if isinstance(g, dict)]
  candidates = [c for c in (payload.get("candidates") if isinstance(payload.get("candidates"), list) else [])[:MAX_ITEMS] if isinstance(c, dict)]

  workloads = [float(p.get("workload_index") or 0.0) for p in players]
  avg_load = round(sum(workloads) / len(workloads), 1) if workloads else 0.0
  rec_count = sum(1 for g in gaps if bool(g.get("recruitment_needed")))

  tight_alerts = int(sched.get("tight_turnaround_alerts_count") or 0)
  matches_count = int(sched.get("matches_count") or 0)
  expiring_6m = int(contracts.get("expiring_within_6m_count") or 0)
  over_cap = int(op_status.get("exceeds_cap_count") or 0)
  injured_cnt = int(op_status.get("injured_count") or 0)
  clips_cnt = int(clips.get("clips_count") or 0)

  est_days = max(1, min(14, 2 + len(gaps) + (1 if tight_alerts > 0 else 0)))

  lines = [
      f"# Dossier d'Audit & Benchmark — {club_label}",
      f"- Généré (UTC) : {utc_now_iso()}",
      f"- Effectif analysé : {len(players)} | Charge moyenne 14j : {avg_load}/100",
      f"- Lacunes : {len(gaps)} (Recrutement ciblé : {rec_count}) | Candidats : {len(candidates)}",
      f"- Calendrier : {matches_count} match(s) ({tight_alerts} alerte(s) enchaînement < 4j)",
      f"- Disponibilité / Contrats : {injured_cnt} blessé(s), {over_cap} dépassement(s) plafond, {expiring_6m} échéance(s) <= 6m",
      f"- Vidéo & Séquences : {clips_cnt} clip(s) synchronisé(s)",
      f"- Estimation d'intervention conseil suggérée : {est_days} jour(s) opérationnel(s)",
      "",
      "## 1. Alertes Effectif & Charge",
  ]
  for p in players[:20]:
    lines.append(
        f"- **{p.get('full_name') or p.get('player_id') or 'Joueur'}** ({p.get('primary_position') or 'GEN'}) — "
        f"Statut: {p.get('status') or 'disponible'} | Charge: {p.get('workload_index') if p.get('workload_index') is not None else 0}/100 | "
        f"14j: {p.get('minutes_14d') if p.get('minutes_14d') is not None else 0} min"
    )

  lines.extend(["", "## 2. Lacunes & Recrutement"])
  if gaps:
    for g in gaps[:15]:
      lines.append(
          f"- **[{str(g.get('severity') or 'modere').upper()}] {g.get('title') or g.get('gap_id') or 'Lacune'}** — "
          f"Poste: {g.get('target_position') or 'GEN'} | Recrutement: {'Oui' if g.get('recruitment_needed') else 'Non'}"
      )
  else:
    lines.append("- Aucune lacune enregistrée.")

  lines.extend(["", "## 3. Candidats Scouting"])
  if candidates:
    for c in candidates[:15]:
      lines.append(
          f"- **{c.get('full_name') or c.get('candidate_id') or 'Candidat'}** ({c.get('position') or 'GEN'}) — "
          f"Fit: {c.get('fit_score') if c.get('fit_score') is not None else 0}/100 ({c.get('current_club_or_level') or 'N/A'})"
      )
  else:
    lines.append("- Aucun candidat enregistré.")

  lines.append("")
  return "\n".join(lines)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  club_arg = sys.argv[2] if len(sys.argv) > 2 else ""

  data_dir = repo_arg / "web_delegal" / "public" / "data"
  payload = _read_json_dict(data_dir / "delegal_sport_latest.json")
  sched = _read_json_dict(data_dir / "schedule_window_latest.json")
  contracts = _read_json_dict(data_dir / "contracts_transfer_latest.json")
  op_status = _read_json_dict(data_dir / "operational_status_latest.json")
  clips = _read_json_dict(data_dir / "video_clips_sync_latest.json")

  club_label = club_arg.strip() or str(payload.get("club_id") or "club")
  slug = _slug_club(club_label)
  md = build_audit_dossier_markdown(club_label, payload, sched, contracts, op_status, clips)
  out_path = data_dir / f"audit_dossier_{slug}_latest.md"
  write_text_atomic(out_path, md)
  print(f"OK: dossier d'audit consolidé -> {out_path}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
