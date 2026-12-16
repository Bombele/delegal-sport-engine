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
