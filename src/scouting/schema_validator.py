from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_ISSUES = 100
REQUIRED_LIST_KEYS = ("players", "sessions", "events", "gaps", "candidates")


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def validate_payload_schema(payload: Any) -> tuple[bool, list[str], dict[str, int]]:
  issues: list[str] = []
  counts: dict[str, int] = {k: 0 for k in REQUIRED_LIST_KEYS}

  if not isinstance(payload, dict):
    issues.append("Le payload racine doit être un objet JSON (dict).")
    return False, issues[:MAX_ISSUES], counts

  schema_ver = str(payload.get("schema_version") or "").strip()
  if not schema_ver:
    issues.append("Clé manquante ou vide : schema_version.")

  club_id = str(payload.get("club_id") or "").strip()
  if not club_id:
    issues.append("Clé manquante ou vide : club_id.")

  for key in REQUIRED_LIST_KEYS:
    val = payload.get(key)
    if not isinstance(val, list):
      issues.append(f"Clé '{key}' absente ou non-liste.")
      continue
    counts[key] = len(val)
    non_dicts = sum(1 for item in val[:200] if not isinstance(item, dict))
    if non_dicts > 0:
      issues.append(f"Clé '{key}' contient {non_dicts} élément(s) non-objet.")

  is_valid = len(issues) == 0
  return is_valid, issues[:MAX_ISSUES], counts


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  strict_mode = any(arg == "--strict" for arg in sys.argv[2:])

  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  if not payload_path.exists() or not payload_path.is_file():
    print(f"ERR: payload introuvable -> {payload_path}")
    return 1

  try:
    payload = json.loads(payload_path.read_text(encoding="utf-8"))
  except Exception as exc:
    print(f"ERR: JSON invalide -> {exc}")
    return 1

  is_valid, issues, counts = validate_payload_schema(payload)
  report = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "target_file": "delegal_sport_latest.json",
      "club_id": str(payload.get("club_id") or "") if isinstance(payload, dict) else "",
      "valid": is_valid,
      "issues_count": len(issues),
      "issues": issues,
      "collection_counts": counts,
  }

  out_path = repo_arg / "web_delegal" / "public" / "data" / "schema_validation_latest.json"
  write_json_atomic(out_path, report)
  print(
      f"OK: validation schéma -> valid={is_valid}, issues={len(issues)}, "
      f"players={counts['players']}, events={counts['events']}, gaps={counts['gaps']}, candidates={counts['candidates']}"
  )
  if strict_mode and not is_valid:
    return 1
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
