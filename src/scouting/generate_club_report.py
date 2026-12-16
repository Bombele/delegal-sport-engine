from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


MAX_ITEMS = 100


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def load_json_safe(path: Path, default: dict[str, Any]) -> dict[str, Any]:
    if not path.exists():
        return dict(default)
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
        return parsed if isinstance(parsed, dict) else dict(default)
    except (OSError, json.JSONDecodeError):
        return dict(default)


def write_text_atomic(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_name(f"{path.name}.tmp")
    tmp_path.write_text(content, encoding="utf-8")
    tmp_path.replace(path)


def write_json_atomic(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_name(f"{path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(path)


def generate_report(repo_dir: Path) -> int:
    now_iso = utc_now_iso()
    latest_path = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    cases_path = repo_dir / "data" / "case_studies" / "cases_billing_sim.json"
    out_md = repo_dir / "data" / "reports" / "club_brief_latest.md"
    out_json = repo_dir / "data" / "reports" / "club_brief_latest.json"

    latest = load_json_safe(latest_path, {})
    cases_bundle = load_json_safe(cases_path, {"cases": []})

    cases = cases_bundle.get("cases") if isinstance(cases_bundle.get("cases"), list) else []
    players = latest.get("players") if isinstance(latest.get("players"), list) else []
    sessions = latest.get("sessions") if isinstance(latest.get("sessions"), list) else []
    events = latest.get("events") if isinstance(latest.get("events"), list) else []
    gaps = latest.get("gaps") if isinstance(latest.get("gaps"), list) else []
    candidates = latest.get("candidates") if isinstance(latest.get("candidates"), list) else []

    alerts = [
        p
        for p in players[:MAX_ITEMS]
        if isinstance(p, dict)
        and (
            float(p.get("workload_index") or 0.0) >= 85.0
            or int(float(p.get("minutes_14d") or 0)) >= 240
        )
    ]

    md_lines: list[str] = [
        "# Rapport Opérationnel Multi-Clubs — DeLegal Sport",
        "",
        f"- **Généré (UTC) :** `{now_iso}`",
        f"- **Périmètre actif :** `{latest.get('club_id') or 'default_club'}`",
        f"- **Compteurs :** {len(players)} joueur(s) · {len(sessions)} séance(s) · {len(events)} événement(s) · {len(gaps)} lacune(s) · {len(candidates)} candidat(s)",
        f"- **Alertes charge détectées :** {len(alerts)}",
        "",
        "## Études de cas & simulations de facturation",
        "",
    ]

    brief_cases: list[dict[str, Any]] = []
    for cs in cases[:MAX_ITEMS]:
        if not isinstance(cs, dict):
            continue
        sim = cs.get("billing_simulation") if isinstance(cs.get("billing_simulation"), dict) else {}
        amt = (
            f"{sim.get('estimated_amount_usd')} USD"
            if sim.get("estimated_amount_usd") is not None
            else f"{sim.get('estimated_amount_eur')} EUR"
            if sim.get("estimated_amount_eur") is not None
            else "À calibrer"
        )
        md_lines.append(
            f"- **{cs.get('club_name')} ({cs.get('region')})** — {sim.get('offer_type') or 'Mission'} — Simulation : **{amt}** (`{sim.get('simulation_status') or 'simulation'}`)"
        )
        brief_cases.append(
            {
                "case_id": cs.get("case_id"),
                "region": cs.get("region"),
                "club_id": cs.get("club_id"),
                "club_name": cs.get("club_name"),
                "billing_simulation": sim,
                "gaps_count": len(cs.get("gaps") or []) if isinstance(cs.get("gaps"), list) else 0,
                "candidates_count": len(cs.get("candidates") or []) if isinstance(cs.get("candidates"), list) else 0,
            }
        )

    md_lines.extend(["", "## Alertes de charge (14 jours)", ""])
    if alerts:
        for p in alerts[:20]:
            md_lines.append(
                f"- **{p.get('full_name')}** ({p.get('primary_position') or 'GEN'}) : charge `{p.get('workload_index')}` / 14j `{p.get('minutes_14d')}` min"
            )
    else:
        md_lines.append("- Aucune alerte de charge active.")

    md_lines.extend(["", "## Candidats scorés (aperçu)", ""])
    if candidates:
        for c in candidates[:20]:
            if isinstance(c, dict):
                md_lines.append(
                    f"- **{c.get('full_name')}** ({c.get('position') or 'GEN'}) — Fit : `{c.get('fit_score')}`/100 — {c.get('current_club_or_level') or '-'}"
                )
    else:
        md_lines.append("- Aucun candidat scoré.")

    write_text_atomic(out_md, "\n".join(md_lines) + "\n")

    report_payload = {
        "schema_version": "1.0.0",
        "generated_at_utc": now_iso,
        "club_id": latest.get("club_id") or "default_club",
        "counts": {
            "players": len(players),
            "sessions": len(sessions),
            "events": len(events),
            "gaps": len(gaps),
            "candidates": len(candidates),
            "workload_alerts": len(alerts),
        },
        "cases": brief_cases,
    }
    write_json_atomic(out_json, report_payload)

    print(f"OK: rapport MD genere -> {out_md.relative_to(repo_dir)}")
    print(f"OK: rapport JSON genere -> {out_json.relative_to(repo_dir)}")
    return 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    return generate_report(repo_arg)


if __name__ == "__main__":
    raise SystemExit(main())
