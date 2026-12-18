from __future__ import annotations

import csv
import json
import os
import sqlite3
import sys
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

MAX_REQUESTS = 10
REQUEST_TIMEOUT_SEC = 10
MAX_ROWS = 500
DEFAULT_TTL_HOURS = 48


def utc_now() -> datetime:
  return datetime.now(timezone.utc)


def utc_now_iso() -> str:
  return utc_now().strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def _read_json_dict(path: Path) -> dict[str, Any]:
  if not path.exists() or not path.is_file():
    return {}
  try:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data if isinstance(data, dict) else {}
  except Exception:
    return {}


def _read_csv_rows(path: Path) -> list[dict[str, str]]:
  if not path.exists() or not path.is_file() or path.stat().st_size == 0:
    return []
  rows: list[dict[str, str]] = []
  with path.open("r", encoding="utf-8-sig", newline="") as fh:
    reader = csv.DictReader(fh)
    for row in reader:
      if len(rows) >= MAX_ROWS:
        break
      cleaned = {str(k).strip(): str(v or "").strip() for k, v in row.items() if k is not None}
      if any(cleaned.values()):
        rows.append(cleaned)
  return rows


def _http_get_json(url: str, headers: dict[str, str] | None = None) -> dict[str, Any] | None:
  req_headers = {"Accept": "application/json", "User-Agent": "DeLegalOpponentDB/1.0"}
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


def _normalize_pos(raw_pos: str) -> str:
  p = str(raw_pos or "").strip().upper()
  mapping = {
      "GB": "GB", "GK": "GB", "GOALKEEPER": "GB", "PORTERO": "GB",
      "DD": "DD", "RB": "DD", "RIGHT-BACK": "DD",
      "DG": "DG", "LB": "DG", "LEFT-BACK": "DG",
      "DC": "DC", "CB": "DC", "DEF": "DC", "DEFENDER": "DC",
      "MDC": "MDC", "CDM": "MDC", "DEFENSIVE MIDFIELD": "MDC",
      "MC": "MC", "CM": "MC", "MIL": "MC", "MIDFIELDER": "MC",
      "MOD": "MOD", "RW": "MOD", "RIGHT WING": "MOD",
      "MOG": "MOG", "LW": "MOG", "LEFT WING": "MOG",
      "AC": "AC", "ST": "AC", "CF": "AC", "ATT": "AC", "FORWARD": "AC",
  }
  return mapping.get(p, p[:6] if p else "MC")


def init_db(db_path: Path) -> sqlite3.Connection:
  db_path.parent.mkdir(parents=True, exist_ok=True)
  conn = sqlite3.connect(str(db_path), timeout=10.0)
  conn.execute("PRAGMA journal_mode=WAL;")
  conn.execute("PRAGMA busy_timeout=5000;")
  conn.execute("PRAGMA synchronous=NORMAL;")
  conn.executescript(
      """
      CREATE TABLE IF NOT EXISTS clubs (
        club_id TEXT PRIMARY KEY,
        club_name TEXT NOT NULL,
        country TEXT NOT NULL DEFAULT 'N/A',
        source TEXT NOT NULL DEFAULT 'local',
        fetched_at_utc TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS players (
        player_id TEXT NOT NULL,
        club_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        primary_position TEXT NOT NULL DEFAULT 'MC',
        status TEXT NOT NULL DEFAULT 'disponible',
        minutes_14d REAL NOT NULL DEFAULT 0,
        workload_index REAL NOT NULL DEFAULT 70.0,
        source TEXT NOT NULL DEFAULT 'local',
        updated_at_utc TEXT NOT NULL,
        PRIMARY KEY (club_id, player_id)
      );

      CREATE TABLE IF NOT EXISTS fixtures (
        fixture_id TEXT PRIMARY KEY,
        home_club_id TEXT NOT NULL,
        away_club_name TEXT NOT NULL,
        competition TEXT NOT NULL DEFAULT 'Liga/Coupe',
        match_date_iso TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'scheduled'
      );

      CREATE TABLE IF NOT EXISTS manual_overrides (
        club_id TEXT NOT NULL,
        player_id TEXT NOT NULL,
        full_name TEXT NOT NULL,
        primary_position TEXT NOT NULL,
        status TEXT NOT NULL,
        minutes_14d REAL NOT NULL,
        workload_index REAL NOT NULL,
        reason TEXT NOT NULL DEFAULT 'manual_csv_adjustment',
        updated_at_utc TEXT NOT NULL,
        PRIMARY KEY (club_id, player_id)
      );
      """
  )
  conn.commit()
  return conn


def _is_club_cache_fresh(conn: sqlite3.Connection, club_id: str, ttl_hours: int) -> bool:
  row = conn.execute("SELECT fetched_at_utc FROM clubs WHERE club_id = ?", (club_id,)).fetchone()
  if not row or not row[0]:
    return False
  try:
    fetched = datetime.fromisoformat(str(row[0]).replace("Z", "+00:00"))
    return (utc_now() - fetched) < timedelta(hours=ttl_hours)
  except ValueError:
    return False


def fetch_opponent_squad_free(opponent_name: str, api_key: str, requests_left: int) -> tuple[list[dict[str, str]], str, int]:
  used = 0
  players: list[dict[str, str]] = []
  source_used = "cache_or_seed"

  if api_key and used < requests_left:
    qs_team = urllib.parse.urlencode({"search": opponent_name})
    t_data = _http_get_json(
        f"https://v3.football.api-sports.io/teams?{qs_team}",
        headers={"x-apisports-key": api_key},
    )
    used += 1
    resp_list = t_data.get("response") if isinstance(t_data, dict) and isinstance(t_data.get("response"), list) else []
    if resp_list and isinstance(resp_list[0], dict):
      team_obj = resp_list[0].get("team") if isinstance(resp_list[0].get("team"), dict) else {}
      team_id = str(team_obj.get("id") or "").strip()
      if team_id and used < requests_left:
        qs_sq = urllib.parse.urlencode({"team": team_id})
        s_data = _http_get_json(
            f"https://v3.football.api-sports.io/players/squads?{qs_sq}",
            headers={"x-apisports-key": api_key},
        )
        used += 1
        s_resp = s_data.get("response") if isinstance(s_data, dict) and isinstance(s_data.get("response"), list) else []
        sq_players = s_resp[0].get("players") if s_resp and isinstance(s_resp[0], dict) else []
        for idx, p in enumerate((sq_players or [])[:MAX_ROWS], start=1):
          if isinstance(p, dict) and p.get("name"):
            players.append({
                "player_id": f"af_{p.get('id') or idx}",
                "full_name": str(p["name"]).strip(),
                "primary_position": _normalize_pos(str(p.get("position") or "MC")),
                "status": "disponible",
                "minutes_14d": "180",
                "workload_index": "74.0",
                "source": "apifootball_v3",
            })
        if players:
          return players, "apifootball_v3", used

  if used < requests_left:
    qs = urllib.parse.urlencode({"t": opponent_name})
    t_data = _http_get_json(f"https://www.thesportsdb.com/api/v1/json/3/searchteams.php?{qs}")
    used += 1
    teams = t_data.get("teams") if isinstance(t_data, dict) and isinstance(t_data.get("teams"), list) else []
    if teams and isinstance(teams[0], dict):
      team_id = str(teams[0].get("idTeam") or "").strip()
      if team_id and used < requests_left:
        qs_pl = urllib.parse.urlencode({"id": team_id})
        p_data = _http_get_json(f"https://www.thesportsdb.com/api/v1/json/3/lookup_all_players.php?{qs_pl}")
        used += 1
        raw_pl = p_data.get("player") if isinstance(p_data, dict) and isinstance(p_data.get("player"), list) else []
        for idx, p in enumerate(raw_pl[:MAX_ROWS], start=1):
          if isinstance(p, dict) and p.get("strPlayer"):
            players.append({
                "player_id": f"sdb_{p.get('idPlayer') or idx}",
                "full_name": str(p["strPlayer"]).strip(),
                "primary_position": _normalize_pos(str(p.get("strPosition") or "MC")),
                "status": "disponible",
                "minutes_14d": "160",
                "workload_index": "72.0",
                "source": "thesportsdb_v1",
            })
        if players:
          source_used = "thesportsdb_v1"

  return players, source_used, used


def extract_opponents_from_schedule(schedule_path: Path, fallback_opponent: str) -> list[dict[str, str]]:
  sched = _read_json_dict(schedule_path)
  items = sched.get("fixtures") or sched.get("matches") or sched.get("events") or []
  out: list[dict[str, str]] = []
  if isinstance(items, list):
    for idx, it in enumerate(items[:10], start=1):
      if not isinstance(it, dict):
        continue
      opp = str(it.get("opponent") or it.get("away_team") or it.get("title") or "").strip()
      if not opp:
        continue
      cid = opp.lower().replace(" ", "_")[:48]
      out.append({
          "fixture_id": str(it.get("id") or f"fix_{idx}"),
          "opponent_club_id": cid,
          "opponent_name": opp,
          "competition": str(it.get("competition") or "Calendrier officiel"),
          "match_date_iso": str(it.get("date") or it.get("date_iso") or ""),
      })
  if not out and fallback_opponent.strip():
    cid = fallback_opponent.strip().lower().replace(" ", "_")[:48]
    out.append({
        "fixture_id": "fix_default_opp",
        "opponent_club_id": cid,
        "opponent_name": fallback_opponent.strip(),
        "competition": "Prochain adversaire cible",
        "match_date_iso": "",
    })
  return out


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  fallback_opponent = sys.argv[2] if len(sys.argv) > 2 else "Independiente Medellin"
  ttl_hours = int(sys.argv[3]) if len(sys.argv) > 3 else DEFAULT_TTL_HOURS

  db_path = repo_arg / "data" / "catalog" / "delegal_sport.db"
  schedule_path = repo_arg / "web_delegal" / "public" / "data" / "schedule_window_latest.json"
  overrides_csv = repo_arg / "data" / "incoming" / "players_import.csv"
  out_diag = repo_arg / "data" / "outputs" / "diagnostics" / "opponent_scouting_latest.json"
  out_web = repo_arg / "web_delegal" / "public" / "data" / "opponent_scouting_latest.json"

  conn = init_db(db_path)
  now_iso = utc_now_iso()
  api_key = os.environ.get("API_FOOTBALL_KEY", "").strip()
  requests_used = 0

  # 1. Charger les ajustements manuels (exception : erreurs / jeunes promus)
  override_rows = _read_csv_rows(overrides_csv)
  for idx, row in enumerate(override_rows, start=1):
    full_name = row.get("full_name") or row.get("name") or ""
    if not full_name:
      continue
    club_id = (row.get("club_id") or "atletico_nacional").strip()
    player_id = (row.get("player_id") or f"ovr_{idx}").strip()
    pos = _normalize_pos(row.get("primary_position") or row.get("position") or "MC")
    status = (row.get("status") or "disponible").strip()
    try:
      mins = float(row.get("minutes_14d") or 0.0)
    except ValueError:
      mins = 0.0
    try:
      wl = float(row.get("workload_index") or 70.0)
    except ValueError:
      wl = 70.0
    conn.execute(
        """
        INSERT INTO manual_overrides
          (club_id, player_id, full_name, primary_position, status, minutes_14d, workload_index, reason, updated_at_utc)
        VALUES (?, ?, ?, ?, ?, ?, ?, 'manual_override_csv', ?)
        ON CONFLICT(club_id, player_id) DO UPDATE SET
          full_name=excluded.full_name,
          primary_position=excluded.primary_position,
          status=excluded.status,
          minutes_14d=excluded.minutes_14d,
          workload_index=excluded.workload_index,
          updated_at_utc=excluded.updated_at_utc
        """,
        (club_id, player_id, full_name, pos, status, mins, wl, now_iso),
    )

  # 2. Résoudre les adversaires & synchroniser avec cache TTL SQLite
  fixtures = extract_opponents_from_schedule(schedule_path, fallback_opponent)
  opponents_summary: list[dict[str, Any]] = []

  for fx in fixtures:
    opp_id = fx["opponent_club_id"]
    opp_name = fx["opponent_name"]
    conn.execute(
        """
        INSERT INTO fixtures (fixture_id, home_club_id, away_club_name, competition, match_date_iso, status)
        VALUES (?, 'atletico_nacional', ?, ?, ?, 'scheduled')
        ON CONFLICT(fixture_id) DO UPDATE SET
          away_club_name=excluded.away_club_name,
          competition=excluded.competition,
          match_date_iso=excluded.match_date_iso
        """,
        (fx["fixture_id"], opp_name, fx["competition"], fx["match_date_iso"]),
    )

    source_label = "sqlite_cache_ttl"
    if not _is_club_cache_fresh(conn, opp_id, ttl_hours) and requests_used < MAX_REQUESTS:
      fetched_players, src_used, used = fetch_opponent_squad_free(opp_name, api_key, MAX_REQUESTS - requests_used)
      requests_used += used
      source_label = src_used
      conn.execute(
          """
          INSERT INTO clubs (club_id, club_name, country, source, fetched_at_utc)
          VALUES (?, ?, 'Auto', ?, ?)
          ON CONFLICT(club_id) DO UPDATE SET
            club_name=excluded.club_name,
            source=excluded.source,
            fetched_at_utc=excluded.fetched_at_utc
          """,
          (opp_id, opp_name, src_used, now_iso),
      )
      for p in fetched_players:
        conn.execute(
            """
            INSERT INTO players
              (player_id, club_id, full_name, primary_position, status, minutes_14d, workload_index, source, updated_at_utc)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(club_id, player_id) DO UPDATE SET
              full_name=excluded.full_name,
              primary_position=excluded.primary_position,
              status=excluded.status,
              source=excluded.source,
              updated_at_utc=excluded.updated_at_utc
            """,
            (
                p["player_id"],
                opp_id,
                p["full_name"],
                p["primary_position"],
                p["status"],
                float(p["minutes_14d"]),
                float(p["workload_index"]),
                p["source"],
                now_iso,
            ),
        )

    # Appliquer la couche manual_overrides en priorité pour ce club
    ovr_rows = conn.execute(
        """
        SELECT player_id, full_name, primary_position, status, minutes_14d, workload_index
        FROM manual_overrides WHERE club_id = ?
        """,
        (opp_id,),
    ).fetchall()
    for ov in ovr_rows:
      conn.execute(
          """
          INSERT INTO players
            (player_id, club_id, full_name, primary_position, status, minutes_14d, workload_index, source, updated_at_utc)
          VALUES (?, ?, ?, ?, ?, ?, ?, 'manual_override', ?)
          ON CONFLICT(club_id, player_id) DO UPDATE SET
            full_name=excluded.full_name,
            primary_position=excluded.primary_position,
            status=excluded.status,
            minutes_14d=excluded.minutes_14d,
            workload_index=excluded.workload_index,
            source='manual_override',
            updated_at_utc=excluded.updated_at_utc
          """,
          (ov[0], opp_id, ov[1], ov[2], ov[3], ov[4], ov[5], now_iso),
      )

    p_rows = conn.execute(
        """
        SELECT player_id, full_name, primary_position, status, minutes_14d, workload_index, source
        FROM players WHERE club_id = ? ORDER BY full_name ASC
        """,
        (opp_id,),
    ).fetchall()
    opponents_summary.append({
        "fixture_id": fx["fixture_id"],
        "opponent_club_id": opp_id,
        "opponent_name": opp_name,
        "competition": fx["competition"],
        "source": source_label,
        "players_count": len(p_rows),
        "players": [
            {
                "player_id": r[0],
                "full_name": r[1],
                "primary_position": r[2],
                "status": r[3],
                "minutes_14d": r[4],
                "workload_index": r[5],
                "source": r[6],
            }
            for r in p_rows[:MAX_ROWS]
        ],
    })

  conn.commit()
  total_overrides = conn.execute("SELECT COUNT(*) FROM manual_overrides").fetchone()[0]
  total_clubs = conn.execute("SELECT COUNT(*) FROM clubs").fetchone()[0]
  total_players = conn.execute("SELECT COUNT(*) FROM players").fetchone()[0]
  conn.close()

  report = {
      "schema_version": "1.0.0",
      "generated_at_utc": now_iso,
      "db_path": "data/catalog/delegal_sport.db",
      "journal_mode": "WAL",
      "ttl_hours": ttl_hours,
      "requests_used": requests_used,
      "max_requests": MAX_REQUESTS,
      "totals": {
          "clubs": total_clubs,
          "players": total_players,
          "manual_overrides": total_overrides,
          "opponents_analyzed": len(opponents_summary),
      },
      "opponents": opponents_summary,
  }
  write_json_atomic(out_diag, report)
  write_json_atomic(out_web, report)

  print(
      f"OK: opponent_db_sync -> clubs={total_clubs}, players={total_players}, "
      f"overrides={total_overrides}, req={requests_used}/{MAX_REQUESTS}"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
