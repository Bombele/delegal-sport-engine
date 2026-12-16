from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Any

REQUIRED_KEYS = ("schema_version", "club_id", "players", "sessions", "events", "gaps", "candidates")


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  payload_path = repo_arg / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
  ui_js = repo_arg / "web_delegal" / "src" / "sport_ui.js"
  ui_html = repo_arg / "web_delegal" / "pages" / "sport" / "index.html"

  if not payload_path.exists():
    print(f"ERR: manquant {payload_path}")
    return 1
  if not ui_js.exists() or not ui_html.exists():
    print("ERR: fichiers UI manquants")
    return 1

  data: Any = json.loads(payload_path.read_text(encoding="utf-8"))
  if not isinstance(data, dict):
    print("ERR: racine payload invalide")
    return 1

  missing = [k for k in REQUIRED_KEYS if k not in data]
  if missing:
    print(f"ERR: clés manquantes dans payload : {','.join(missing)}")
    return 1

  print(
      f"HEALTH_OK: club_id={data.get('club_id')} players={len(data.get('players', []))} gaps={len(data.get('gaps', []))} candidates={len(data.get('candidates', []))}"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
