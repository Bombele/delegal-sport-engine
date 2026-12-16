from __future__ import annotations

import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_text_atomic(target_path: Path, content: str) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(content, encoding="utf-8")
  tmp_path.replace(target_path)


def _normalize_preset_key(raw_key: str) -> str:
  k = str(raw_key or "").strip().lower().replace(" ", "_")
  aliases = {
      "nal": "atletico_nacional",
      "nacional": "atletico_nacional",
      "millonarios_fc": "millonarios",
      "bogota": "millonarios",
      "america": "america_de_cali",
      "cali": "america_de_cali",
      "america_cali": "america_de_cali",
      "anderlecht": "rsc_anderlecht",
      "rsca": "rsc_anderlecht",
      "tempo_overijse": "overijse",
      "andre": "overijse",
  }
  return aliases.get(k, k)


def _load_scenarios(repo_dir: Path) -> dict[str, dict[str, Any]]:
  if str(repo_dir) not in sys.path:
    sys.path.insert(0, str(repo_dir))
  try:
    from src.scouting.generate_fm_test_cases import COUNTRY_SCENARIOS  # type: ignore
    if isinstance(COUNTRY_SCENARIOS, dict):
      return COUNTRY_SCENARIOS
  except Exception:
    pass
  return {}


def _summarize_scenario(key: str, sc: dict[str, Any]) -> dict[str, Any]:
  club_name = str(sc.get("club_name") or key)
  region = str(sc.get("region") or "N/A")
  players = sc.get("players") if isinstance(sc.get("players"), list) else []
  workloads = [
      float(p.get("workload_index") or 0.0)
      for p in players
      if isinstance(p, dict)
  ]
  avg_load = round(sum(workloads) / len(workloads), 1) if workloads else 0.0

  gap = sc.get("gap") if isinstance(sc.get("gap"), dict) else {}
  gap_sev = str(gap.get("severity") or "n/a")
  rec_needed = "Oui" if gap.get("recruitment_needed") else "Non"

  cand = sc.get("candidate") if isinstance(sc.get("candidate"), dict) else {}
  cand_name = str(cand.get("full_name") or "N/A")
  cand_fit = cand.get("fit_score") if cand.get("fit_score") is not None else "N/A"

  return {
      "preset": key,
      "club_name": club_name,
      "region": region,
      "players_count": len(players),
      "avg_load": avg_load,
      "gap_sev": gap_sev,
      "rec_needed": rec_needed,
      "cand_summary": f"{cand_name} ({cand_fit}/100)",
  }


def build_comparison_markdown(key_a: str, sc_a: dict[str, Any], key_b: str, sc_b: dict[str, Any]) -> str:
  sa = _summarize_scenario(key_a, sc_a)
  sb = _summarize_scenario(key_b, sc_b)

  lines = [
      f"# Comparaison Clubs — {sa['club_name']} vs {sb['club_name']}",
      f"- Généré (UTC) : {utc_now_iso()}",
      "",
      "| Critère | " + f"{sa['preset']} ({sa['region']}) | {sb['preset']} ({sb['region']}) |",
      "| :--- | :--- | :--- |",
      f"| Club | {sa['club_name']} | {sb['club_name']} |",
      f"| Joueurs suivis | {sa['players_count']} | {sb['players_count']} |",
      f"| Charge moyenne | {sa['avg_load']}/100 | {sb['avg_load']}/100 |",
      f"| Gravité lacune principale | {sa['gap_sev']} | {sb['gap_sev']} |",
      f"| Recrutement requis | {sa['rec_needed']} | {sb['rec_needed']} |",
      f"| Candidat principal | {sa['cand_summary']} | {sb['cand_summary']} |",
      "",
  ]
  return "\n".join(lines)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  raw_a = sys.argv[2] if len(sys.argv) > 2 else "atletico_nacional"
  raw_b = sys.argv[3] if len(sys.argv) > 3 else "millonarios"

  scenarios = _load_scenarios(repo_arg)
  if not scenarios:
    print("ERR: aucun scénario disponible dans COUNTRY_SCENARIOS")
    return 1

  key_a = _normalize_preset_key(raw_a)
  key_b = _normalize_preset_key(raw_b)

  if key_a not in scenarios:
    print(f"ERR: preset inconnu '{raw_a}' (normalisé: '{key_a}')")
    return 1
  if key_b not in scenarios:
    print(f"ERR: preset inconnu '{raw_b}' (normalisé: '{key_b}')")
    return 1

  md = build_comparison_markdown(key_a, scenarios[key_a], key_b, scenarios[key_b])
  out_path = repo_arg / "web_delegal" / "public" / "data" / "club_comparison_latest.md"
  write_text_atomic(out_path, md)
  print(f"OK: comparaison générée ({key_a} vs {key_b}) -> {out_path}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
