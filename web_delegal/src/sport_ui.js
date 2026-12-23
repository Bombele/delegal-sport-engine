;(function delegalFmCore() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.__DELEGAL_FM_CORE__) return;
  window.__DELEGAL_FM_CORE__ = true;

  const LATEST_URLS = ["../../public/data/delegal_sport_latest.json", "../public/data/delegal_sport_latest.json"];
  const OPP_URLS = ["../../public/data/opponent_scouting_latest.json", "../public/data/opponent_scouting_latest.json"];

  let state = { latest: null, opp: null, busy: false };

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
    return String(v ?? "").replace(/[&<>"']/g, (c) => ({ "&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;" }[c]));
  }

  function norm(p, i, club) {
    return {
      full_name: p.full_name || p.name || p.player_id || `Joueur ${i + 1}`,
      club_id: p.club_id || club || "atletico_nacional",
      primary_position: p.primary_position || p.position || "MC",
      status: p.status || "disponible",
      minutes_14d: Number(p.minutes_14d ?? 0),
      workload_index: Number(p.workload_index ?? 70)
    };
  }


  function renderPitchXi(players) {
    const pitch = document.getElementById("fm-pitch-xi");
    if (!pitch) return;
    const rowsSpec = [
      ["AC", "MOG", "MOC", "MOD"],
      ["MC", "MDC"],
      ["DG", "DC", "DD"],
      ["GB"]
    ];
    const used = new Set();
    const pick = (pos) => {
      const idx = players.findIndex((p, i) => !used.has(i) && String(p.primary_position || "").toUpperCase() === pos);
      if (idx !== -1) { used.add(idx); return players[idx]; }
      const fallback = players.findIndex((_p, i) => !used.has(i));
      if (fallback !== -1) { used.add(fallback); return players[fallback]; }
      return null;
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
        const cond = Math.max(45, Math.min(100, Math.round(100 - (Number(p.workload_index ?? 70) - 50) * 0.6)));
        const slot = document.createElement("div");
        slot.className = "fm-slot";
        slot.innerHTML = `<span class="pos">${esc(pos)}</span><span class="name">${esc(p.full_name.split(" ").slice(-1)[0])}</span><span class="cond">${cond}%</span>`;
        rowEl.appendChild(slot);
      });
      frag.appendChild(rowEl);
    });
    pitch.replaceChildren(frag);
  }

  function renderPlayers(players, label) {
    if (!Array.isArray(players) || state.busy) return;
    state.busy = true;
    try {
      const kpiP = document.getElementById("kpi-players");
      if (kpiP) kpiP.textContent = String(players.length);

      const hdrClub = document.getElementById("fm-header-club");
      if (hdrClub && players[0]) hdrClub.textContent = String(players[0].club_id || 'Atlético Nacional').replaceAll('_', ' ').toUpperCase();
      const list = document.getElementById("list-players");
      if (list) {
        const frag = document.createDocumentFragment();
        players.slice(0, 100).forEach((p) => {
          const row = document.createElement("div");
          row.className = "player-row";
          row.innerHTML = `<strong>${esc(p.full_name)}</strong><span>${esc(p.club_id)} · ${esc(p.primary_position)}</span><span>${esc(p.status)} · ${esc(p.minutes_14d)} min · Charge ${esc(p.workload_index)}</span>`;
          frag.appendChild(row);
        });
        list.replaceChildren(frag);
        renderPitchXi(players);
        const sc = document.getElementById('fm-squad-count');
        if (sc) sc.textContent = `${players.length} joueurs`;
      }
      const st = document.getElementById("team-loader-status");
      if (st) st.textContent = `${label} · ${players.length} joueurs`;
    } finally {
      state.busy = false;
    }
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
  }


  let lastRawPlayers = [];
  let lastLabel = "Catalogue actif";
  const origRender = renderPlayers;
  renderPlayers = function renderPlayersWithSelectors(players, label) {
    if (Array.isArray(players)) {
      lastRawPlayers = players.slice();
      lastLabel = label || lastLabel;
    }
    const selApi = window.DeLegalFmSelectors;
    let rows = lastRawPlayers;
    if (selApi) {
      selApi.updateSummaryPills(lastRawPlayers);
      rows = selApi.apply(lastRawPlayers, selApi.getState());
      selApi.mount({
        onChange: () => {
          const filtered = selApi.apply(lastRawPlayers, selApi.getState());
          origRender(filtered, `${lastLabel} (filtré)`);
        }
      });
    }
    origRender(rows, rows.length !== lastRawPlayers.length ? `${lastLabel} (filtré)` : lastLabel);
  };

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
