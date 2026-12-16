from __future__ import annotations

import subprocess
import sys
from pathlib import Path

STEP_TIMEOUT_SECONDS = 25


def run_step(args: list[str], cwd: Path) -> int:
  proc = subprocess.run(args, cwd=str(cwd), timeout=STEP_TIMEOUT_SECONDS, check=False)
  return int(proc.returncode)



def _run_post_audit_hooks(repo_dir: Path) -> int:
  import os
  import subprocess
  import sys

  env = dict(os.environ)
  env["PYTHONPATH"] = str(repo_dir)
  rc = 0
  for rel in ("src/scouting/audit_index_builder.py", "scripts/check_ecosystem_health.py"):
    mod_path = repo_dir / rel
    if not mod_path.exists() or not mod_path.is_file():
      continue
    try:
      proc = subprocess.run([sys.executable, str(mod_path), str(repo_dir)], env=env, timeout=25, check=False)
      if proc.returncode != 0 and rel.endswith("check_ecosystem_health.py"):
        rc = int(proc.returncode)
    except subprocess.TimeoutExpired:
      print(f"WARN: timeout hook {mod_path.name}")
  return rc

def main() -> int:
  repo_dir = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  preset_arg = sys.argv[2] if len(sys.argv) > 2 else "atletico_nacional"
  compare_target = sys.argv[3] if len(sys.argv) > 3 else "millonarios"

  gen_script = repo_dir / "src" / "scouting" / "generate_fm_test_cases.py"
  rec_script = repo_dir / "src" / "scouting" / "training_recommendations.py"
  adv_script = repo_dir / "src" / "scouting" / "consulting_advisor.py"
  rep_script = repo_dir / "src" / "scouting" / "generate_club_report.py"
  cmp_script = repo_dir / "src" / "scouting" / "compare_clubs.py"
  exp_script = repo_dir / "src" / "delegal_bridge" / "exporter.py"
  chk_script = repo_dir / "scripts" / "check_ecosystem_health.py"

  if gen_script.exists():
    rc = run_step([sys.executable, str(gen_script), str(repo_dir), preset_arg], repo_dir)
    if rc != 0:
      return rc

  if rec_script.exists():
    rc = run_step([sys.executable, str(rec_script), str(repo_dir), "2.0"], repo_dir)
    if rc != 0:
      return rc

  if adv_script.exists():
    rc = run_step([sys.executable, str(adv_script), str(repo_dir)], repo_dir)
    if rc != 0:
      return rc

  if rep_script.exists():
    rc = run_step([sys.executable, str(rep_script), str(repo_dir)], repo_dir)
    if rc != 0:
      return rc

  if cmp_script.exists() and preset_arg != compare_target:
    rc = run_step([sys.executable, str(cmp_script), str(repo_dir), preset_arg, compare_target], repo_dir)
    if rc != 0:
      return rc

  if exp_script.exists():
    rc = run_step([sys.executable, str(exp_script), str(repo_dir)], repo_dir)
    if rc != 0:
      return rc

  if chk_script.exists():
    rc = run_step([sys.executable, str(chk_script), str(repo_dir)], repo_dir)
    if rc != 0:
      return rc

  print(f"PIPELINE_OK: preset={preset_arg} vs {compare_target}")
  return 0


if __name__ == "__main__":
  _main_rc = main()
  _hook_rc = _run_post_audit_hooks(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve())
  raise SystemExit(_main_rc or _hook_rc)
