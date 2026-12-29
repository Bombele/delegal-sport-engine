/* web_delegal/src/fm_connectors.js
 * Role : Connecteur externe borne (recherche d equipe -> normalisation contrat DeLegalSport).
 * Alimente par : sport_ui.js (workspace actif + callbacks onLoadSquad / onResetWorkspace).
 * Alimente : #fm-connector-bar, #fm-connector-status et callbacks (zero mutation directe de #list-players).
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
    if (p.includes("STRIKER") || p === "FORWARD" || p === "ST" || p === "CF" || p === "AC") return "AC";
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
    if (!q) throw new Error("Nom d equipe requis");
    const cacheKey = q.toLowerCase();
    const cached = cache.get(cacheKey);
    if (cached) {
      return {
        teamName: cached.teamName,
        teamId: cached.teamId,
        players: cached.players.map((p) => ({ ...p, club_id: workspaceId || "external" }))
      };
    }

    const searchUrl = `https://www.thesportsdb.com/api/v1/json/3/searchteams.php?t=${encodeURIComponent(q)}`;
    const teamData = await fetchJsonWithTimeout(searchUrl);
    const team = teamData && Array.isArray(teamData.teams)
      ? teamData.teams.find((t) => String(t.strSport || "").toLowerCase().includes("soccer")) || teamData.teams[0]
      : null;

    if (!team || !team.idTeam) {
      throw new Error(`Equipe introuvable : ${q}`);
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

    const inp = document.createElement("input");
    inp.type = "search";
    inp.id = "fm-ext-team-input";
    inp.placeholder = "Equipe externe (ex: Ajax, Anderlecht, PSG...)";
    inp.style.cssText = "flex:1 1 200px;background:#070d19;color:#f8fafc;border:1px solid #2b456e;border-radius:7px;padding:6px 9px;font-size:.8rem";

    const btn = document.createElement("button");
    btn.type = "button";
    btn.id = "fm-ext-team-btn";
    btn.textContent = "Charger DB Sportive";
    btn.style.cssText = "background:#0f766e;border:1px solid #2dd4bf;color:#fff;border-radius:7px;padding:6px 12px;font-size:.8rem;font-weight:700;cursor:pointer";

    const btnReset = document.createElement("button");
    btnReset.type = "button";
    btnReset.id = "fm-ext-reset-btn";
    btnReset.textContent = "Retour Workspace";
    btnReset.style.cssText = "background:#1e293b;border:1px solid #475569;color:#e2e8f0;border-radius:7px;padding:6px 10px;font-size:.78rem;cursor:pointer";

    const statusEl = document.createElement("span");
    statusEl.id = "fm-connector-status";
    statusEl.textContent = "Connecteur pret";
    statusEl.style.cssText = "font-size:.76rem;color:#94a3b8";

    bar.append(inp, btn, btnReset, statusEl);
    anchor.appendChild(bar);

    const run = async () => {
      const q = inp.value.trim();
      if (!q) return;
      btn.disabled = true;
      statusEl.textContent = `Recherche ${q}...`;
      try {
        const wsId = typeof options.getWorkspaceId === "function" ? options.getWorkspaceId() : "workspace";
        const res = await searchTheSportsDbSquad(q, wsId);
        if (!res.players.length) {
          statusEl.textContent = `Aucun joueur retourne pour ${res.teamName}`;
          return;
        }
        options.onLoadSquad(res.players, `${res.teamName} [DB -> ${wsId}]`);
        statusEl.textContent = `${res.teamName} charge (${res.players.length} joueurs, isole en session)`;
      } catch (err) {
        statusEl.textContent = `Erreur connecteur : ${err && err.message ? err.message : "timeout/CORS"}`;
      } finally {
        btn.disabled = false;
      }
    };

    btn.addEventListener("click", run);
    inp.addEventListener("keydown", (e) => { if (e.key === "Enter") run(); });
    btnReset.addEventListener("click", () => {
      if (typeof options.onResetWorkspace === "function") {
        options.onResetWorkspace();
        statusEl.textContent = "Effectif workspace restaure";
      }
    });
  }

  window.DeLegalFmConnectors = { mount, searchTheSportsDbSquad };
})();
