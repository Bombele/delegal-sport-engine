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
