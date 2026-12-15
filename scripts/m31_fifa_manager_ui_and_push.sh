#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
CF_OUT_DIR="${3:-$HOME/delegal-sport-engine/web_delegal/dist}"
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

copy_file_atomic() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "$dst")"
  local tmp_dst
  tmp_dst="$(dirname "$dst")/.$(basename "$dst").tmp.$$"
  run_with_timeout 20 cp "$src" "$tmp_dst"
  mv "$tmp_dst" "$dst"
}

if ! command -v git >/dev/null 2>&1; then
  log_err "git est requis dans Termux."
  exit 1
fi

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p \
  "$REPO_DIR/web_delegal/public/data" \
  "$REPO_DIR/web_delegal/src" \
  "$REPO_DIR/web_delegal/pages/sport"

cat <<'EOF_JS' > "$REPO_DIR/web_delegal/src/sport_ui.js.tmp"
const MAX_RENDERED_ITEMS = 100;

const FALLBACK_PAYLOAD = {
  schema_version: "1.0.0",
  generated_at_utc: "2026-12-14T00:00:00Z",
  club_id: "pilot_club",
  players: [
    {
      player_id: "p_001",
      full_name: "Lucas Martin",
      primary_position: "DC",
      status: "disponible",
      minutes_14d: 240,
      workload_index: 78.0
    },
    {
      player_id: "p_002",
      full_name: "Noah Laurent",
      primary_position: "MDC",
      status: "blesse",
      minutes_14d: 285,
      workload_index: 92.0
    }
  ],
  sessions: [
    {
      session_id: "s_01",
      session_type: "match",
      date_iso: "2026-12-10",
      opponent_or_focus: "Match Pilote",
      has_video: false,
      source_type: "staff_match_review_no_video",
      confidence_weight: 0.65
    }
  ],
  events: [
    {
      event_id: "e_01",
      session_id: "s_01",
      match_minute: 82,
      category: "but_encaisse",
      zone_tag: "axe_central",
      confidence_weight: 0.65
    }
  ],
  gaps: [
    {
      gap_id: "g_01",
      domain: "tactique",
      severity: "modere",
      title: "Fin de match (>= 75e min) à sécuriser",
      evidence_count: 3,
      confidence_score: 0.75,
      target_position: "DEF/MIL",
      training_action: "Séquences bloc bas sous fatigue.",
      recruitment_needed: false
    }
  ],
  candidates: [
    {
      candidate_id: "c_01",
      full_name: "Samir Haddad",
      position: "MDC",
      current_club_or_level: "P1 / D3 Amateur",
      fit_score: 81.5,
      status: "a_evaluer"
    }
  ]
};

function setText(id, val) {
  const el = document.getElementById(id);
  if (el) {
    el.textContent = String(val);
  }
}

function renderList(containerId, items, formatter) {
  const ul = document.getElementById(containerId);
  if (!ul) return;
  ul.innerHTML = "";
  const bounded = Array.isArray(items) ? items.slice(0, MAX_RENDERED_ITEMS) : [];
  if (bounded.length === 0) {
    const li = document.createElement("li");
    li.textContent = "Aucune donnée disponible.";
    ul.appendChild(li);
    return;
  }
  for (const item of bounded) {
    const li = document.createElement("li");
    li.textContent = formatter(item);
    ul.appendChild(li);
  }
}

function switchTab(tabName) {
  const panels = document.querySelectorAll("[data-tab-panel]");
  const buttons = document.querySelectorAll("[data-tab-btn]");
  for (const p of panels) {
    p.classList.toggle("active", p.getAttribute("data-tab-panel") === tabName);
  }
  for (const b of buttons) {
    b.classList.toggle("active", b.getAttribute("data-tab-btn") === tabName);
  }
}

function applyPayload(payload, sourceLabel) {
  const data = payload && typeof payload === "object" ? payload : FALLBACK_PAYLOAD;
  const players = Array.isArray(data.players) ? data.players : [];
  const sessions = Array.isArray(data.sessions) ? data.sessions : [];
  const events = Array.isArray(data.events) ? data.events : [];
  const gaps = Array.isArray(data.gaps) ? data.gaps : [];
  const candidates = Array.isArray(data.candidates) ? data.candidates : [];

  setText("meta-club", data.club_id || "default_club");
  setText("meta-source", sourceLabel || "payload");
  setText("kpi-players", players.length);
  setText("kpi-sessions", sessions.length);
  setText("kpi-events", events.length);
  setText("kpi-gaps", gaps.length);
  setText("kpi-candidates", candidates.length);

  renderList("list-players", players, (p) =>
    `${p.full_name || p.player_id} | ${p.primary_position || "GEN"} | État: ${p.status || "-"} | 14j: ${p.minutes_14d ?? 0} min | Charge: ${p.workload_index ?? 0}`
  );

  renderList("list-gaps", gaps, (g) =>
    `[${String(g.severity || "").toUpperCase()}] ${g.title || g.gap_id} — Poste: ${g.target_position || "GEN"} | Action: ${g.training_action || "-"}`
  );

  renderList("list-events", events, (e) =>
    `${e.match_minute || 0}' | ${e.category || "event"} | Zone: ${e.zone_tag || "-"} | Conf: ${e.confidence_weight ?? "-"}`
  );

  renderList("list-candidates", candidates, (c) =>
    `${c.full_name || c.candidate_id} (${c.position || "GEN"}) — Fit: ${c.fit_score ?? 0}/100 | Niveau: ${c.current_club_or_level || "-"} [${c.status || ""}]`
  );
}

async function loadDefaultPayload() {
  try {
    const resp = await fetch("./public/data/delegal_sport_latest.json", { cache: "no-store" });
    if (!resp.ok) {
      applyPayload(FALLBACK_PAYLOAD, "démo locale (payload non encore généré)");
      return;
    }
    const json = await resp.json();
    applyPayload(json, "./public/data/delegal_sport_latest.json");
  } catch (_err) {
    applyPayload(FALLBACK_PAYLOAD, "démo locale (hors ligne / fichier absent)");
  }
}

function bindControls() {
  const buttons = document.querySelectorAll("[data-tab-btn]");
  for (const b of buttons) {
    b.addEventListener("click", () => {
      const target = b.getAttribute("data-tab-btn");
      if (target) switchTab(target);
    });
  }

  const jsonInput = document.getElementById("json-file-input");
  if (jsonInput) {
    jsonInput.addEventListener("change", (ev) => {
      const file = ev.target.files && ev.target.files[0];
      if (!file) return;
      const reader = new FileReader();
      reader.onload = () => {
        try {
          const parsed = JSON.parse(String(reader.result || "{}"));
          applyPayload(parsed, `fichier: ${file.name}`);
        } catch (_e) {
          setText("meta-source", `JSON invalide (${file.name})`);
        }
      };
      reader.readAsText(file);
    });
  }

  const vidInput = document.getElementById("video-file-input");
  const vidPlayer = document.getElementById("video-preview");
  const vidMeta = document.getElementById("video-meta");
  if (vidInput && vidPlayer) {
    vidInput.addEventListener("change", (ev) => {
      const file = ev.target.files && ev.target.files[0];
      if (!file) return;
      const url = URL.createObjectURL(file);
      vidPlayer.src = url;
      const sizeMb = (file.size / (1024 * 1024)).toFixed(2);
      if (vidMeta) {
        vidMeta.textContent = `Vidéo chargée : ${file.name} (${sizeMb} Mo). Pour extraction pipeline complète, placez-la dans data/incoming/matches/ et lancez runner.py.`;
      }
    });
  }
}

document.addEventListener("DOMContentLoaded", () => {
  bindControls();
  switchTab("effectif");
  loadDefaultPayload();
});
EOF_JS
mv "$REPO_DIR/web_delegal/src/sport_ui.js.tmp" "$REPO_DIR/web_delegal/src/sport_ui.js"

cat <<'EOF_HTML' > "$REPO_DIR/web_delegal/pages/sport/index.html.tmp"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Delegal Sport — Manager Desk</title>
  <style>
    * { box-sizing: border-box; }
    body { font-family: system-ui, sans-serif; margin: 0; background: #0b1120; color: #f8fafc; }
    .topbar { background: linear-gradient(90deg, #0f172a, #172554); border-bottom: 1px solid #1e3a8a; padding: 12px 18px; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; }
    .brand { font-weight: 800; letter-spacing: 0.04em; color: #38bdf8; }
    .layout { max-width: 1180px; margin: 16px auto; padding: 0 14px; display: grid; grid-template-columns: 220px 1fr; gap: 14px; }
    @media (max-width: 780px) { .layout { grid-template-columns: 1fr; } }
    .sidebar { background: #111827; border: 1px solid #1f2937; border-radius: 8px; padding: 10px; display: flex; flex-direction: column; gap: 6px; height: fit-content; }
    .nav-btn { background: #1e293b; color: #e2e8f0; border: 1px solid #334155; border-radius: 6px; padding: 10px 12px; text-align: left; font-weight: 600; cursor: pointer; }
    .nav-btn.active { background: #0284c7; border-color: #38bdf8; color: #ffffff; }
    .content { display: grid; gap: 14px; }
    .kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(130px, 1fr)); gap: 10px; }
    .card { background: #111827; border: 1px solid #1f2937; border-radius: 8px; padding: 14px; }
    .kpi-label { font-size: 0.78rem; color: #94a3b8; text-transform: uppercase; }
    .kpi-val { font-size: 1.5rem; font-weight: 800; color: #38bdf8; margin-top: 4px; }
    .controls { display: flex; flex-wrap: wrap; gap: 12px; align-items: center; }
    video { width: 100%; max-height: 340px; background: #020617; border-radius: 6px; margin-top: 10px; }
    ul { padding-left: 18px; margin: 8px 0 0; }
    li { margin-bottom: 6px; font-size: 0.92rem; color: #e2e8f0; }
    [data-tab-panel] { display: none; }
    [data-tab-panel].active { display: block; }
    a { color: #38bdf8; text-decoration: none; font-size: 0.9rem; }
  </style>
</head>
<body>
  <header class="topbar">
    <div>
      <span class="brand">DELEGAL SPORT MANAGER</span> — Club: <strong id="meta-club">-</strong> | Source: <span id="meta-source">-</span>
    </div>
    <a href="../../index.html">Accueil</a>
  </header>

  <div class="layout">
    <aside class="sidebar">
      <button class="nav-btn active" data-tab-btn="effectif">Effectif & Charge</button>
      <button class="nav-btn" data-tab-btn="diagnostics">Diagnostics & Tactique</button>
      <button class="nav-btn" data-tab-btn="video">Vidéo & Moments Clés</button>
      <button class="nav-btn" data-tab-btn="recrutement">Recrutement & Cibles</button>
    </aside>

    <main class="content">
      <section class="kpis">
        <div class="card"><div class="kpi-label">Joueurs</div><div id="kpi-players" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Séances / Matchs</div><div id="kpi-sessions" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Événements</div><div id="kpi-events" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Lacunes</div><div id="kpi-gaps" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Candidats</div><div id="kpi-candidates" class="kpi-val">0</div></div>
      </section>

      <section class="card controls">
        <label>Payload JSON : <input id="json-file-input" type="file" accept=".json,application/json" /></label>
        <label>Vidéo locale : <input id="video-file-input" type="file" accept="video/*" /></label>
      </section>

      <section class="card active" data-tab-panel="effectif">
        <h3>Effectif, Disponibilité & Charge (14 jours)</h3>
        <ul id="list-players"></ul>
      </section>

      <section class="card" data-tab-panel="diagnostics">
        <h3>Diagnostics Club & Plan d'Entraînement</h3>
        <ul id="list-gaps"></ul>
      </section>

      <section class="card" data-tab-panel="video">
        <h3>Lecteur Vidéo & Événements / Moments Clés</h3>
        <div id="video-meta" style="font-size:0.88rem; color:#94a3b8;">Aucune vidéo locale chargée.</div>
        <video id="video-preview" controls playsinline></video>
        <h4 style="margin-top:14px; margin-bottom:6px;">Événements détectés / consignés</h4>
        <ul id="list-events"></ul>
      </section>

      <section class="card" data-tab-panel="recrutement">
        <h3>Profilage Recrutement & Adéquation Poste</h3>
        <ul id="list-candidates"></ul>
      </section>
    </main>
  </div>

  <script src="../../src/sport_ui.js"></script>
</body>
</html>
EOF_HTML
mv "$REPO_DIR/web_delegal/pages/sport/index.html.tmp" "$REPO_DIR/web_delegal/pages/sport/index.html"

if [ -s "$REPO_DIR/web_delegal/public/data/delegal_sport_latest.json" ]; then
  mkdir -p "$CF_OUT_DIR/pages/sport" "$CF_OUT_DIR/src" "$CF_OUT_DIR/public/data"
  copy_file_atomic "$REPO_DIR/web_delegal/index.html" "$CF_OUT_DIR/index.html"
  copy_file_atomic "$REPO_DIR/web_delegal/pages/sport/index.html" "$CF_OUT_DIR/pages/sport/index.html"
  copy_file_atomic "$REPO_DIR/web_delegal/src/sport_ui.js" "$CF_OUT_DIR/src/sport_ui.js"
  copy_file_atomic "$REPO_DIR/web_delegal/public/data/delegal_sport_latest.json" "$CF_OUT_DIR/public/data/delegal_sport_latest.json"
  if [ -f "$REPO_DIR/web_delegal/wrangler.jsonc" ]; then
    copy_file_atomic "$REPO_DIR/web_delegal/wrangler.jsonc" "$CF_OUT_DIR/wrangler.jsonc"
  fi
fi

if command -v node >/dev/null 2>&1; then
  run_with_timeout "$MAX_CHECK_SECONDS" node --check "$REPO_DIR/web_delegal/src/sport_ui.js"
  log_info "Syntaxe JS validée : web_delegal/src/sport_ui.js"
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(web_delegal): interface manager multi-onglets et maj bundle m31" >/dev/null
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
