from __future__ import annotations

import csv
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
MAX_ROWS = 500


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_text_atomic(target_path: Path, content: str) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(content, encoding="utf-8")
  tmp_path.replace(target_path)


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  write_text_atomic(target_path, json.dumps(payload, indent=2, ensure_ascii=False) + "\n")


def write_csv_atomic(target_path: Path, fieldnames: list[str], rows: list[dict[str, Any]]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  with tmp_path.open("w", encoding="utf-8", newline="") as fh:
    writer = csv.DictWriter(fh, fieldnames=fieldnames)
    writer.writeheader()
    for row in rows[:MAX_ROWS]:
      writer.writerow({k: row.get(k, "") for k in fieldnames})
  tmp_path.replace(target_path)


def _http_get_json(url: str, headers: dict[str, str] | None = None) -> dict[str, Any] | None:
  req_headers = {"Accept": "application/json", "User-Agent": "DeLegalSportProSync/1.0"}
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


def _read_json_dict(path: Path) -> dict[str, Any]:
  if not path.exists() or not path.is_file():
    return {}
  try:
    data = json.loads(path.read_text(encoding="utf-8"))
    return data if isinstance(data, dict) else {}
  except Exception:
    return {}


def fetch_thesportsdb_players(club_query: str) -> tuple[dict[str, Any] | None, list[dict[str, Any]], int]:
  req_used = 0
  qs_team = urllib.parse.urlencode({"t": club_query})
  team_data = _http_get_json(f"https://www.thesportsdb.com/api/v1/json/3/searchteams.php?{qs_team}")
  req_used += 1
  if not team_data or not isinstance(team_data.get("teams"), list) or not team_data["teams"]:
    return None, [], req_used

  team = team_data["teams"][0]
  team_id = str(team.get("idTeam") or "").strip()
  if not team_id or req_used >= MAX_REQUESTS:
    return team, [], req_used

  qs_pl = urllib.parse.urlencode({"id": team_id})
  pl_data = _http_get_json(f"https://www.thesportsdb.com/api/v1/json/3/lookup_all_players.php?{qs_pl}")
  req_used += 1
  players = pl_data.get("player") if isinstance(pl_data, dict) and isinstance(pl_data.get("player"), list) else []
  return team, [p for p in players[:MAX_ROWS] if isinstance(p, dict)], req_used


def fetch_apifootball_squad(team_id: str, api_key: str) -> tuple[list[dict[str, Any]], int]:
  if not api_key.strip():
    return [], 0
  qs = urllib.parse.urlencode({"team": team_id})
  data = _http_get_json(
      f"https://v3.football.api-sports.io/players/squads?{qs}",
      headers={"x-apisports-key": api_key.strip()},
  )
  if not data or not isinstance(data.get("response"), list) or not data["response"]:
    return [], 1
  players = data["response"][0].get("players") if isinstance(data["response"][0], dict) else []
  return [p for p in (players or [])[:MAX_ROWS] if isinstance(p, dict)], 1


def _normalize_pos(raw_pos: str) -> str:
  p = str(raw_pos or "").strip().upper()
  if p in {"GB", "GK", "GOALKEEPER", "PORTERO"}:
    return "GB"
  if p in {"DD", "RB", "RIGHT-BACK"}:
    return "DD"
  if p in {"DG", "LB", "LEFT-BACK"}:
    return "DG"
  if p in {"DC", "CB", "DEF", "DEFENDER", "CENTRE-BACK"}:
    return "DC"
  if p in {"MDC", "CDM", "DEFENSIVE MIDFIELD"}:
    return "MDC"
  if p in {"MC", "CM", "MIL", "MIDFIELDER"}:
    return "MC"
  if p in {"MOD", "RW", "RIGHT WING"}:
    return "MOD"
  if p in {"MOG", "LW", "LEFT WING"}:
    return "MOG"
  if p in {"AC", "ST", "CF", "ATT", "ATTACKER", "FORWARD"}:
    return "AC"
  return p[:6] if p else "MC"


def _compute_fit_score(minutes_played: int, age: int, position: str) -> float:
  base = 65.0
  min_bonus = min(20.0, (max(0, minutes_played) / 1800.0) * 20.0)
  age_bonus = 10.0 if 20 <= age <= 27 else (6.0 if 17 <= age <= 30 else 3.0)
  pos_bonus = 2.0 if position in {"DC", "MDC", "MC", "AC"} else 1.0
  return round(min(99.0, base + min_bonus + age_bonus + pos_bonus), 1)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  club_query = sys.argv[2] if len(sys.argv) > 2 else "Atletico Nacional"
  api_team_id = sys.argv[3] if len(sys.argv) > 3 else "1138"

  data_root = repo_arg / "data"
  catalog_dir = data_root / "catalog"
  incoming_dir = data_root / "incoming"
  reports_dir = data_root / "reports"
  web_data_dir = repo_arg / "web_delegal" / "public" / "data"

  for d in (catalog_dir, incoming_dir, reports_dir, web_data_dir):
    d.mkdir(parents=True, exist_ok=True)

  api_key = os.environ.get("API_FOOTBALL_KEY", "").strip()
  requests_used = 0
  sources_used: list[str] = []

  web_payload = _read_json_dict(web_data_dir / "delegal_sport_latest.json")
  club_id = str(web_payload.get("club_id") or "atletico_nacional")
  local_players = [p for p in (web_payload.get("players") or []) if isinstance(p, dict)]

  clubs_map: dict[str, dict[str, Any]] = {
      club_id: {
          "club_id": club_id,
          "club_name": club_query,
          "country": "Colombie" if "nacional" in club_query.lower() else "N/A",
          "source": "local_seed",
      }
  }

  players_map: dict[str, dict[str, Any]] = {}
  for p in local_players:
    pid = str(p.get("player_id") or p.get("full_name") or "").strip()
    if not pid:
      continue
    players_map[pid] = {
        "player_id": pid,
        "club_id": str(p.get("club_id") or club_id),
        "full_name": str(p.get("full_name") or pid),
        "primary_position": _normalize_pos(str(p.get("primary_position") or "MC")),
        "status": str(p.get("status") or "disponible"),
        "minutes_14d": str(p.get("minutes_14d") if p.get("minutes_14d") is not None else 0),
        "workload_index": str(p.get("workload_index") if p.get("workload_index") is not None else 70.0),
        "source": "local_delegal_sport_latest",
    }

  if api_key and requests_used < MAX_REQUESTS:
    api_players, used = fetch_apifootball_squad(api_team_id, api_key)
    requests_used += used
    if api_players:
      sources_used.append("apifootball_v3")
      for idx, p in enumerate(api_players[:MAX_ROWS], start=1):
        name = str(p.get("name") or f"Player_{idx}").strip()
        pid = f"af_{p.get('id') or idx}"
        players_map[pid] = {
            "player_id": pid,
            "club_id": club_id,
            "full_name": name,
            "primary_position": _normalize_pos(str(p.get("position") or "MC")),
            "status": "disponible",
            "minutes_14d": "180",
            "workload_index": "75.0",
            "source": "apifootball_v3",
        }

  if requests_used < MAX_REQUESTS:
    team_info, sdb_players, used = fetch_thesportsdb_players(club_query)
    requests_used += used
    if team_info:
      sources_used.append("thesportsdb_v1")
      t_name = str(team_info.get("strTeam") or club_query).strip()
      t_country = str(team_info.get("strCountry") or "N/A").strip()
      clubs_map[club_id] = {
          "club_id": club_id,
          "club_name": t_name,
          "country": t_country,
          "source": "thesportsdb_v1",
      }
      for idx, p in enumerate(sdb_players[:MAX_ROWS], start=1):
        name = str(p.get("strPlayer") or "").strip()
        if not name:
          continue
        pid = f"sdb_{p.get('idPlayer') or idx}"
        players_map[pid] = {
            "player_id": pid,
            "club_id": club_id,
            "full_name": name,
            "primary_position": _normalize_pos(str(p.get("strPosition") or "MC")),
            "status": "disponible",
            "minutes_14d": "160",
            "workload_index": "72.0",
            "source": "thesportsdb_v1",
        }

  manual_players = _read_csv_rows(incoming_dir / "players_import.csv")
  if manual_players:
    sources_used.append("manual_players_import_csv")
    for idx, row in enumerate(manual_players, start=1):
      full_name = row.get("full_name") or row.get("name") or ""
      if not full_name:
        continue
      pid = row.get("player_id") or f"csv_{idx}"
      players_map[pid] = {
          "player_id": pid,
          "club_id": row.get("club_id") or club_id,
          "full_name": full_name,
          "primary_position": _normalize_pos(row.get("primary_position") or row.get("position") or "MC"),
          "status": row.get("status") or "disponible",
          "minutes_14d": row.get("minutes_14d") or "0",
          "workload_index": row.get("workload_index") or "70.0",
          "source": "manual_csv",
      }

  cand_csv_path = incoming_dir / "scouting_candidates.csv"
  cand_rows = _read_csv_rows(cand_csv_path)
  candidates_out: list[dict[str, Any]] = []
  for idx, row in enumerate(cand_rows, start=1):
    name = row.get("full_name") or row.get("name") or ""
    if not name:
      continue
    pos = _normalize_pos(row.get("position") or "MC")
    try:
      mins = int(float(row.get("minutes_played") or 0))
    except ValueError:
      mins = 0
    try:
      age = int(float(row.get("age") or 24))
    except ValueError:
      age = 24
    fit = _compute_fit_score(mins, age, pos)
    candidates_out.append({
        "candidate_id": row.get("candidate_id") or f"cand_{idx}",
        "full_name": name,
        "position": pos,
        "current_club_or_level": row.get("current_club_or_level") or "Import local",
        "minutes_played": mins,
        "age": age,
        "source": row.get("source") or "manual_csv",
        "fit_score": fit,
        "status": row.get("status") or "a_evaluer",
    })

  if not candidates_out:
    existing_json = _read_json_dict(incoming_dir / "scouting_candidates.json")
    if isinstance(existing_json.get("candidates"), list):
      candidates_out = [c for c in existing_json["candidates"][:MAX_ROWS] if isinstance(c, dict)]

  candidates_out.sort(key=lambda c: float(c.get("fit_score") or 0.0), reverse=True)

  club_rows = list(clubs_map.values())
  player_rows = list(players_map.values())

  write_csv_atomic(catalog_dir / "clubs.csv", ["club_id", "club_name", "country", "source"], club_rows)
  write_csv_atomic(
      catalog_dir / "players_catalog.csv",
      ["player_id", "club_id", "full_name", "primary_position", "status", "minutes_14d", "workload_index", "source"],
      player_rows,
  )

  cand_json_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "source_csv": "data/incoming/scouting_candidates.csv",
      "candidates_count": len(candidates_out),
      "catalog_players_count": len(player_rows),
      "catalog_clubs_count": len(club_rows),
      "sources_used": sources_used or ["local_only"],
      "candidates": candidates_out,
  }
  write_json_atomic(incoming_dir / "scouting_candidates.json", cand_json_payload)

  thresholds_cfg = _read_json_dict(repo_arg / "config" / "thresholds.json")
  wl_cfg = thresholds_cfg.get("workload") if isinstance(thresholds_cfg.get("workload"), dict) else {}
  max_minutes_14d = float(wl_cfg.get("max_minutes_14d") or 270.0)
  max_workload_idx = float(wl_cfg.get("max_workload_index") or 85.0)

  alerts = [
      p for p in player_rows
      if float(p.get("workload_index") or 0.0) >= max_workload_idx
      and float(p.get("minutes_14d") or 0.0) >= max_minutes_14d
  ]
  brief_json = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "club_id": club_id,
      "sources_used": sources_used or ["local_only"],
      "requests_used": requests_used,
      "counts": {
          "clubs": len(club_rows),
          "players": len(player_rows),
          "candidates": len(candidates_out),
          "workload_alerts": len(alerts),
      },
  }
  write_json_atomic(reports_dir / "club_brief_latest.json", brief_json)

  md_lines = [
      "# Rapport Opérationnel Club — DeLegal Sport",
      f"- **Généré (UTC) :** `{brief_json['generated_at_utc']}`",
      f"- **Périmètre actif :** `{club_id}` ({club_query})",
      f"- **Sources actives :** `{', '.join(brief_json['sources_used'])}` (requêtes={requests_used}/{MAX_REQUESTS})",
      f"- **Compteurs :** {len(club_rows)} club(s) · {len(player_rows)} joueur(s) · {len(candidates_out)} candidat(s) · {len(alerts)} alerte(s) charge",
      "",
      "## Alertes de charge (14 jours)",
  ]
  if alerts:
    for a in alerts[:20]:
      md_lines.append(
          f"- **{a['full_name']}** ({a['primary_position']}) : charge `{a['workload_index']}` / 14j `{a['minutes_14d']}` min"
      )
  else:
    md_lines.append("- Aucune alerte de charge détectée.")

  md_lines.extend(["", "## Candidats scorés (aperçu)"])
  for c in candidates_out[:15]:
    md_lines.append(
        f"- **{c.get('full_name')}** ({c.get('position')}) — Fit : `{c.get('fit_score')}`/100 — {c.get('current_club_or_level')}"
    )
  md_lines.append("")
  write_text_atomic(reports_dir / "club_brief_latest.md", "\n".join(md_lines))

  print(
      f"OK: sync pro terminée -> clubs={len(club_rows)}, players={len(player_rows)}, "
      f"candidates={len(candidates_out)}, alerts={len(alerts)}, req={requests_used}/{MAX_REQUESTS}"
  )
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
