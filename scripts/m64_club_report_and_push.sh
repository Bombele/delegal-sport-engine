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
  "$REPO_DIR/data/reports" \
  "$REPO_DIR/src/scouting"

cat <<'EOF_REP_PY' > "$REPO_DIR/src/scouting/generate_club_report.py.tmp"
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
EOF_REP_PY
mv "$REPO_DIR/src/scouting/generate_club_report.py.tmp" "$REPO_DIR/src/scouting/generate_club_report.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/generate_club_report.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/generate_club_report.py" "$REPO_DIR"
log_info "Rapport multi-clubs généré et validé."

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(reports): generateur rapport multi-clubs et facturation m64" >/dev/null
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
