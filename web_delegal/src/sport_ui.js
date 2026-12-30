/* web_delegal/src/sport_ui.js
 * Rôle : Orchestrateur unique Multi-Workspace DeLegalSport Football Manager.
 * Routage : ?ws=<workspace_id> charge /public/workspaces/<workspace_id>.json.
 *           Sans ?ws=, charge le preset DÉMO (/public/data/delegal_sport_latest.json).
 * Alimente : #fm-header-club, #fm-pitch-xi, #list-players, #fm-squad-count, #kpi-players, #kpi-clubs, #team-loader-status.
 */
;(function delegalFmCore() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.__DELEGAL_FM_CORE__) return;
  window.__DELEGAL_FM_CORE__ = true;

  const LATEST_URLS = ["../../public/data/delegal_sport_latest.json", "../public/data/delegal_sport_latest.json"];
  const OPP_URLS = ["../../public/data/opponent_scouting_latest.json", "../public/data/opponent_scouting_latest.json"];

  const params = new URLSearchParams(window.location.search);
  const requestedWs = (params.get("ws") || "").replace(/[^a-zA-Z0-9_-]/g, "").toLowerCase();



  const ALL_POSITIONS = [
    "GB", "DG", "DC", "DD", "LG", "LD",
    "MDC", "MG", "MC", "MD",
    "MOG", "MOC", "MOD", "AG", "AC", "AD"
  ];
  let slotPosMenuIdx = -1;

  const FORMATIONS = {
    "4-4-2": [
      ["AC", "AC"],
      ["MG", "MC", "MC", "MD"],
      ["DG", "DC", "DC", "DD"],
      ["GB"]
    ],
    "4-3-3": [
      ["AG", "AC", "AD"],
      ["MC", "MDC", "MC"],
      ["DG", "DC", "DC", "DD"],
      ["GB"]
    ],
    "4-2-3-1": [
      ["AC"],
      ["MOG", "MOC", "MOD"],
      ["MDC", "MDC"],
      ["DG", "DC", "DC", "DD"],
      ["GB"]
    ],
    "4-1-2-2-1": [
      ["AC"],
      ["MOG", "MOD"],
      ["MC", "MC"],
      ["MDC"],
      ["DG", "DC", "DC", "DD"],
      ["GB"]
    ],
    "3-5-2": [
      ["AC", "AC"],
      ["LG", "MC", "MOC", "MC", "LD"],
      ["DC", "DC", "DC"],
      ["GB"]
    ]
  };
  let activeFormation = "4-4-2";
  let lineupSlots = [];
  let selectedSlotIdx = -1;

  const state = {
    workspaceId: requestedWs || "demo",
    workspaceMode: requestedWs ? "production" : "demo",
    clubName: requestedWs ? requestedWs.replaceAll("_", " ").toUpperCase() : "MODE DÉMO",
    latest: null,
    opp: null,
    busy: false,
    rawPlayers: [],
    workspacePlayers: [],
    workspaceLabel: "",
    label: "Initialisation"
  };

  async function loadJson(urls) {
    for (const u of urls) {
      try {
        const r = await fetch(u, { cache: "no-store" });
        if (r.ok) return await r.json();
      } catch (_e) {}
    }
    return null;
  }

  function esc(v) {
    return String(v ?? "").replace(/[&<>"']/g, (c) => ({
      "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    }[c]));
  }

  function norm(p, i, club, sourceScope) {
    return {
      player_id: p.player_id || p.id || `p_${i + 1}`,
      full_name: p.full_name || p.name || p.player_id || `Joueur ${i + 1}`,
      club_id: p.club_id || club || state.workspaceId,
      primary_position: String(p.primary_position || p.position || "MC").toUpperCase(),
      status: String(p.status || "disponible").toLowerCase(),
      minutes_14d: Number(p.minutes_14d ?? 0),
      workload_index: Number(p.workload_index ?? 70),
      source_scope: sourceScope || state.workspaceId
    };
  }

  function fitnessPct(workload) {
    return Math.max(45, Math.min(100, Math.round(100 - (Number(workload ?? 70) - 50) * 0.6)));
  }

  function fitClass(p) {
    const w = Number(p.workload_index ?? 70);
    if (p.status === "blesse" || w >= 85) return "fit-alert";
    if (p.status === "incertain" || w >= 75) return "fit-warn";
    return "fit-ok";
  }

  function ensureFormationSelect() {
    const pitch = document.getElementById("fm-pitch-xi");
    if (!pitch || !pitch.parentElement || document.getElementById("fm-tactic-bar")) return;
    const bar = document.createElement("div");
    bar.id = "fm-tactic-bar";
    bar.style.cssText = "display:flex;flex-wrap:wrap;gap:6px;align-items:center;justify-content:space-between;margin-bottom:8px;font-size:.78rem;color:#cbd5e1";
    const lbl = document.createElement("span");
    lbl.textContent = "Stratégie (clic 2 cases pour permuter)";
    const sel = document.createElement("select");
    sel.id = "fm-tactic-select";
    sel.style.cssText = "background:#070d19;color:#f8fafc;border:1px solid #2b456e;border-radius:6px;padding:4px 8px";
    Object.keys(FORMATIONS).forEach((code) => {
      const opt = document.createElement("option");
      opt.value = code;
      opt.textContent = code;
      if (code === activeFormation) opt.selected = true;
      sel.appendChild(opt);
    });
    sel.addEventListener("change", () => {
      activeFormation = FORMATIONS[sel.value] ? sel.value : "4-4-2";
      selectedSlotIdx = -1;
      buildLineupSlots(state.rawPlayers);
      renderPitchXi(state.rawPlayers);
    });
    bar.append(lbl, sel);
    pitch.parentElement.insertBefore(bar, pitch);
  }

  function buildLineupSlots(players) {
    const rows = FORMATIONS[activeFormation] || FORMATIONS["4-4-2"];
    const pool = Array.isArray(players) ? players.slice() : [];
    const used = new Set();
    const slots = [];
    rows.forEach((group) => {
      group.forEach((targetPos) => {
        let idx = pool.findIndex((p, i) => !used.has(i) && p.primary_position === targetPos);
        if (idx === -1) idx = pool.findIndex((_p, i) => !used.has(i));
        const player = idx !== -1 ? (used.add(idx), pool[idx]) : null;
        slots.push({ slotPos: targetPos, player });
      });
    });
    lineupSlots = slots.slice(0, 11);
  }

  function moveOrSwapSlots(idxA, idxB) {
    if (idxA === idxB || !lineupSlots[idxA] || !lineupSlots[idxB]) return;
    const slotA = lineupSlots[idxA];
    const slotB = lineupSlots[idxB];
    const playerA = slotA.player;
    const playerB = slotB.player;

    if (!playerB) {
      // Déplacement vers une case libre : libère l'origine, affecte la cible avec son poste
      slotB.player = playerA;
      slotA.player = null;
      if (slotB.player) slotB.player.active_position = slotB.slotPos;
      return;
    }

    slotA.player = playerB;
    slotB.player = playerA;
    if (slotA.player) slotA.player.active_position = slotA.slotPos;
    if (slotB.player) slotB.player.active_position = slotB.slotPos;
  }

  function setSlotPosition(slotIdx, nextPos) {
    if (!lineupSlots[slotIdx] || !ALL_POSITIONS.includes(nextPos)) return;
    lineupSlots[slotIdx].slotPos = nextPos;
    if (lineupSlots[slotIdx].player) {
      lineupSlots[slotIdx].player.active_position = nextPos;
    }
  }

  function renderPitchXi(players) {
    const pitch = document.getElementById("fm-pitch-xi");
    if (!pitch || !Array.isArray(players)) return;
    ensureFormationSelect();
    if (!lineupSlots.length) buildLineupSlots(players);

    const rowsSpec = FORMATIONS[activeFormation] || FORMATIONS["4-4-2"];
    const frag = document.createDocumentFragment();
    const line = document.createElement("div"); line.className = "fm-pitch-line"; frag.appendChild(line);
    const half = document.createElement("div"); half.className = "fm-pitch-half"; frag.appendChild(half);

    let cursor = 0;
    rowsSpec.forEach((group) => {
      const rowEl = document.createElement("div");
      rowEl.className = "fm-pitch-row";
      group.forEach((targetPos) => {
        const slotIdx = cursor++;
        const entry = lineupSlots[slotIdx] || { slotPos: targetPos, player: null };
        entry.slotPos = targetPos;
        const p = entry.player;
        const shortName = p ? (p.full_name.split(" ").filter(Boolean).slice(-1)[0] || p.full_name) : "Libre";
        const pct = p ? fitnessPct(p.workload_index) : 0;
        const slot = document.createElement("button");
        slot.type = "button";
        slot.className = "fm-slot";
        slot.dataset.slotIdx = String(slotIdx);
        slot.draggable = true;
        if (slotIdx === selectedSlotIdx) {
          slot.style.outline = "2px solid #38bdf8";
        }
        slot.innerHTML =
          `<span class="pos">${esc(targetPos)}</span>`
          + `<span class="name">${esc(shortName)}</span>`
          + `<span class="cond">${p ? pct + "%" : "--"}</span>`;

        slot.addEventListener("click", () => {
          if (selectedSlotIdx === -1) {
            selectedSlotIdx = slotIdx;
            renderPitchXi(state.rawPlayers);
            return;
          }
          moveOrSwapSlots(selectedSlotIdx, slotIdx);
          const st = document.getElementById("team-loader-status");
          if (st) st.textContent = `${activeFormation} · Affectation -> ${targetPos}`;
          selectedSlotIdx = -1;
          renderPitchXi(state.rawPlayers);
        });

        slot.addEventListener("dragstart", (e) => {
          e.dataTransfer && e.dataTransfer.setData("text/plain", String(slotIdx));
        });
        slot.addEventListener("dragover", (e) => e.preventDefault());
        slot.addEventListener("drop", (e) => {
          e.preventDefault();
          const fromIdx = Number(e.dataTransfer && e.dataTransfer.getData("text/plain"));
          if (!Number.isNaN(fromIdx)) {
            moveOrSwapSlots(fromIdx, slotIdx);
            selectedSlotIdx = -1;
            const st = document.getElementById("team-loader-status");
            if (st) st.textContent = `${activeFormation} · Déplacé en ${targetPos}`;
            renderPitchXi(state.rawPlayers);
          }
        });

        rowEl.appendChild(slot);
      });
      frag.appendChild(rowEl);
    });

    let posBar = document.getElementById("fm-slot-pos-bar");
    if (!posBar && pitch.parentElement) {
      posBar = document.createElement("div");
      posBar.id = "fm-slot-pos-bar";
      posBar.style.cssText = "display:flex;flex-wrap:wrap;gap:6px;align-items:center;margin-top:8px;font-size:.76rem;color:#cbd5e1";
      const lbl = document.createElement("span");
      lbl.textContent = "Poste de la case active :";
      const sel = document.createElement("select");
      sel.id = "fm-slot-pos-select";
      sel.style.cssText = "background:#070d19;color:#f8fafc;border:1px solid #2b456e;border-radius:6px;padding:4px 8px";
      ALL_POSITIONS.forEach((code) => {
        const opt = document.createElement("option");
        opt.value = code;
        opt.textContent = code;
        sel.appendChild(opt);
      });
      sel.addEventListener("change", () => {
        const idx = selectedSlotIdx >= 0 ? selectedSlotIdx : 0;
        setSlotPosition(idx, sel.value);
        const st = document.getElementById("team-loader-status");
        if (st) st.textContent = `${activeFormation} · Case #${idx + 1} -> ${sel.value}`;
        renderPitchXi(state.rawPlayers);
      });
      const btnClear = document.createElement("button");
      btnClear.type = "button";
      btnClear.id = "fm-slot-clear-btn";
      btnClear.textContent = "Libérer case";
      btnClear.style.cssText = "background:#1e293b;border:1px solid #475569;color:#e2e8f0;border-radius:6px;padding:4px 8px;cursor:pointer";
      btnClear.addEventListener("click", () => {
        const idx = selectedSlotIdx >= 0 ? selectedSlotIdx : 0;
        if (lineupSlots[idx]) {
          lineupSlots[idx].player = null;
          const st = document.getElementById("team-loader-status");
          if (st) st.textContent = `${activeFormation} · Case ${lineupSlots[idx].slotPos} libérée`;
          renderPitchXi(state.rawPlayers);
        }
      });
      posBar.append(lbl, sel, btnClear);
      pitch.parentElement.appendChild(posBar);
    }
    const selPos = document.getElementById("fm-slot-pos-select");
    if (selPos && lineupSlots[selectedSlotIdx >= 0 ? selectedSlotIdx : 0]) {
      selPos.value = lineupSlots[selectedSlotIdx >= 0 ? selectedSlotIdx : 0].slotPos;
    }
    pitch.replaceChildren(frag);
  }

  function renderListOnly(rows, label) {
    if (state.busy) return;
    state.busy = true;
    try {
      const list = document.getElementById("list-players");
      if (list) {
        const frag = document.createDocumentFragment();
        rows.slice(0, 120).forEach((p) => {
          const row = document.createElement("div");
          row.className = "player-row";
          const pct = fitnessPct(p.workload_index);
          row.innerHTML =
            `<span class="pos-tag">${esc(p.primary_position)}</span>`
            + `<div class="player-meta"><strong>${esc(p.full_name)}</strong>`
            + `<small>${esc(p.status)} · ${esc(p.minutes_14d)} min · Charge ${esc(p.workload_index)}</small></div>`
            + `<span class="fit-pill ${fitClass(p)}">${pct}%</span>`;
          frag.appendChild(row);
        });
        list.replaceChildren(frag);
      }

      const kpiP = document.getElementById("kpi-players");
      if (kpiP) kpiP.textContent = String(rows.length);

      const sc = document.getElementById("fm-squad-count");
      if (sc) sc.textContent = `${rows.length} joueurs`;

      const hdrClub = document.getElementById("fm-header-club");
      if (hdrClub) {
        const badge = state.workspaceMode === "production" ? "WORKSPACE" : "DÉMO";
        hdrClub.textContent = `${state.clubName} [${badge}]`;
      }

      const st = document.getElementById("team-loader-status");
      if (st) st.textContent = `${label} · ${rows.length} joueurs`;

      // Source unique des feux Vert/Orange/Rouge : déléguée à fm_selectors.js
      if (window.DeLegalFmSelectors && typeof window.DeLegalFmSelectors.updateSummaryPills === "function") {
        window.DeLegalFmSelectors.updateSummaryPills(rows);
      }

      renderPitchXi(rows);
    } finally {
      state.busy = false;
    }
  }

  function renderPlayers(players, label) {
    if (!Array.isArray(players)) return;
    state.rawPlayers = players.slice();
    state.label = label || state.label;
    if (!state.workspacePlayers.length && String(label || "").indexOf("[DB ->") === -1) {
      state.workspacePlayers = state.rawPlayers.slice();
      state.workspaceLabel = state.label;
    }

    const selApi = window.DeLegalFmSelectors;
    let rows = state.rawPlayers;
    if (selApi) {
      selApi.mount({
        onChange: () => {
          const filtered = selApi.apply(state.rawPlayers, selApi.getState());
          renderListOnly(filtered, `${state.label} (filtré)`);
        }
      });
      rows = selApi.apply(state.rawPlayers, selApi.getState());
    }
    renderListOnly(rows, rows.length !== state.rawPlayers.length ? `${state.label} (filtré)` : state.label);
  }

  function parseCsv(text) {
    const lines = text.split(/\r?\n/).filter((l) => l.trim().length > 0);
    if (lines.length < 2) return [];
    const headers = lines[0].split(",").map((h) => h.trim());
    return lines.slice(1).map((line, i) => {
      const cols = line.split(",").map((c) => c.trim());
      const row = {};
      headers.forEach((h, idx) => { row[h] = cols[idx] || ""; });
      return norm(row, i, state.workspaceId, `local_csv:${state.workspaceId}`);
    });
  }

  function bindTabs() {
    const btns = Array.from(document.querySelectorAll("[data-tab-btn]"));
    const panels = Array.from(document.querySelectorAll("[data-tab-panel]"));
    btns.forEach((b) => {
      b.addEventListener("click", () => {
        const key = b.getAttribute("data-tab-btn");
        btns.forEach((x) => x.classList.toggle("active", x === b));
        panels.forEach((p) => p.classList.toggle("active", p.getAttribute("data-tab-panel") === key));
      });
    });

    const autoXi = document.getElementById("fm-btn-auto-xi");
    if (autoXi) {
      autoXi.addEventListener("click", () => {
        const sorted = state.rawPlayers.slice().sort((a, b) => a.workload_index - b.workload_index);
        renderPitchXi(sorted);
        const st = document.getElementById("team-loader-status");
        if (st) st.textContent = `Auto 11 forme · ${state.rawPlayers.length} joueurs`;
      });
    }
  }

  document.addEventListener("DOMContentLoaded", async () => {
    bindTabs();

    if (window.DeLegalFmConnectors && typeof window.DeLegalFmConnectors.mount === "function") {
      window.DeLegalFmConnectors.mount({
        getWorkspaceId: () => state.workspaceId,
        onLoadSquad: (rows, label) => {
          renderPlayers(rows, label);
        },
        onResetWorkspace: () => {
          if (state.workspacePlayers.length) {
            renderPlayers(state.workspacePlayers, state.workspaceLabel || `Workspace ${state.clubName}`);
          }
        }
      });
    }


    if (requestedWs) {
      const wsUrls = [
        `../../public/workspaces/${requestedWs}.json`,
        `../public/workspaces/${requestedWs}.json`
      ];
      const wsData = await loadJson(wsUrls);
      if (wsData && Array.isArray(wsData.players)) {
        state.workspaceMode = "production";
        state.clubName = (wsData.meta && wsData.meta.club_name) || state.clubName;
        const kpiC = document.getElementById("kpi-clubs");
        if (kpiC) kpiC.textContent = "1";
        renderPlayers(
          wsData.players.map((p, i) => norm(p, i, requestedWs, `workspace:${requestedWs}`)),
          `Workspace ${state.clubName}`
        );
      } else {
        const st = document.getElementById("team-loader-status");
        if (st) st.textContent = `Workspace introuvable (${requestedWs}) — repli Mode Démo`;
      }
    }

    if (state.rawPlayers.length === 0) {
      state.latest = await loadJson(LATEST_URLS);
      state.opp = await loadJson(OPP_URLS);
      const teams = (state.latest && Array.isArray(state.latest.available_teams)) ? state.latest.available_teams : [];
      const kpiC = document.getElementById("kpi-clubs");
      if (kpiC) kpiC.textContent = String(teams.length || 4);

      const sel = document.getElementById("team-catalog-select");
      if (sel && teams.length) {
        teams.forEach((t) => {
          const opt = document.createElement("option");
          opt.value = t.club_id || t.club_name;
          opt.textContent = `${t.club_name || t.club_id} (${t.players_count || (t.players || []).length})`;
          sel.appendChild(opt);
        });
      }

      const base = ((state.latest && state.latest.players) || []).map((p, i) => norm(p, i, "atletico_nacional", "demo"));
      state.clubName = "Atletico Nacional";
      state.workspaceMode = "demo";
      renderPlayers(base, "Mode Démo");

      const btnPreset = document.getElementById("btn-apply-preset");
      const presetSel = document.getElementById("preset-scenario-select");
      if (btnPreset) {
        btnPreset.addEventListener("click", (ev) => {
          ev.stopImmediatePropagation();
          const key = (presetSel && presetSel.value) || "atletico_nacional";
          if (key === "tempo_overijse") {
            window.location.search = "?ws=tempo_overijse";
            return;
          }
          const found = teams.find((t) => (t.club_id || t.club_name) === key);
          const rows = (found && Array.isArray(found.players) && found.players.length)
            ? found.players.map((p, i) => norm(p, i, key, "demo"))
            : base;
          state.clubName = key.replaceAll("_", " ");
          renderPlayers(rows, `Démo ${state.clubName}`);
        }, true);
      }

      if (sel) {
        sel.addEventListener("change", () => {
          if (sel.value === "active") return renderPlayers(base, "Mode Démo");
          const found = teams.find((t) => (t.club_id || t.club_name) === sel.value);
          state.clubName = sel.value.replaceAll("_", " ");
          renderPlayers(((found && found.players) || base).map((p, i) => norm(p, i, sel.value, "demo")), `Démo ${state.clubName}`);
        });
      }
    }

    const btnOpp = document.getElementById("btn-load-opponent-db");
    if (btnOpp) {
      btnOpp.addEventListener("click", async () => {
        const db = state.opp || await loadJson(OPP_URLS);
        const opps = (db && Array.isArray(db.opponents)) ? db.opponents : [];
        const merged = [];
        opps.forEach((o) => {
          const cid = o.opponent_club_id || o.opponent_name || "adversaire";
          (o.players || []).forEach((p, i) => merged.push(norm({ ...p, club_id: cid }, i, cid, `opponent_db:${state.workspaceId}`)));
        });
        if (merged.length > 0) renderPlayers(merged, `DB Adversaires (${opps.length} clubs)`);
      });
    }

    const fileInp = document.getElementById("team-file-input");
    if (fileInp) {
      fileInp.addEventListener("change", async (ev) => {
        const f = ev.target && ev.target.files && ev.target.files[0];
        if (!f) return;
        const txt = await f.text();
        if (f.name.toLowerCase().endsWith(".json")) {
          const obj = JSON.parse(txt);
          const arr = Array.isArray(obj) ? obj : (obj.players || []);
          const importName = (obj.meta && obj.meta.club_name) || f.name.replace(/\.json$/i, "");
          renderPlayers(
            arr.map((p, i) => norm(p, i, state.workspaceId, `local_json:${state.workspaceId}`)),
            `Import JSON (${importName} → ${state.workspaceId})`
          );
        } else {
          renderPlayers(parseCsv(txt), `Import CSV (${f.name} → ${state.workspaceId})`);
        }
      });
    }
  });
})();
