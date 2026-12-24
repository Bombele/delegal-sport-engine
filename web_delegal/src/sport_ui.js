/* web_delegal/src/sport_ui.js
 * Rôle : Orchestrateur unique DeLegalSport Football Manager.
 * Alimenté par : public/data/delegal_sport_latest.json, public/data/opponent_scouting_latest.json, DeLegalFmSelectors.
 * Alimente : #fm-pitch-xi, #list-players, #fm-squad-count, #kpi-players, #kpi-clubs, #team-loader-status.
 */
;(function delegalFmCore() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.__DELEGAL_FM_CORE__) return;
  window.__DELEGAL_FM_CORE__ = true;

  const LATEST_URLS = ["../../public/data/delegal_sport_latest.json", "../public/data/delegal_sport_latest.json"];
  const OPP_URLS = ["../../public/data/opponent_scouting_latest.json", "../public/data/opponent_scouting_latest.json"];

  const state = { latest: null, opp: null, busy: false, rawPlayers: [], label: "Catalogue actif" };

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

  function norm(p, i, club) {
    return {
      full_name: p.full_name || p.name || p.player_id || `Joueur ${i + 1}`,
      club_id: p.club_id || club || "atletico_nacional",
      primary_position: String(p.primary_position || p.position || "MC").toUpperCase(),
      status: p.status || "disponible",
      minutes_14d: Number(p.minutes_14d ?? 0),
      workload_index: Number(p.workload_index ?? 70)
    };
  }

  function fitnessPct(workload) {
    return Math.max(45, Math.min(100, Math.round(100 - (Number(workload ?? 70) - 50) * 0.6)));
  }

  function fitClass(p) {
    const st = String(p.status || "").toLowerCase();
    const w = Number(p.workload_index ?? 70);
    if (st === "blesse" || w >= 85) return "fit-alert";
    if (st === "incertain" || w >= 75) return "fit-warn";
    return "fit-ok";
  }

  function renderPitchXi(players) {
    const pitch = document.getElementById("fm-pitch-xi");
    if (!pitch || !Array.isArray(players)) return;

    const rowsSpec = [
      ["AC", "MOG", "MOC", "MOD"],
      ["MC", "MDC"],
      ["DG", "DC", "DD"],
      ["GB"]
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
        rows.slice(0, 100).forEach((p) => {
          const row = document.createElement("div");
          row.className = "player-row";
          const pct = fitnessPct(p.workload_index);
          row.innerHTML =
            `<span class="pos-tag">${esc(p.primary_position)}</span>`
            + `<div style="min-width:0"><strong>${esc(p.full_name)}</strong>`
            + `<small>${esc(p.club_id)} · ${esc(p.status)} · ${esc(p.minutes_14d)} min · Charge ${esc(p.workload_index)}</small></div>`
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
      if (hdrClub && rows[0]) {
        hdrClub.textContent = String(rows[0].club_id || "atletico_nacional").replaceAll("_", " ").toUpperCase();
      }

      const st = document.getElementById("team-loader-status");
      if (st) st.textContent = `${label} · ${rows.length} joueurs`;

      renderPitchXi(rows);
    } finally {
      state.busy = false;
    }
  }

  function renderPlayers(players, label) {
    if (!Array.isArray(players)) return;
    state.rawPlayers = players.slice();
    state.label = label || state.label;

    const selApi = window.DeLegalFmSelectors;
    let rows = state.rawPlayers;
    if (selApi) {
      selApi.updateSummaryPills(state.rawPlayers);
      rows = selApi.apply(state.rawPlayers, selApi.getState());
      selApi.mount({
        onChange: () => {
          const filtered = selApi.apply(state.rawPlayers, selApi.getState());
          renderListOnly(filtered, `${state.label} (filtré)`);
        }
      });
    }
    renderListOnly(rows, rows.length !== state.rawPlayers.length ? `${state.label} (filtré)` : state.label);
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

    const base = ((state.latest && state.latest.players) || []).map((p, i) => norm(p, i, "atletico_nacional"));
    renderPlayers(base, "Catalogue actif");

    const btnPreset = document.getElementById("btn-apply-preset");
    const presetSel = document.getElementById("preset-scenario-select");
    if (btnPreset) {
      btnPreset.addEventListener("click", (ev) => {
        ev.stopImmediatePropagation();
        const key = (presetSel && presetSel.value) || "atletico_nacional";
        const found = teams.find((t) => (t.club_id || t.club_name) === key);
        const rows = (found && Array.isArray(found.players) && found.players.length)
          ? found.players.map((p, i) => norm(p, i, key))
          : base;
        renderPlayers(rows, `Club ${key}`);
      }, true);
    }

    if (sel) {
      sel.addEventListener("change", () => {
        if (sel.value === "active") return renderPlayers(base, "Catalogue actif");
        const found = teams.find((t) => (t.club_id || t.club_name) === sel.value);
        renderPlayers(((found && found.players) || base).map((p, i) => norm(p, i, sel.value)), `Club ${sel.value}`);
      });
    }

    const btnOpp = document.getElementById("btn-load-opponent-db");
    if (btnOpp) {
      btnOpp.addEventListener("click", async () => {
        const db = state.opp || await loadJson(OPP_URLS);
        const opps = (db && Array.isArray(db.opponents)) ? db.opponents : [];
        const merged = [];
        opps.forEach((o) => {
          const cid = o.opponent_club_id || o.opponent_name || "adversaire";
          (o.players || []).forEach((p, i) => merged.push(norm({ ...p, club_id: cid }, i, cid)));
        });
        renderPlayers(merged, `DB Adversaires (${opps.length} clubs)`);
      });
    }
  });
})();
