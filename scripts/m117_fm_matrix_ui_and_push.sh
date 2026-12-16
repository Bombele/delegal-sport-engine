#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : script absent dans scripts/, chemin ./public/data/ cassé depuis /pages/sport/index.html, et UI sans grille matricielle FM
# Solution : création de m117 + chemin ../../public/data/... + grille FM + Point zéro / Saisie manuelle / Vidéo + push disjoncteur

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

mkdir -p \
  "$REPO_DIR/web_delegal/src" \
  "$REPO_DIR/web_delegal/public/data"

python3 - <<'PY_PATCH_FM_MATRIX' "$REPO_DIR"
from pathlib import Path
import sys

repo_dir = Path(sys.argv[1]).resolve()
js_path = repo_dir / "web_delegal" / "src" / "sport_ui.js"
if not js_path.exists():
  sys.exit(0)

j = js_path.read_text(encoding="utf-8")

# 1. Corriger le chemin relatif depuis /pages/sport/index.html
j = j.replace(
    'fetch("./public/data/delegal_sport_latest.json"',
    'fetch("../../public/data/delegal_sport_latest.json"'
)

# 2. Remplacer/injecter le bloc FM matriciel (postes GB..AC + R1..R9, Point zéro, Saisie manuelle, Vidéo + Marqueur, Export JSON/MD)
fm_matrix_code = """
function renderFmMatrixBoard(payload) {
  const mainEl = document.querySelector("main") || document.body;
  if (!mainEl) return;

  let board = document.getElementById("fm-matrix-board");
  if (!board) {
    board = document.createElement("section");
    board.id = "fm-matrix-board";
    board.className = "item-card";
    board.style.marginBottom = "14px";
    board.style.background = "#0b1324";
    const firstSec = mainEl.querySelector("section");
    if (firstSec && firstSec.nextSibling) {
      mainEl.insertBefore(board, firstSec.nextSibling);
    } else {
      mainEl.insertBefore(board, mainEl.firstChild);
    }
  }

  const data = payload && typeof payload === "object" ? payload : {};
  const players = Array.isArray(data.players) ? data.players : [];
  const events = Array.isArray(data.events) ? data.events : [];
  const clubLabel =
      (Array.isArray(data.active_cases) &&
          data.active_cases[0] &&
          data.active_cases[0].club_name) ||
      data.club_id ||
      "Atlético Nacional S.A.";

  board.innerHTML = "";

  // En-tête style Football Manager : club + vue + actions rapides
  const topBar = document.createElement("div");
  topBar.style.display = "flex";
  topBar.style.flexWrap = "wrap";
  topBar.style.justifyContent = "space-between";
  topBar.style.alignItems = "center";
  topBar.style.gap = "8px";

  const titleEl = document.createElement("div");
  titleEl.innerHTML = `<strong>${clubLabel}</strong> <span class="item-note">· Effectif — Sélection (${players.length} joueurs · ${events.length} événements)</span>`;
  topBar.appendChild(titleEl);

  const btnGroup = document.createElement("div");
  btnGroup.style.display = "flex";
  btnGroup.style.flexWrap = "wrap";
  btnGroup.style.gap = "6px";

  const btnZero = document.createElement("button");
  btnZero.type = "button";
  btnZero.textContent = "Point zéro";
  btnZero.addEventListener("click", () => {
    applyPayload(
      {
        schema_version: "1.0.0",
        generated_at_utc: new Date().toISOString(),
        club_id: "point_zero",
        source_mode: "manual_zero",
        active_cases: [],
        players: [],
        sessions: [],
        events: [],
        gaps: [],
        candidates: []
      },
      "point_zero"
    );
    setText("action-feedback", "Point zéro activé : base remise à zéro.");
  });

  const btnManual = document.createElement("button");
  btnManual.type = "button";
  btnManual.className = "secondary";
  btnManual.textContent = "+ Saisie manuelle";

  const btnVideo = document.createElement("button");
  btnVideo.type = "button";
  btnVideo.className = "secondary";
  btnVideo.textContent = "Vidéo & Marqueur";

  const btnReload = document.createElement("button");
  btnReload.type = "button";
  btnReload.className = "secondary";
  btnReload.textContent = "Charger Atlético Nacional";
  btnReload.addEventListener("click", () => {
    loadDefaultPayload();
  });

  const btnDlJson = document.createElement("button");
  btnDlJson.type = "button";
  btnDlJson.className = "secondary";
  btnDlJson.textContent = "Export JSON";
  btnDlJson.addEventListener("click", () => {
    exportUpdatedJson();
  });

  const btnDlMd = document.createElement("button");
  btnDlMd.type = "button";
  btnDlMd.className = "secondary";
  btnDlMd.textContent = "Export MD";
  btnDlMd.addEventListener("click", () => {
    exportClubReportMarkdown();
  });

  btnGroup.appendChild(btnZero);
  btnGroup.appendChild(btnManual);
  btnGroup.appendChild(btnVideo);
  btnGroup.appendChild(btnReload);
  btnGroup.appendChild(btnDlJson);
  btnGroup.appendChild(btnDlMd);
  topBar.appendChild(btnGroup);
  board.appendChild(topBar);

  // Bandeau de postes type FM (GB, DD, DG, DC, MDC, MC, MOD, MOG, AC)
  const slots = ["GB", "DD", "DG", "DC", "MDC", "MC", "MOD", "MOG", "AC"];
  const slotRow = document.createElement("div");
  slotRow.style.display = "grid";
  slotRow.style.gridTemplateColumns = "repeat(auto-fit, minmax(72px, 1fr))";
  slotRow.style.gap = "4px";
  slotRow.style.marginTop = "8px";
  for (const s of slots) {
    const cnt = players.filter((p) => String((p && p.primary_position) || "").toUpperCase() === s).length;
    const chip = document.createElement("div");
    chip.style.background = "#0284c7";
    chip.style.color = "#ffffff";
    chip.style.padding = "4px 6px";
    chip.style.borderRadius = "6px";
    chip.style.fontSize = "0.75rem";
    chip.style.fontWeight = "700";
    chip.style.textAlign = "center";
    chip.textContent = `${s} (${cnt})`;
    slotRow.appendChild(chip);
  }
  board.appendChild(slotRow);

  // Panneau Saisie manuelle
  const manualPanel = document.createElement("div");
  manualPanel.style.display = "none";
  manualPanel.style.marginTop = "8px";
  manualPanel.style.padding = "8px";
  manualPanel.style.border = "1px solid var(--border)";
  manualPanel.style.borderRadius = "8px";
  manualPanel.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:6px;align-items:center;">
      <input id="fm-m-name" type="search" placeholder="Nom joueur (ex. Marino Hinestroza)" />
      <input id="fm-m-pos" type="search" placeholder="Poste (DC, MDC, AC)" style="width:95px;" />
      <select id="fm-m-status">
        <option value="disponible">disponible</option>
        <option value="incertain">incertain</option>
        <option value="blesse">blesse</option>
      </select>
      <button id="fm-m-add-p" type="button">Ajouter joueur</button>
      <input id="fm-m-min" type="number" min="0" max="130" value="75" style="width:70px;" />
      <input id="fm-m-ev" type="search" placeholder="Événement / clip" />
      <button id="fm-m-add-e" type="button" class="secondary">Ajouter événement</button>
    </div>
  `;
  board.appendChild(manualPanel);
  btnManual.addEventListener("click", () => {
    manualPanel.style.display = manualPanel.style.display === "none" ? "block" : "none";
  });

  manualPanel.querySelector("#fm-m-add-p").addEventListener("click", () => {
    const nEl = manualPanel.querySelector("#fm-m-name");
    const pEl = manualPanel.querySelector("#fm-m-pos");
    const sEl = manualPanel.querySelector("#fm-m-status");
    const fullName = (nEl.value || "").trim();
    if (!fullName) return;
    const next = JSON.parse(JSON.stringify(data));
    next.players = Array.isArray(next.players) ? next.players : [];
    next.players.push({
      club_id: next.club_id || "club_manuel",
      player_id: `man_${Date.now()}`,
      full_name: fullName,
      primary_position: ((pEl.value || "MC").trim() || "MC").toUpperCase(),
      status: sEl.value || "disponible",
      minutes_14d: 180,
      workload_index: 76.0,
      playstyle: "saisie_manuelle",
      weakest_criterion: "endurance_fraicheur",
      ratings: { technique: 79, tactique: 79, physique: 78, endurance_fraicheur: 76 },
      individual_training_plan: "Suivi manuel paramétré."
    });
    nEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Joueur ajouté : ${fullName}`);
  });

  manualPanel.querySelector("#fm-m-add-e").addEventListener("click", () => {
    const mEl = manualPanel.querySelector("#fm-m-min");
    const eEl = manualPanel.querySelector("#fm-m-ev");
    const cat = (eEl.value || "").trim();
    if (!cat) return;
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_manuel",
      event_id: `ev_${Date.now()}`,
      session_id: "session_manuelle",
      match_minute: Number(mEl.value || 0),
      category: cat,
      zone_tag: "axe_central",
      confidence_weight: 0.9
    });
    eEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Événement ajouté : ${cat}`);
  });

  // Panneau Vidéo & Marqueur temporel
  const videoPanel = document.createElement("div");
  videoPanel.style.display = "none";
  videoPanel.style.marginTop = "8px";
  videoPanel.style.padding = "8px";
  videoPanel.style.border = "1px solid var(--border)";
  videoPanel.style.borderRadius = "8px";
  videoPanel.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:6px;align-items:center;">
      <input id="fm-v-file" type="file" accept="video/*" />
      <input id="fm-v-start" type="number" min="0" value="0" style="width:74px;" title="Début (s)" />
      <input id="fm-v-end" type="number" min="1" value="15" style="width:74px;" title="Fin (s)" />
      <button id="fm-v-jump" type="button" class="secondary">Lire séquence</button>
      <button id="fm-v-save" type="button">Enregistrer clip</button>
    </div>
    <video id="fm-v-player" controls style="width:100%;max-height:220px;margin-top:8px;"></video>
  `;
  board.appendChild(videoPanel);
  btnVideo.addEventListener("click", () => {
    videoPanel.style.display = videoPanel.style.display === "none" ? "block" : "none";
  });

  const vFile = videoPanel.querySelector("#fm-v-file");
  const vPlayer = videoPanel.querySelector("#fm-v-player");
  vFile.addEventListener("change", () => {
    const f = vFile.files && vFile.files[0];
    if (!f) return;
    vPlayer.src = URL.createObjectURL(f);
    vPlayer.play().catch(() => {});
  });
  videoPanel.querySelector("#fm-v-jump").addEventListener("click", () => {
    const s = Math.max(0, Number(videoPanel.querySelector("#fm-v-start").value || 0));
    if (!vPlayer.src) return;
    vPlayer.currentTime = s;
    vPlayer.play().catch(() => {});
  });
  videoPanel.querySelector("#fm-v-save").addEventListener("click", () => {
    const s = Math.max(0, Number(videoPanel.querySelector("#fm-v-start").value || 0));
    const e = Math.max(s + 1, Number(videoPanel.querySelector("#fm-v-end").value || s + 15));
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_video",
      event_id: `clip_${Date.now()}`,
      session_id: "session_video",
      match_minute: Math.floor(s / 60),
      category: `clip_video [${s}s-${e}s]`,
      zone_tag: "clip_video",
      start_sec: s,
      end_sec: e,
      confidence_weight: 0.9
    });
    applyPayload(next, "video_marker");
    setText("action-feedback", `Marqueur clip enregistré [${s}s-${e}s].`);
  });

  // Grille effectif dense 2 colonnes style Football Manager
  const gridWrap = document.createElement("div");
  gridWrap.style.display = "grid";
  gridWrap.style.gridTemplateColumns = "repeat(auto-fit, minmax(280px, 1fr))";
  gridWrap.style.gap = "8px";
  gridWrap.style.marginTop = "10px";

  const makeTable = (rows) => {
    const tbl = document.createElement("table");
    tbl.style.width = "100%";
    tbl.style.borderCollapse = "collapse";
    tbl.style.fontSize = "0.78rem";
    tbl.innerHTML = `
      <thead>
        <tr style="text-align:left;border-bottom:1px solid var(--border);color:var(--muted);">
          <th style="padding:4px;">Rôle</th>
          <th style="padding:4px;">Joueur</th>
          <th style="padding:4px;">Poste</th>
          <th style="padding:4px;">Charge</th>
        </tr>
      </thead>
      <tbody></tbody>
    `;
    const tb = tbl.querySelector("tbody");
    rows.forEach((p, i) => {
      const slotCode = i < 9 ? slots[i] : `R${i - 8}`;
      const st = String((p && p.status) || "disponible");
      const dot = st === "blesse" ? "🔴" : st === "incertain" ? "🟠" : "🟢";
      const tr = document.createElement("tr");
      tr.style.borderBottom = "1px solid var(--border)";
      tr.innerHTML = `
        <td style="padding:4px;"><span style="background:#0284c7;color:#fff;padding:1px 5px;border-radius:4px;font-weight:700;">${slotCode}</span></td>
        <td style="padding:4px;">${dot} ${String((p && p.full_name) || (p && p.player_id) || "")}</td>
        <td style="padding:4px;"><strong>${String((p && p.primary_position) || "GEN")}</strong></td>
        <td style="padding:4px;">${Number((p && p.workload_index) || 0)}</td>
      `;
      tb.appendChild(tr);
    });
    return tbl;
  };

  if (!players.length) {
    const emptyNote = document.createElement("div");
    emptyNote.className = "item-note";
    emptyNote.textContent = "Aucun joueur dans l état courant (Point zéro actif ou effectif vide).";
    gridWrap.appendChild(emptyNote);
  } else {
    const half = Math.ceil(players.length / 2);
    gridWrap.appendChild(makeTable(players.slice(0, half)));
    gridWrap.appendChild(makeTable(players.slice(half, 40)));
  }

  board.appendChild(gridWrap);
}
"""

if "renderFmMatrixBoard" not in j:
  j = j.replace("function rerenderCurrentPayload() {", fm_matrix_code + "\nfunction rerenderCurrentPayload() {", 1)
  j = j.replace(
      '  syncActionSelectors(filteredGaps, filteredCandidates);\n',
      '  syncActionSelectors(filteredGaps, filteredCandidates);\n  renderFmMatrixBoard(data);\n',
      1
  )

tmp_j = js_path.with_name(f"{js_path.name}.tmp")
tmp_j.write_text(j, encoding="utf-8")
tmp_j.replace(js_path)
PY_PATCH_FM_MATRIX

if [ -f "$REPO_DIR/src/scouting/atletico_nacional_seed.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/atletico_nacional_seed.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/src/scouting/schema_validator.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/schema_validator.py" "$REPO_DIR"
fi
if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  run_with_timeout "$MAX_CHECK_SECONDS" env PYTHONPATH="$REPO_DIR" python3 \
    "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi

if command -v node >/dev/null 2>&1 && [ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ]; then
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(sport-ui): vue matricielle fm atletico nacional point zero saisie manuelle et video m117" >/dev/null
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
