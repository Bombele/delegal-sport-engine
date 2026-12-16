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
  "$REPO_DIR/src/scouting" \
  "$REPO_DIR/web_delegal/public/data"

cat <<'EOF_TRAIN_PY' > "$REPO_DIR/src/scouting/training_recommendations.py.tmp"
from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


MAX_ITEMS = 100
MAX_SIM_SESSIONS = 12


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def clamp_100(val: Any) -> float:
    try:
        num = float(val)
    except (TypeError, ValueError):
        return 0.0
    if num < 0.0:
        return 0.0
    if num > 100.0:
        return 100.0
    return round(num, 1)


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
    target_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = target_path.with_name(f"{target_path.name}.tmp")
    tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    tmp_path.replace(target_path)


def infer_playstyle(pos: str, ratings: dict[str, float], workload: float) -> str:
    p = str(pos or "").upper()
    if workload >= 85.0:
        return "gestion_fraicheur_et_economie_course"
    if "MDC" in p:
        return "sentinelle_recuperation_axiale" if ratings["tactique"] >= ratings["technique"] else "relanceur_court_entre_lignes"
    if "DC" in p or "DEF" in p:
        return "defenseur_couverture_et_duels" if ratings["physique"] >= ratings["technique"] else "central_relanceur_ligne_haute"
    if "MIL" in p:
        return "milieu_box_to_box_projection"
    return "polyvalent_equilibre"


def compute_player_ratings(player: dict[str, Any], influence_delta: float = 0.0) -> dict[str, Any]:
    workload = clamp_100(player.get("workload_index") if player.get("workload_index") is not None else 70.0)
    mins_14d = float(player.get("minutes_14d") or 180.0)
    is_high_load = workload >= 85.0 or mins_14d >= 240.0
    fatigue_penalty = 8.0 if is_high_load else 0.0
    pos = str(player.get("primary_position") or "GEN").upper()

    base_tech = 76.0 + (4.0 if "MIL" in pos or "MDC" in pos else 0.0)
    base_tact = 77.0 + (4.0 if "MDC" in pos or "DC" in pos else 0.0)
    base_phys = 80.0 - fatigue_penalty * 0.5
    base_endur = max(45.0, 92.0 - (workload * 0.25))

    delta = max(-10.0, min(15.0, float(influence_delta)))
    ratings = {
        "technique": clamp_100(base_tech + delta),
        "tactique": clamp_100(base_tact + delta),
        "physique": clamp_100(base_phys + delta),
        "endurance_fraicheur": clamp_100(base_endur + delta * 0.6),
    }
    weakest_key = min(ratings, key=lambda k: ratings[k])
    playstyle = infer_playstyle(pos, ratings, workload)

    if is_high_load:
        individual_drill = (
            f"Allègement charge 48h, mobilité et travail ciblé '{weakest_key}' à faible intensité."
        )
        duration_min = 20
        sets_reps = "3 séries x 6 répétitions (récup. 90s)"
        tracking_status = "en_cours"
        completed_sessions = 1
    else:
        individual_drill = (
            f"Atelier individuel orienté '{weakest_key}' ({ratings[weakest_key]}/100) intégré au style '{playstyle}'."
        )
        duration_min = 30
        sets_reps = "4 séries x 8 répétitions (récup. 60s)"
        tracking_status = "planifie"
        completed_sessions = 0

    existing_dosage = player.get("prescription_dosage") if isinstance(player.get("prescription_dosage"), dict) else {}
    dosage = {
        "duration_minutes": int(existing_dosage.get("duration_minutes") or duration_min),
        "sets_x_reps": str(existing_dosage.get("sets_x_reps") or sets_reps),
        "tracking_status": str(existing_dosage.get("tracking_status") or tracking_status),
        "completed_sessions": int(existing_dosage.get("completed_sessions") if existing_dosage.get("completed_sessions") is not None else completed_sessions),
    }

    return {
        "ratings": ratings,
        "weakest_criterion": weakest_key,
        "playstyle": playstyle,
        "individual_training_plan": individual_drill,
        "prescription_dosage": dosage,
        "applied_influence_delta": round(delta, 2),
    }


def simulate_training_progression(
    player: dict[str, Any],
    sessions_count: int = 3,
    influence_delta: float = 0.0,
) -> dict[str, Any]:
    n_sessions = max(0, min(MAX_SIM_SESSIONS, int(sessions_count)))
    workload = clamp_100(player.get("workload_index") if player.get("workload_index") is not None else 70.0)
    mins_14d = float(player.get("minutes_14d") or 180.0)
    is_high_load = workload >= 85.0 or mins_14d >= 240.0

    base_rec = compute_player_ratings(player, influence_delta=influence_delta)
    current_ratings = dict(base_rec["ratings"])
    weakest = str(base_rec["weakest_criterion"])

    step_gain = 0.4 if is_high_load else 0.9
    overload_risk = is_high_load and n_sessions > 3

    projected_ratings: dict[str, float] = {}
    for k, val in current_ratings.items():
        bonus = step_gain * n_sessions
        if k == weakest:
            bonus *= 1.35
        if overload_risk and k == "endurance_fraicheur":
            bonus = -1.2 * (n_sessions - 3)
        projected_ratings[k] = clamp_100(float(val) + bonus)

    projected_workload = clamp_100(
        workload - (1.8 * n_sessions) if not overload_risk else workload + (1.5 * n_sessions)
    )
    projected_playstyle = infer_playstyle(
        str(player.get("primary_position") or "GEN"),
        projected_ratings,
        projected_workload,
    )

    return {
        "simulated_sessions": n_sessions,
        "overload_risk": overload_risk,
        "projected_ratings": projected_ratings,
        "projected_workload_index": projected_workload,
        "projected_playstyle": projected_playstyle,
    }


def apply_recommendations(
    repo_dir: Path,
    influence_delta: float = 2.0,
    tactical_directive: str = "Bloc compact médian, transitions rapides et couverture de l'axe en fin de match",
    sim_sessions: int = 3,
) -> int:
    latest_path = repo_dir / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
    if not latest_path.exists():
        print("WARN: delegal_sport_latest.json introuvable, rien a enrichir.")
        return 0

    try:
        payload = json.loads(latest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"ERR: lecture JSON impossible: {exc}", file=sys.stderr)
        return 1

    if not isinstance(payload, dict):
        return 1

    players = list(payload.get("players")) if isinstance(payload.get("players"), list) else []
    gaps = list(payload.get("gaps")) if isinstance(payload.get("gaps"), list) else []

    updated_players: list[dict[str, Any]] = []
    for p in players[:MAX_ITEMS]:
        if not isinstance(p, dict):
            continue
        rec = compute_player_ratings(p, influence_delta=influence_delta)
        sim = simulate_training_progression(p, sessions_count=sim_sessions, influence_delta=influence_delta)
        p_copy = dict(p)
        p_copy["ratings"] = rec["ratings"]
        p_copy["weakest_criterion"] = rec["weakest_criterion"]
        p_copy["playstyle"] = rec["playstyle"]
        p_copy["individual_training_plan"] = rec["individual_training_plan"]
        p_copy["prescription_dosage"] = rec["prescription_dosage"]
        p_copy["influence_delta"] = rec["applied_influence_delta"]
        p_copy["projected_progression"] = sim
        updated_players.append(p_copy)

    updated_gaps: list[dict[str, Any]] = []
    for g in gaps[:MAX_ITEMS]:
        if not isinstance(g, dict):
            continue
        g_copy = dict(g)
        base_action = str(g_copy.get("training_action") or "Travail collectif structuré").strip()
        sev = str(g_copy.get("severity") or "modere").strip().lower()
        coll_dosage = {
            "duration_minutes": 35 if sev == "critique" else 25,
            "sets_x_reps": "3 séquences x 6 min (récup. 2 min)" if sev == "critique" else "3 séquences x 5 min (récup. 90s)",
            "tracking_status": str(g_copy.get("tracking_status") or "planifie"),
        }
        g_copy["tactical_guidance"] = tactical_directive
        g_copy["collective_dosage"] = coll_dosage
        g_copy["collective_training_plan"] = (
            f"Groupe ({coll_dosage['duration_minutes']} min · {coll_dosage['sets_x_reps']}) : {base_action} | Directive : {tactical_directive}"
        )
        updated_gaps.append(g_copy)

    payload["players"] = updated_players
    payload["gaps"] = updated_gaps
    payload["coaching_model"] = {
        "tactical_directive": tactical_directive,
        "influence_delta": round(max(-10.0, min(15.0, float(influence_delta))), 2),
        "simulated_sessions": max(0, min(MAX_SIM_SESSIONS, int(sim_sessions))),
        "pivots_validated": True,
        "updated_at_utc": utc_now_iso(),
    }
    payload["generated_at_utc"] = utc_now_iso()

    write_json_atomic(latest_path, payload)
    print(
        f"OK: {len(updated_players)} joueur(s) simules sur {max(0, min(MAX_SIM_SESSIONS, int(sim_sessions)))} seance(s) | {len(updated_gaps)} plan(s) collectif(s)"
    )
    return 0


def main() -> int:
    repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
    delta_arg = float(sys.argv[2]) if len(sys.argv) > 2 else 2.0
    directive_arg = (
        sys.argv[3].strip()
        if len(sys.argv) > 3 and sys.argv[3].strip()
        else "Bloc compact médian, transitions rapides et couverture de l'axe en fin de match"
    )
    sim_arg = int(sys.argv[4]) if len(sys.argv) > 4 else 3
    return apply_recommendations(
        repo_arg,
        influence_delta=delta_arg,
        tactical_directive=directive_arg,
        sim_sessions=sim_arg,
    )


if __name__ == "__main__":
    raise SystemExit(main())
EOF_TRAIN_PY
mv "$REPO_DIR/src/scouting/training_recommendations.py.tmp" "$REPO_DIR/src/scouting/training_recommendations.py"

run_with_timeout "$MAX_CHECK_SECONDS" python3 -m py_compile "$REPO_DIR/src/scouting/training_recommendations.py"
run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/training_recommendations.py" "$REPO_DIR" "2.0"
log_info "Simulation d'impact d'entraînement validée."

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(coaching): simulation progression entrainement m69" >/dev/null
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
