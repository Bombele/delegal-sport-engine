#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : régression visible en navigation privée et absence d'audit croisant thresholds.json, cases_billing_sim.json et UI
# Solution : audit complet borné + contrôle symboles FM + synchro dist/ + push Git avec timeout et disjoncteur

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=25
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

run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" <<'PY_REG_AUDIT'
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys

repo = Path(sys.argv[1]).resolve()
thresholds_p = repo / "config" / "thresholds.json"
billing_p = repo / "data" / "case_studies" / "cases_billing_sim.json"
latest_json_p = repo / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
sport_ui_p = repo / "web_delegal" / "src" / "sport_ui.js"
sport_html_p = repo / "web_delegal" / "pages" / "sport" / "index.html"
out_md = repo / "web_delegal" / "public" / "data" / "full_regression_audit_latest.md"

def _read_json_summary(p: Path) -> str:
  if not p.exists():
    return "ABSENT"
  try:
    obj = json.loads(p.read_text(encoding="utf-8"))
    if isinstance(obj, dict):
      keys = list(obj.keys())[:8]
      players_len = len(obj["players"]) if isinstance(obj.get("players"), list) else None
      extra = f", players={players_len}" if players_len is not None else ""
      return f"OK (keys={keys}{extra})"
    if isinstance(obj, list):
      return f"OK (list_len={len(obj)})"
    return "OK"
  except Exception as exc:
    return f"ERREUR ({exc})"

ui_txt = sport_ui_p.read_text(encoding="utf-8", errors="replace") if sport_ui_p.exists() else ""
html_txt = sport_html_p.read_text(encoding="utf-8", errors="replace") if sport_html_p.exists() else ""

try:
  head_sha = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "--short", "HEAD"], text=True, timeout=10).strip()
except Exception:
  head_sha = "inconnu"

lines = [
    "# Audit Régression & Cohérence Dépôt — DeLegal Sport",
    f"- Généré (UTC) : {datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')}",
    f"- Git `HEAD` : `{head_sha}`",
    f"- `config/thresholds.json` : `{_read_json_summary(thresholds_p)}`",
    f"- `data/case_studies/cases_billing_sim.json` : `{_read_json_summary(billing_p)}`",
    f"- `web_delegal/public/data/delegal_sport_latest.json` : `{_read_json_summary(latest_json_p)}`",
    f"- `web_delegal/pages/sport/index.html` présent : `{sport_html_p.exists()}` (inclut `../../src/sport_ui.js` : `{'../../src/sport_ui.js' in html_txt}`)",
    f"- `web_delegal/src/sport_ui.js` présent : `{sport_ui_p.exists()}` (inclut `renderFmMatrixBoard` : `{'renderFmMatrixBoard' in ui_txt}`, `../../public/data/delegal_sport_latest.json` : `{'../../public/data/delegal_sport_latest.json' in ui_txt}`)",
    "",
]

tmp_out = out_md.with_name(f"{out_md.name}.tmp")
tmp_out.write_text("\n".join(lines), encoding="utf-8")
tmp_out.replace(out_md)
print(f"OK: rapport d'audit régression écrit -> {out_md}")
PY_REG_AUDIT

if [ -d "$REPO_DIR/web_delegal/dist" ]; then
  mkdir -p \
    "$REPO_DIR/web_delegal/dist/pages/sport" \
    "$REPO_DIR/web_delegal/dist/src" \
    "$REPO_DIR/web_delegal/dist/public/data"
  [ -f "$REPO_DIR/web_delegal/index.html" ] && cp -f "$REPO_DIR/web_delegal/index.html" "$REPO_DIR/web_delegal/dist/index.html"
  [ -f "$REPO_DIR/web_delegal/pages/sport/index.html" ] && cp -f "$REPO_DIR/web_delegal/pages/sport/index.html" "$REPO_DIR/web_delegal/dist/pages/sport/index.html"
  [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ] && cp -f "$REPO_DIR/web_delegal/src/sport_ui.js" "$REPO_DIR/web_delegal/dist/src/sport_ui.js"
  cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
fi

if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "chore(audit): audit regression seuils cas et ui m126" >/dev/null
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
