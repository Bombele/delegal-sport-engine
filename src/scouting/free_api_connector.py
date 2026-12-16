from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_REQUESTS = 10
REQUEST_TIMEOUT_SEC = 10


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def fetch_apifootball_team_summary(team_id: str, season: str, api_key: str) -> dict[str, Any] | None:
  if not api_key.strip():
    return None
  qs = urllib.parse.urlencode({"id": team_id, "season": season})
  url = f"https://v3.football.api-sports.io/teams?{qs}"
  req = urllib.request.Request(
      url,
      headers={
          "x-apisports-key": api_key.strip(),
          "Accept": "application/json",
      },
  )
  try:
    with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_SEC) as resp:
      raw = resp.read().decode("utf-8", errors="replace")
      parsed = json.loads(raw)
      return parsed if isinstance(parsed, dict) else None
  except (urllib.error.URLError, TimeoutError, ValueError, Exception):
    return None


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  team_id = sys.argv[2] if len(sys.argv) > 2 else "1138"
  season = sys.argv[3] if len(sys.argv) > 3 else "2026"

  api_key = os.environ.get("API_FOOTBALL_KEY", "").strip()
  data_dir = repo_arg / "web_delegal" / "public" / "data"
  cache_path = data_dir / "free_api_cache_latest.json"

  api_response = fetch_apifootball_team_summary(team_id, season, api_key) if api_key else None
  status = "live_apifootball_free" if api_response is not None else "local_fallback_no_key_or_offline"

  cache_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "provider": "api-football-free-tier",
      "daily_free_quota_note": "Plan gratuit API-Football : 100 requêtes/jour (cache local activé)",
      "requests_used_this_run": 1 if api_key else 0,
      "max_requests_cap": MAX_REQUESTS,
      "team_id": team_id,
      "season": season,
      "status": status,
      "response": api_response or {},
  }
  write_json_atomic(cache_path, cache_payload)
  print(f"OK: connecteur source gratuite -> mode={status} (cache={cache_path.name})")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
