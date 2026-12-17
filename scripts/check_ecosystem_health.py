from __future__ import annotations

import json
from pathlib import Path
import sys

MAX_FILES = 50


def _check_json_file(path: Path) -> tuple[bool, str]:
  if not path.exists() or not path.is_file():
    return False, f"MANQUANT: {path.name}"
  try:
    raw = path.read_text(encoding="utf-8")
    data = json.loads(raw)
    if not isinstance(data, dict):
      return False, f"INVALIDE (non-dict): {path.name}"
    return True, f"OK: {path.name} ({len(raw)} octets)"
  except Exception as exc:
    return False, f"ERREUR JSON ({path.name}): {exc}"


def _check_md_file(path: Path) -> tuple[bool, str]:
  if not path.exists() or not path.is_file():
    return False, f"MANQUANT: {path.name}"
  try:
    txt = path.read_text(encoding="utf-8").strip()
    if len(txt) < 20:
      return False, f"TROP COURT: {path.name}"
    return True, f"OK: {path.name} ({len(txt)} car.)"
  except Exception as exc:
    return False, f"ERREUR MD ({path.name}): {exc}"


def _check_dir(path: Path, rel_label: str) -> tuple[bool, str]:
  if path.exists() and path.is_dir():
    return True, f"OK_DIR: {rel_label}"
  return False, f"MANQUANT_DIR: {rel_label}"


def _check_any_file(path: Path, rel_label: str) -> tuple[bool, str]:
  if path.exists() and path.is_file():
    return True, f"OK_FILE: {rel_label} ({path.stat().st_size} octets)"
  return False, f"MANQUANT_FILE: {rel_label}"


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  data_dir = repo_arg / "web_delegal" / "public" / "data"
  data_dir.mkdir(parents=True, exist_ok=True)

  required_json = [
      "delegal_sport_latest.json",
      "schedule_window_latest.json",
      "contracts_transfer_latest.json",
      "operational_status_latest.json",
      "video_clips_sync_latest.json",
      "auto_detections_latest.json",
  ]

  ok_count = 0
  warn_count = 0
  checked = 0

  for fname in required_json[:MAX_FILES]:
    checked += 1
    valid, msg = _check_json_file(data_dir / fname)
    print(msg)
    if valid:
      ok_count += 1
    else:
      warn_count += 1

  bench_files = sorted(data_dir.glob("benchmark_*_latest.md"))[:MAX_FILES]
  if not bench_files:
    warn_count += 1
    print("MANQUANT: benchmark_*_latest.md")
  else:
    for bpath in bench_files:
      checked += 1
      valid, msg = _check_md_file(bpath)
      print(msg)
      if valid:
        ok_count += 1
      else:
        warn_count += 1

  extra_dirs = [
      "data/outputs/audit",
      "data/outputs/delegal_payloads",
      "data/outputs/diagnostics",
      "data/staging/clips",
      "data/staging/keyframes",
      "data/staging/normalized",
  ]
  for drel in extra_dirs[:MAX_FILES]:
    checked += 1
    valid, msg = _check_dir(repo_arg / drel, drel)
    print(msg)
    if valid:
      ok_count += 1
    else:
      warn_count += 1

  extra_files = [
      "data/case_studies/cases_billing_sim.json",
      "data/catalog/clubs.csv",
      "data/catalog/players_catalog.csv",
      "data/incoming/scouting_candidates.csv",
      "data/incoming/scouting_candidates.json",
      "data/reports/club_brief_latest.json",
      "data/reports/club_brief_latest.md",
  ]
  for frel in extra_files[:MAX_FILES]:
    checked += 1
    valid, msg = _check_any_file(repo_arg / frel, frel)
    print(msg)
    if valid:
      ok_count += 1
    else:
      warn_count += 1

  main_payload_valid, _ = _check_json_file(data_dir / "delegal_sport_latest.json")
  print(f"HEALTH_SUMMARY: checked={checked} ok={ok_count} warnings={warn_count}")
  return 0 if main_payload_valid else 1


if __name__ == "__main__":
  raise SystemExit(main())
