#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=15
CIRCUIT_BREAKER_RETRIES=2

export GIT_TERMINAL_PROMPT=0

log_info() {
  printf '[%s] [INFO] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1"
}

log_err() {
  printf '[%s] [ERR] %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" "$1" >&2
}

run_with_timeout() {
  local secs="$1"
  shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "${secs}s" "$@"
  else
    "$@"
  fi
}

if ! command -v git >/dev/null 2>&1; then
  log_err "git est requis dans Termux."
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  log_err "python3 est requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p \
  "$REPO_DIR/data/catalog" \
  "$REPO_DIR/data/incoming" \
  "$REPO_DIR/src/scouting" \
  "$REPO_DIR/web_delegal/public/data"

if [ ! -f "$REPO_DIR/data/catalog/clubs.csv" ]; then
  cat <<'EOF_CLUBS' > "$REPO_DIR/data/catalog/clubs.csv.tmp"
club_id,club_name,country,division_or_level,sport,source,last_seen_utc
club_pilot_01,Club Pilote,FR,Amateur,football,seed,2026-12-16T00:00:00Z
club_tpm_01,TP Mazembe,CD,Linafoot / CAF,football,case_study_seed,2026-12-16T00:00:00Z
club_ven_01,Caracas FC,VE,Liga FUTVE,football,case_study_seed,2026-12-16T00:00:00Z
club_bel_01,Tempo Overijse,BE,Belgian National / D3,football,case_study_seed,2026-12-16T00:00:00Z
EOF_CLUBS
  mv "$REPO_DIR/data/catalog/clubs.csv.tmp" "$REPO_DIR/data/catalog/clubs.csv"
  log_info "Catalogue clubs initialisé : data/catalog/clubs.csv"
fi

if [ ! -f "$REPO_DIR/data/catalog/players_catalog.csv" ]; then
  cat <<'EOF_PLAYERS' > "$REPO_DIR/data/catalog/players_catalog.csv.tmp"
player_id,full_name,position,current_club_or_level,minutes_played,age,fit_score,status,source,last_seen_utc
p_cat_01,Carlos Mendez,MDC,Liga FutVe 2 / Tercera,1420,23,80.0,a_evaluer,seed,2026-12-16T00:00:00Z
EOF_PLAYERS
  mv "$REPO_DIR/data/catalog/players_catalog.csv.tmp" "$REPO_DIR/data/catalog/players_catalog.csv"
  log_info "Catalogue joueurs initialisé : data/catalog/players_catalog.csv"
fi

cat <<'EOF_STORE' > "$REPO_DIR/src/scouting/catalog_store.py.tmp"
from __future__ import annotations

import csv
import re
import unicodedata
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


CLUB_COLUMNS = [
    "club_id",
    "club_name",
    "country",
    "division_or_level",
    "sport",
    "source",
    "last_seen_utc",
]

PLAYER_COLUMNS = [
    "player_id",
    "full_name",
    "position",
    "current_club_or_level",
    "minutes_played",
    "age",
    "fit_score",
    "status",
    "source",
    "last_seen_utc",
]


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def slug_key(raw_text: str) -> str:
    norm = unicodedata.normalize("NFKD", str(raw_text or "").strip().lower())
    ascii_only = "".join(ch for ch in norm if not unicodedata.combining(ch))
    cleaned = re.sub(r"[^a-z0-9]+", "_", ascii_only).strip("_")
    return cleaned or "unknown"


def write_csv_atomic(csv_path: Path, fieldnames: list[str], rows: list[dict[str, Any]]) -> None:
    csv_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = csv_path.with_name(f"{csv_path.name}.tmp")
    with tmp_path.open("w", encoding="utf-8", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        for r in rows:
            clean_row = {col: ("" if r.get(col) is None else str(r.get(col))) for col in fieldnames}
            writer.writerow(clean_row)
    tmp_path.replace(csv_path)


def read_csv_safe(csv_path: Path) -> list[dict[str, str]]:
    if not csv_path.exists():
        return []
    out: list[dict[str, str]] = []
    with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
        reader = csv.DictReader(fh)
        for row in reader:
            if row and any(str(v or "").strip() for v in row.values()):
                out.append({str(k): str(v or "").strip() for k, v in row.items() if k})
    return out


def upsert_club_catalog(
    clubs_csv_path: Path,
    club_name: str,
    country: str = "",
    division_or_level: str = "",
    sport: str = "football",
    source: str = "pipeline_ingestion",
) -> list[dict[str, str]]:
    existing = read_csv_safe(clubs_csv_path)
    by_key: dict[str, dict[str, str]] = {}

    for row in existing:
        k = slug_key(row.get("club_name") or row.get("club_id") or "")
        by_key[k] = {
            "club_id": row.get("club_id") or f"club_{k[:16]}",
            "club_name": row.get("club_name") or "Club",
            "country": row.get("country") or "",
            "division_or_level": row.get("division_or_level") or "",
            "sport": row.get("sport") or "football",
            "source": row.get("source") or "catalog",
            "last_seen_utc": row.get("last_seen_utc") or utc_now_iso(),
        }

    clean_name = str(club_name or "").strip()
    if clean_name:
        k = slug_key(clean_name)
        prev = by_key.get(k, {})
        by_key[k] = {
            "club_id": prev.get("club_id") or f"club_{k[:16]}",
            "club_name": clean_name,
            "country": str(country or "").strip() or prev.get("country") or "",
            "division_or_level": str(division_or_level or "").strip() or prev.get("division_or_level") or "",
            "sport": str(sport or "").strip() or prev.get("sport") or "football",
            "source": str(source or "").strip() or prev.get("source") or "pipeline_ingestion",
            "last_seen_utc": utc_now_iso(),
        }

    ordered = sorted(by_key.values(), key=lambda item: item.get("club_name", ""))
    write_csv_atomic(clubs_csv_path, CLUB_COLUMNS, ordered)
    return ordered


def upsert_players_catalog(
    players_csv_path: Path,
    scored_candidates: list[dict[str, Any]],
) -> list[dict[str, str]]:
    existing = read_csv_safe(players_csv_path)
    by_key: dict[str, dict[str, str]] = {}

    for row in existing:
        name_part = slug_key(row.get("full_name") or "")
        pos_part = slug_key(row.get("position") or "gen")
        key = f"{name_part}__{pos_part}" if name_part != "unknown" else slug_key(row.get("player_id") or "")
        by_key[key] = {
            "player_id": row.get("player_id") or f"p_{key[:18]}",
            "full_name": row.get("full_name") or "",
            "position": row.get("position") or "GEN",
            "current_club_or_level": row.get("current_club_or_level") or "",
            "minutes_played": row.get("minutes_played") or "0",
            "age": row.get("age") or "0",
            "fit_score": row.get("fit_score") or "0.0",
            "status": row.get("status") or "a_evaluer",
            "source": row.get("source") or "catalog",
            "last_seen_utc": row.get("last_seen_utc") or utc_now_iso(),
        }

    now_iso = utc_now_iso()
    for cand in scored_candidates:
        if not isinstance(cand, dict):
            continue
        full_name = str(cand.get("full_name") or "").strip()
        if not full_name:
            continue
        pos = str(cand.get("position") or "GEN").strip().upper()
        key = f"{slug_key(full_name)}__{slug_key(pos)}"
        prev = by_key.get(key, {})

        new_club = str(cand.get("current_club_or_level") or "").strip() or prev.get("current_club_or_level") or ""
        new_mins = str(cand.get("minutes_played") if cand.get("minutes_played") is not None else prev.get("minutes_played") or "0")
        new_age = str(cand.get("age") if cand.get("age") is not None else prev.get("age") or "0")
        new_fit = str(cand.get("fit_score") if cand.get("fit_score") is not None else prev.get("fit_score") or "0.0")
        new_status = str(cand.get("status") or prev.get("status") or "a_evaluer").strip()
        new_source = str(cand.get("source") or prev.get("source") or "csv_scouting").strip()
        player_id = prev.get("player_id") or str(cand.get("candidate_id") or "").strip() or f"p_{key[:18]}"

        by_key[key] = {
            "player_id": player_id,
            "full_name": full_name,
            "position": pos,
            "current_club_or_level": new_club,
            "minutes_played": new_mins,
            "age": new_age,
            "fit_score": new_fit,
            "status": new_status,
            "source": new_source,
            "last_seen_utc": now_iso,
        }

    ordered = sorted(
        by_key.values(),
        key=lambda item: float(item.get("fit_score") or 0.0),
        reverse=True,
    )
    write_csv_atomic(players_csv_path, PLAYER_COLUMNS, ordered)
    return ordered
EOF_STORE
mv "$REPO_DIR/src/scouting/catalog_store.py.tmp" "$REPO_DIR/src/scouting/catalog_store.py"

cat <<'EOF_PY' > "$REPO_DIR/src/scouting/ingest_candidates.py.tmp"
from __future__ import annotations

import csv
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from src.scouting.catalog_store import (
    upsert_club_catalog,
    upsert_players_catalog,
)


def clamp_score(value: float) -> float:
    if value < 0.0:
        return 0.0
    if value > 100.0:
        return 100.0
    return round(value, 1)


def normalize_position(raw_pos: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9/]", "", str(raw_pos or "")).upper()
    return cleaned or "GEN"


def normalize_status(raw_status: str) -> str:
    norm = str(raw_status or "").strip().lower()
    if norm in {"retenu_essai", "shortlisted", "essai"}:
        return "retenu_essai"
    return "a_evaluer"


def parse_int(raw_val: Any, default: int = 0) -> int:
    try:
        if raw_val is None or str(raw_val).strip() == "":
            return default
        return int(float(str(raw_val).strip()))
    except (ValueError, TypeError):
        return default


def position_matches_gap(candidate_pos: str, target_pos: str) -> bool:
    cand_tokens = [t.strip() for t in re.split(r"[/,\s]+", candidate_pos.upper()) if t.strip()]
    target_tokens = [t.strip() for t in re.split(r"[/,\s]+", target_pos.upper()) if t.strip()]
    for c_tok in cand_tokens:
        for t_tok in target_tokens:
            if c_tok == t_tok or c_tok.startswith(t_tok) or t_tok.startswith(c_tok):
                return True
    return False


def compute_fit_score(candidate: dict[str, Any], gaps: list[dict[str, Any]]) -> float:
    pos = normalize_position(str(candidate.get("position", "GEN")))
    minutes_played = max(0, parse_int(candidate.get("minutes_played"), 0))
    age = parse_int(candidate.get("age"), 0)

    minutes_component = min(45.0, (minutes_played / 1800.0) * 45.0)

    gap_component = 15.0
    for gap in gaps:
        if not isinstance(gap, dict):
            continue
        target_pos = str(gap.get("target_position") or gap.get("position") or "").strip()
        if target_pos and position_matches_gap(pos, target_pos):
            sev = str(gap.get("severity") or "modere").strip().lower()
            rec_needed = bool(gap.get("recruitment_needed", False))
            pts = 24.0
            if sev == "critique":
                pts += 12.0
            elif sev == "modere":
                pts += 6.0
            if rec_needed:
                pts += 9.0
            gap_component = max(gap_component, min(45.0, pts))

    age_component = 5.0
    if 18 <= age <= 27:
        age_component = 10.0
    elif 28 <= age <= 31:
        age_component = 7.0
    elif age == 0:
        age_component = 5.0

    return clamp_score(minutes_component + gap_component + age_component)


def load_csv_candidates(csv_path: Path) -> list[dict[str, Any]]:
    if not csv_path.exists():
        return []
    rows: list[dict[str, Any]] = []
    with csv_path.open("r", encoding="utf-8-sig", newline="") as fh:
        reader = csv.DictReader(fh)
        for idx, row in enumerate(reader):
            if not row or not any(str(v or "").strip() for v in row.values()):
                continue
            full_name = str(row.get("full_name") or "").strip()
            if not full_name:
                continue
            cand_id = str(row.get("candidate_id") or "").strip() or f"c_ext_{idx + 1:02d}"
            rows.append(
                {
                    "candidate_id": cand_id,
                    "full_name": full_name,
                    "position": normalize_position(str(row.get("position") or "GEN")),
                    "current_club_or_level": str(row.get("current_club_or_level") or "Non renseigné").strip(),
                    "minutes_played": max(0, parse_int(row.get("minutes_played"), 0)),
                    "age": max(0, parse_int(row.get("age"), 0)),
                    "source": str(row.get("source") or "csv_scouting").strip(),
                    "status": normalize_status(str(row.get("status") or "a_evaluer")),
                }
            )
    return rows


def load_json_safe(json_path: Path, default: dict[str, Any]) -> dict[str, Any]:
    if not json_path.exists():
        return dict(default)
    try:
        data = json.loads(json_path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else dict(default)
    except (OSError, json.JSONDecodeError):
        return dict(default)


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target_path.with_name(f"{target_path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(target_path)


def run_ingestion(repo_dir: Path) -> int:
    csv_path = repo_dir / "data" / "incoming" / "scouting_candidates.csv"
    out_candidates_json = repo_dir / "data" / "incoming" / "scouting_candidates.json"
    web_latest_json = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    clubs_csv = repo_dir / "data" / "catalog" / "clubs.csv"
    players_csv = repo_dir / "data" / "catalog" / "players_catalog.csv"

    default_payload: dict[str, Any] = {
        "schema_version": "1.0.0",
        "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "club_id": "pilot_club",
        "players": [],
        "sessions": [],
        "events": [],
        "gaps": [
            {
                "gap_id": "g_01",
                "domain": "tactique",
                "severity": "critique",
                "title": "Recuperation et couverture axe central",
                "evidence_count": 3,
                "confidence_score": 0.8,
                "target_position": "MDC/DC",
                "training_action": "Bloc compact et transitions defensives.",
                "recruitment_needed": True,
            }
        ],
        "candidates": [],
    }

    current_payload = load_json_safe(web_latest_json, default_payload)
    gaps = current_payload.get("gaps") if isinstance(current_payload.get("gaps"), list) else []
    raw_candidates = load_csv_candidates(csv_path)

    scored_candidates: list[dict[str, Any]] = []
    for cand in raw_candidates:
        fit = compute_fit_score(cand, gaps)
        scored_candidates.append(
            {
                "candidate_id": cand["candidate_id"],
                "full_name": cand["full_name"],
                "position": cand["position"],
                "current_club_or_level": cand["current_club_or_level"],
                "minutes_played": cand["minutes_played"],
                "age": cand["age"],
                "source": cand["source"],
                "fit_score": fit,
                "status": cand["status"],
            }
        )

    scored_candidates.sort(key=lambda item: float(item.get("fit_score", 0.0)), reverse=True)

    club_label = str(current_payload.get("club_id") or "pilot_club").strip()
    clubs_rows = upsert_club_catalog(
        clubs_csv,
        club_name=club_label,
        sport="football",
        source="ingest_candidates",
    )
    players_rows = upsert_players_catalog(players_csv, scored_candidates)

    scouting_export = {
        "schema_version": "1.0.0",
        "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source_csv": str(csv_path.relative_to(repo_dir)),
        "candidates_count": len(scored_candidates),
        "catalog_players_count": len(players_rows),
        "catalog_clubs_count": len(clubs_rows),
        "candidates": scored_candidates,
    }
    write_json_atomic(out_candidates_json, scouting_export)

    existing_candidates = (
        current_payload.get("candidates") if isinstance(current_payload.get("candidates"), list) else []
    )
    merged_by_id: dict[str, dict[str, Any]] = {}
    for item in existing_candidates:
        if isinstance(item, dict) and item.get("candidate_id"):
            merged_by_id[str(item["candidate_id"])] = dict(item)
    for item in scored_candidates:
        merged_by_id[str(item["candidate_id"])] = dict(item)

    merged_list = sorted(
        merged_by_id.values(),
        key=lambda item: float(item.get("fit_score", 0.0)),
        reverse=True,
    )
    current_payload["candidates"] = merged_list
    current_payload["generated_at_utc"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    write_json_atomic(web_latest_json, current_payload)

    print(f"OK: {len(scored_candidates)} candidats ingeres depuis {csv_path.name}")
    print(f"OK: catalogue joueurs deduplique ({len(players_rows)} entrees) -> {players_csv.relative_to(repo_dir)}")
    print(f"OK: catalogue clubs deduplique ({len(clubs_rows)} entrees) -> {clubs_csv.relative_to(repo_dir)}")
    return 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    return run_ingestion(repo_arg)


if __name__ == "__main__":
    raise SystemExit(main())
EOF_PY
mv "$REPO_DIR/src/scouting/ingest_candidates.py.tmp" "$REPO_DIR/src/scouting/ingest_candidates.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile \
  "$REPO_DIR/src/scouting/catalog_store.py" \
  "$REPO_DIR/src/scouting/ingest_candidates.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/ingest_candidates.py" "$REPO_DIR"
log_info "Catalogue persistant et ingestion exécutés et validés."

find "$REPO_DIR" -name "*.tmp" -type f -delete

if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.name "Camille Bombele"
fi
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" config user.email "cbltec@proton.me"
fi

if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote get-url origin >/dev/null 2>&1; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote set-url origin "$REMOTE_URL"
else
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" remote add origin "$REMOTE_URL"
fi

run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" add -A
if ! run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" diff --cached --quiet; then
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(catalog): catalogue persistant joueurs/clubs et deduplication m60" >/dev/null
  log_info "Commit enregistré sur $BRANCH_NAME."
fi

attempt=1
pushed=0
while [ "$attempt" -le "$CIRCUIT_BREAKER_RETRIES" ]; do
  log_info "Tentative push $attempt/$CIRCUIT_BREAKER_RETRIES vers $REMOTE_URL ($BRANCH_NAME)..."
  if run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" push -u origin "$BRANCH_NAME"; then
    pushed=1
    break
  fi
  attempt=$((attempt + 1))
  sleep 2
done

if [ "$pushed" -eq 1 ]; then
  log_info "Synchronisation GitHub réussie sur $BRANCH_NAME."
else
  log_err "Push distant non abouti après $CIRCUIT_BREAKER_RETRIES tentatives (commit local conservé)."
  exit 1
fi
