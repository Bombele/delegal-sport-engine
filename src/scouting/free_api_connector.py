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


def _http_get_json(url: str, headers: dict[str, str] | None = None) -> dict[str, Any] | None:
  req_headers = {"Accept": "application/json", "User-Agent": "DeLegalSportConnector/1.0"}
  if headers:
    req_headers.update(headers)
  req = urllib.request.Request(url, headers=req_headers)
  try:
    with urllib.request.urlopen(req, timeout=REQUEST_TIMEOUT_SEC) as resp:
      raw = resp.read().decode("utf-8", errors="replace")
      parsed = json.loads(raw)
      return parsed if isinstance(parsed, dict) else None
  except (urllib.error.URLError, TimeoutError, ValueError, Exception):
    return None


def fetch_apifootball_team_summary(team_id: str, season: str, api_key: str) -> dict[str, Any] | None:
  if not api_key.strip():
    return None
  qs = urllib.parse.urlencode({"id": team_id, "season": season})
  url = f"https://v3.football.api-sports.io/teams?{qs}"
  return _http_get_json(url, headers={"x-apisports-key": api_key.strip()})


def fetch_thesportsdb_team_search(club_query: str) -> dict[str, Any] | None:
  clean_q = str(club_query or "Atletico Nacional").strip()
  if not clean_q:
    return None
  qs = urllib.parse.urlencode({"t": clean_q})
  url = f"https://www.thesportsdb.com/api/v1/json/3/searchteams.php?{qs}"
  return _http_get_json(url)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  team_id = sys.argv[2] if len(sys.argv) > 2 else "1138"
  season = sys.argv[3] if len(sys.argv) > 3 else "2026"
  club_query = sys.argv[4] if len(sys.argv) > 4 else "Atletico Nacional"

  api_key = os.environ.get("API_FOOTBALL_KEY", "").strip()
  data_dir = repo_arg / "web_delegal" / "public" / "data"
  cache_path = data_dir / "free_api_cache_latest.json"

  requests_used = 0
  api_response: dict[str, Any] | None = None
  sportsdb_response: dict[str, Any] | None = None

  if api_key and requests_used < MAX_REQUESTS:
    requests_used += 1
    api_response = fetch_apifootball_team_summary(team_id, season, api_key)

  if requests_used < MAX_REQUESTS:
    requests_used += 1
    sportsdb_response = fetch_thesportsdb_team_search(club_query)

  if api_response is not None:
    status = "live_apifootball_free"
  elif sportsdb_response is not None:
    status = "live_thesportsdb_free"
  else:
    status = "local_fallback_offline_or_no_key"

  cache_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "providers": {
          "apifootball": {
              "plan": "free_tier_100_req_per_day",
              "used": 1 if api_response is not None else 0,
              "response": api_response or {},
          },
          "thesportsdb": {
              "plan": "public_free_v1_json",
              "used": 1 if sportsdb_response is not None else 0,
              "response": sportsdb_response or {},
          },
      },
      "requests_used_this_run": min(requests_used, MAX_REQUESTS),
      "max_requests_cap": MAX_REQUESTS,
      "team_id": team_id,
      "season": season,
      "club_query": club_query,
      "status": status,
  }
  write_json_atomic(cache_path, cache_payload)
  print(
      f"OK: connecteur sources gratuites -> mode={status}, "
      f"req={cache_payload['requests_used_this_run']}/{MAX_REQUESTS} (cache={cache_path.name})"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
