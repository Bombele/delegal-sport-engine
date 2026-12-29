/* web_delegal/src/fm_connectors.js
 * Rôle : Connecteur externe borné (recherche d'équipe -> normalisation contrat DeLegalSport).
 * Alimenté par : sport_ui.js (workspace actif + callback de réinjection).
 * Alimente : #fm-connector-status et callback onLoadSquad(players, label).
 * Contrainte : timeout strict (AbortController), zéro mutation directe de #list-players.
 */
;(function initDeLegalFmConnectors() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.DeLegalFmConnectors) return;

  const REQUEST_TIMEOUT_MS = 8000;
  const cache = new Map();

  function mapPos(rawPos) {
    const p = String(rawPos || "").toUpperCase();
    if (p.includes("GOAL") || p.includes("KEEPER") || p === "GK" || p === "GB") return "GB";
    if (p.includes("CENTRE-BACK") || p.includes("CENTER BACK") || p === "CB" || p === "DC") return "DC";
    if (p.includes("LEFT-BACK") || p === "LB" || p === "DG") return "DG";
    if (p.includes("RIGHT-BACK") || p === "RB" || p === "DD") return "DD";
    if (p.includes("DEFENSIVE MID") || p === "CDM" || p === "MDC") return "MDC";
    if (p.includes("ATTACKING MID") || p === "CAM" || p === "MOC") return "MOC";
    if (p.includes("LEFT WING") || p === "LW" || p === "MOG") return "MOG";
    if (p.includes("RIGHT WING") || p === "RW" || p === "MOD") return "MOD";
    if (p.includes("STRIKER") || p.includes("FORWARD") || p === "ST" || p === "CF" || p === "AC") return "AC";
    return "MC";
  }

  async function fetchJsonWithTimeout(url) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), REQUEST_TIMEOUT_MS);
    try {
      const res = await fetch(url, { signal: ctrl.signal, cache: "no-store" });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return await res.json();
    } finally {
      clearTimeout(timer);
    }
  }

  async function searchTheSportsDbSquad(teamQuery, workspaceId) {
    const q = String(teamQuery || "").trim();
    if (!q) throw new Error("Nom d'équipe requis");
    const cacheKey = q.toLowerCase();
    if (cache.has(cacheKey)) return cache.get(cacheKey);

    const searchUrl = `https://www.thesportsdb.com/api/v1/json/3/searchteams.php?t=${encodeURIComponent(q)}`;
    const teamData = await fetchJsonWithTimeout(searchUrl);
    const team = teamData && Array.isArray(teamData.teams)
      ? teamData.teams.find((t) => String(t.strSport || "").toLowerCase().includes("soccer")) || teamData.teams[0]
      : null;

    if (!team || !team.idTeam) {
      throw new Error(`Équipe introuvable : ${q}`);
    }

    const playersUrl = `https://www.thesportsdb.com/api/v1/json/3/lookup_all_players.php?id=${encodeURIComponent(team.idTeam)}`;
    const pData = await fetchJsonWithTimeout(playersUrl);
    const rawPlayers = (pData && Array.isArray(pData.player)) ? pData.player : [];

    const normalized = rawPlayers.slice(0, 45).map((p, idx) => {
      const seed = ((idx * 7) % 28) + 58;
      return {
        player_id: p.idPlayer || `ext_${idx + 1}`,
        club_id: workspaceId || "external",
        full_name: p.strPlayer || `Joueur ${idx + 1}`,
        primary_position: mapPos(p.strPosition),
        status: "disponible",
        minutes_14d: 90 + ((idx * 35) % 95),
        workload_index: Math.min(92, seed),
        source_scope: `sportsdb:${team.idTeam}`
      };
    });

    const payload = {
      teamName: team.strTeam || q,
      teamId: team.idTeam,
      players: normalized
    };
    cache.set(cacheKey, payload);
    return payload;
  }

  function mount(options) {
    if (!options || typeof options.onLoadSquad !== "function") return;
    const anchor = document.querySelector(".fm-controls-strip");
    if (!anchor || document.getElementById("fm-connector-bar")) return;

    const bar = document.createElement("div");
    bar.id = "fm-connector-bar";
    bar.style.cssText = "display:flex;flex-wrap:wrap;gap:6px;align-items:center;width:100%;padding-top:6px;border-top:1px solid #1e3252;";
    bar.innerHTML = [
      '<input type="search" id="fm-ext-team-input" placeholder="Charger n\'importe quelle équipe (ex: Ajax, Anderlecht, PSG...)" style="flex:1 1 220px;background:#070d19;color:#f8fafc;border:1px solid #2b456e;border-radius:7px;padding:6px 9px;font-size:.8rem" />',
      '<button type="button" id="fm-ext-team-btn" style="background:#0f766e;border:1px solid #2dd4bf;color:#fff;border-radius:7px;padding:6px 12px;font-size:.8rem;font-weight:700;cursor:pointer">Charger DB Sportive</button>',
      '<span id="fm-connector-status" style="font-size:.76rem;color:#94a3b8">Connecteur prêt</span>'
    ].join("");
    anchor.appendChild(bar);

    const inp = document.getElementById("fm-ext-team-input");
    const btn = document.getElementById("fm-ext-team-btn");
    const statusEl = document.getElementById("fm-connector-status");

    const run = async () => {
      const q = inp ? inp.value.trim() : "";
      if (!q) return;
      if (btn) btn.disabled = true;
      if (statusEl) statusEl.textContent = `Recherche ${q}...`;
      try {
        const wsId = typeof options.getWorkspaceId === "function" ? options.getWorkspaceId() : "workspace";
        const res = await searchTheSportsDbSquad(q, wsId);
        if (!res.players.length) {
          if (statusEl) statusEl.textContent = `Aucun joueur retourné pour ${res.teamName}`;
          return;
        }
        options.onLoadSquad(res.players, `${res.teamName} [DB -> ${wsId}]`);
        if (statusEl) statusEl.textContent = `${res.teamName} chargé (${res.players.length} joueurs, isolé en session)`;
      } catch (err) {
        if (statusEl) statusEl.textContent = `Erreur connecteur : ${err && err.message ? err.message : "timeout/CORS"}`;
      } finally {
        if (btn) btn.disabled = false;
      }
    };

    if (btn) btn.addEventListener("click", run);
    if (inp) inp.addEventListener("keydown", (e) => { if (e.key === "Enter") run(); });
  }

  window.DeLegalFmConnectors = { mount, searchTheSportsDbSquad };
})();
