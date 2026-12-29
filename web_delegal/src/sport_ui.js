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

  function renderPitchXi(players) {
    const pitch = document.getElementById("fm-pitch-xi");
    if (!pitch || !Array.isArray(players)) return;

    const rowsSpec = [
      ["GB"],
      ["DG", "DC", "DD"],
      ["MC", "MDC"],
      ["AC", "MOG", "MOC", "MOD"]
    ];
    const used = new Set();
    const pick = (pos) => {
      let idx = players.findIndex((p, i) => !used.has(i) && p.primary_position === pos);
      if (idx === -1) idx = players.findIndex((_p, i) => !used.has(i));
      if (idx === -1) return null;
      used.add(idx);
      return players[idx];
    };

    const frag = document.createDocumentFragment();
    const line = document.createElement("div"); line.className = "fm-pitch-line"; frag.appendChild(line);
    const half = document.createElement("div"); half.className = "fm-pitch-half"; frag.appendChild(half);

    rowsSpec.forEach((group) => {
      const rowEl = document.createElement("div");
      rowEl.className = "fm-pitch-row";
      group.forEach((pos) => {
        const p = pick(pos);
        if (!p) return;
        const shortName = p.full_name.split(" ").filter(Boolean).slice(-1)[0] || p.full_name;
        const slot = document.createElement("div");
        slot.className = "fm-slot";
        slot.innerHTML =
          `<span class="pos">${esc(pos)}</span>`
          + `<span class="name">${esc(shortName)}</span>`
          + `<span class="cond">${fitnessPct(p.workload_index)}%</span>`;
        rowEl.appendChild(slot);
      });
      frag.appendChild(rowEl);
    });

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
