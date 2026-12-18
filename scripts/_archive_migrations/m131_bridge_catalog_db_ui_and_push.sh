#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : players_catalog.csv (29 joueurs) n'alimente pas l'UI et absence de chargement multi-équipes/DB
# Solution : pont CSV+SQLite -> delegal_sport_latest.json + sélecteur équipe/DB UI + synchro dist + push borné

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="https://github.com/Bombele/delegal-sport-engine.git"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=30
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

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$REPO_DIR" <<'PY_BRIDGE'
import csv
import json
from pathlib import Path
import sqlite3
import sys

repo = Path(sys.argv[1]).resolve()
csv_players = repo / "data" / "catalog" / "players_catalog.csv"
db_path = repo / "data" / "catalog" / "delegal_sport.db"
latest_json = repo / "web_delegal" / "public" / "data" / "delegal_sport_latest.json"
opp_json = repo / "web_delegal" / "public" / "data" / "opponent_scouting_latest.json"

payload = {}
if latest_json.exists():
  try:
    payload = json.loads(latest_json.read_text(encoding="utf-8"))
  except Exception:
    payload = {}
if not isinstance(payload, dict):
  payload = {}

players_out = []
if csv_players.exists() and csv_players.stat().st_size > 0:
  with csv_players.open("r", encoding="utf-8-sig", newline="") as fh:
    for row in csv.DictReader(fh):
      name = (row.get("full_name") or "").strip()
      if not name:
        continue
      try:
        mins = float(row.get("minutes_14d") or 0)
      except ValueError:
        mins = 0.0
      try:
        wl = float(row.get("workload_index") or 70.0)
      except ValueError:
        wl = 70.0
      players_out.append({
          "player_id": (row.get("player_id") or name).strip(),
          "club_id": (row.get("club_id") or "atletico_nacional").strip(),
          "full_name": name,
          "primary_position": (row.get("primary_position") or "MC").strip(),
          "status": (row.get("status") or "disponible").strip(),
          "minutes_14d": mins,
          "workload_index": wl,
          "source": (row.get("source") or "players_catalog_csv").strip(),
      })

opponents_payload = []
if db_path.exists():
  conn = sqlite3.connect(str(db_path), timeout=5.0)
  clubs = conn.execute("SELECT club_id, club_name, country, source FROM clubs ORDER BY club_name ASC").fetchall()
  for cid, cname, country, src in clubs:
    prows = conn.execute(
        "SELECT player_id, full_name, primary_position, status, minutes_14d, workload_index, source FROM players WHERE club_id = ?",
        (cid,),
    ).fetchall()
    opponents_payload.append({
        "club_id": cid,
        "club_name": cname,
        "country": country,
        "source": src,
        "players_count": len(prows),
        "players": [
            {
                "player_id": r[0], "full_name": r[1], "primary_position": r[2],
                "status": r[3], "minutes_14d": r[4], "workload_index": r[5], "source": r[6],
            }
            for r in prows[:200]
        ],
    })
  conn.close()

if players_out:
  payload["players"] = players_out
payload["club_id"] = payload.get("club_id") or "atletico_nacional"
payload["data_source"] = "players_catalog_csv+sqlite_wal"
payload["available_teams"] = opponents_payload

tmp = latest_json.with_name(f"{latest_json.name}.tmp")
tmp.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
tmp.replace(latest_json)

if opp_json.exists():
  opp_obj = json.loads(opp_json.read_text(encoding="utf-8"))
  if isinstance(opp_obj, dict):
    opp_obj["teams_catalog"] = opponents_payload
    otmp = opp_json.with_name(f"{opp_json.name}.tmp")
    otmp.write_text(json.dumps(opp_obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    otmp.replace(opp_json)

print(f"OK: pont CSV/SQLite -> players={len(players_out)}, teams={len(opponents_payload)}")
PY_BRIDGE

# Injection non destructive du sélecteur équipe/DB et import CSV/JSON dans pages/sport/index.html
SPORT_HTML="$REPO_DIR/web_delegal/pages/sport/index.html"
if [ -f "$SPORT_HTML" ] && ! grep -q "team-db-loader-bar" "$SPORT_HTML"; then
  run_with_timeout "$MAX_CHECK_SECONDS" python3 - "$SPORT_HTML" <<'PY_PATCH_HTML'
from pathlib import Path
import sys

p = Path(sys.argv[1]).resolve()
txt = p.read_text(encoding="utf-8")
bar = """    <section id="team-db-loader-bar" class="banner" aria-label="Chargement base équipe et adversaires">
      <div style="display:flex;flex-wrap:wrap;gap:8px;align-items:center;">
        <strong>Base équipe / DB :</strong>
        <select id="team-catalog-select"><option value="active">Effectif actif (CSV/JSON)</option></select>
        <button type="button" class="secondary" id="btn-load-opponent-db">Charger DB Adversaires</button>
        <label style="flex-direction:row;align-items:center;gap:6px;">
          <span>Import CSV/JSON équipe :</span>
          <input type="file" id="team-file-input" accept=".csv,.json,application/json,text/csv" />
        </label>
      </div>
      <span id="team-loader-status" class="item-note">Prêt</span>
    </section>
"""
marker = '<section class="kpis"'
if marker in txt:
  txt = txt.replace(marker, bar + "    " + marker, 1)
  tmp = p.with_name(f"{p.name}.tmp")
  tmp.write_text(txt, encoding="utf-8")
  tmp.replace(p)
  print("OK: barre multi-équipes/DB ajoutée à pages/sport/index.html")
PY_PATCH_HTML
fi

# Ajout du contrôleur multi-équipes / DB dans web_delegal/src/sport_ui.js
SPORT_JS="$REPO_DIR/web_delegal/src/sport_ui.js"
if [ -f "$SPORT_JS" ] && ! grep -q "delegalInitTeamDbBridge" "$SPORT_JS"; then
  cat <<'EOF_UI_BRIDGE' >> "$SPORT_JS.tmp"

(function delegalInitTeamDbBridge() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  function setStatus(msg) {
    const el = document.getElementById("team-loader-status");
    if (el) el.textContent = msg;
  }
  async function fetchJsonTry(paths) {
    for (const u of paths) {
      try {
        const r = await fetch(u, { cache: "no-store" });
        if (r.ok) return await r.json();
      } catch (_e) {}
    }
    return null;
  }
  function parseCsvText(text) {
    const lines = text.split(/\r?\n/).filter((l) => l.trim().length > 0);
    if (lines.length < 2) return [];
    const headers = lines[0].split(",").map((h) => h.trim());
    return lines.slice(1).map((line, i) => {
      const cols = line.split(",").map((c) => c.trim());
      const row = {};
      headers.forEach((h, idx) => { row[h] = cols[idx] || ""; });
      return {
        player_id: row.player_id || `csv_${i + 1}`,
        club_id: row.club_id || "imported_team",
        full_name: row.full_name || row.name || `Joueur ${i + 1}`,
        primary_position: row.primary_position || row.position || "MC",
        status: row.status || "disponible",
        minutes_14d: Number(row.minutes_14d || 0),
        workload_index: Number(row.workload_index || 70),
        source: "local_csv_import",
      };
    });
  }
  window.addEventListener("DOMContentLoaded", async () => {
    const sel = document.getElementById("team-catalog-select");
    const btnDb = document.getElementById("btn-load-opponent-db");
    const fileInp = document.getElementById("team-file-input");
    const latest = await fetchJsonTry(["../../public/data/delegal_sport_latest.json", "./public/data/delegal_sport_latest.json"]);
    const opp = await fetchJsonTry(["../../public/data/opponent_scouting_latest.json", "./public/data/opponent_scouting_latest.json"]);
    const teams = (latest && Array.isArray(latest.available_teams) && latest.available_teams.length)
      ? latest.available_teams
      : (opp && Array.isArray(opp.teams_catalog) ? opp.teams_catalog : []);
    if (sel && teams.length) {
      teams.forEach((t) => {
        const opt = document.createElement("option");
        opt.value = t.club_id || t.club_name;
        opt.textContent = `${t.club_name || t.club_id} (${t.players_count || 0})`;
        sel.appendChild(opt);
      });
    }
    if (latest && Array.isArray(latest.players)) {
      const kpiP = document.getElementById("kpi-players");
      if (kpiP && Number(kpiP.textContent || "0") < latest.players.length) {
        kpiP.textContent = String(latest.players.length);
      }
      setStatus(`Catalogue chargé: ${latest.players.length} joueurs`);
    }
    if (btnDb) {
      btnDb.addEventListener("click", async () => {
        const data = await fetchJsonTry(["../../public/data/opponent_scouting_latest.json", "./public/data/opponent_scouting_latest.json"]);
        if (!data) { setStatus("DB adversaires indisponible"); return; }
        const count = (data.totals && data.totals.players) || 0;
        setStatus(`DB adversaires: ${count} joueurs, ${(data.opponents || []).length} matchs`);
      });
    }
    if (fileInp) {
      fileInp.addEventListener("change", async (ev) => {
        const f = ev.target && ev.target.files && ev.target.files[0];
        if (!f) return;
        const txt = await f.text();
        if (f.name.toLowerCase().endsWith(".json")) {
          const obj = JSON.parse(txt);
          const n = Array.isArray(obj.players) ? obj.players.length : 0;
          setStatus(`JSON chargé (${f.name}): ${n} joueurs`);
        } else {
          const rows = parseCsvText(txt);
          setStatus(`CSV chargé (${f.name}): ${rows.length} joueurs`);
        }
      });
    }
  });
})();
EOF_UI_BRIDGE
  cat "$SPORT_JS" "$SPORT_JS.tmp" > "$SPORT_JS.merged"
  mv "$SPORT_JS.merged" "$SPORT_JS"
  rm -f "$SPORT_JS.tmp"
  log_info "Contrôleur multi-équipes/DB ajouté à web_delegal/src/sport_ui.js"
fi

# Synchronisation web_delegal/ -> web_delegal/dist/
if [ -d "$REPO_DIR/web_delegal/dist" ]; then
  mkdir -p \
    "$REPO_DIR/web_delegal/dist/pages/sport" \
    "$REPO_DIR/web_delegal/dist/src" \
    "$REPO_DIR/web_delegal/dist/public/data"
  [ -f "$REPO_DIR/web_delegal/index.html" ] && cp -f "$REPO_DIR/web_delegal/index.html" "$REPO_DIR/web_delegal/dist/index.html"
  [ -f "$REPO_DIR/web_delegal/pages/sport/index.html" ] && cp -f "$REPO_DIR/web_delegal/pages/sport/index.html" "$REPO_DIR/web_delegal/dist/pages/sport/index.html"
  [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ] && cp -f "$REPO_DIR/web_delegal/src/sport_ui.js" "$REPO_DIR/web_delegal/dist/src/sport_ui.js"
  cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
  log_info "web_delegal/ et web_delegal/dist/ synchronisés."
fi

if command -v node >/dev/null 2>&1 && [ -f "$SPORT_JS" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" node --check "$SPORT_JS"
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(ui-bridge): pont csv sqlite vers payload ui et chargement multi-equipes m131" >/dev/null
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
