/* web_delegal/src/fm_selectors.js
 * Rôle : Barre de filtres, recherche, tri et feux de charge style Football Manager.
 * Alimenté par : web_delegal/src/sport_ui.js (données normalisées + hook de rendu).
 * Alimente : callback de rendu unique de sport_ui.js (#list-players, #kpi-players, #team-loader-status).
 * Contrainte : zéro fetch réseau, zéro mutation directe de #list-players.
 */
;(function initDeLegalFmSelectors() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.DeLegalFmSelectors) return;

  const ALERT_WORKLOAD_THRESHOLD = 80;
  const SEARCH_DEBOUNCE_MS = 120;

  let currentState = {
    position: "ALL",
    status: "ALL",
    sort: "workload_desc",
    alertsOnly: false,
    query: ""
  };

  let debounceTimer = null;
  let bound = false;
  let onChangeCb = null;

  function normText(v) {
    return String(v ?? "")
      .toLowerCase()
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "")
      .trim();
  }

  function applyFilters(rows, state) {
    if (!Array.isArray(rows) || rows.length === 0) return [];
    const st = state || currentState;
    const q = normText(st.query);

    const filtered = rows.filter((p) => {
      if (st.position !== "ALL" && String(p.primary_position || "").toUpperCase() !== st.position) {
        return false;
      }
      if (st.status !== "ALL" && normText(p.status) !== normText(st.status)) {
        return false;
      }
      if (st.alertsOnly && Number(p.workload_index ?? 0) < ALERT_WORKLOAD_THRESHOLD) {
        return false;
      }
      if (q) {
        const hay = normText(`${p.full_name} ${p.club_id} ${p.primary_position} ${p.status}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });

    if (st.sort === "workload_desc") {
      filtered.sort((a, b) => Number(b.workload_index ?? 0) - Number(a.workload_index ?? 0));
    } else if (st.sort === "workload_asc") {
      filtered.sort((a, b) => Number(a.workload_index ?? 0) - Number(b.workload_index ?? 0));
    } else if (st.sort === "minutes_desc") {
      filtered.sort((a, b) => Number(b.minutes_14d ?? 0) - Number(a.minutes_14d ?? 0));
    } else if (st.sort === "name_asc") {
      filtered.sort((a, b) => String(a.full_name || "").localeCompare(String(b.full_name || ""), "fr"));
    }

    return filtered;
  }

  function ensureStyles() {
    if (document.getElementById("fm-selectors-style")) return;
    const style = document.createElement("style");
    style.id = "fm-selectors-style";
    style.textContent = `
      #fm-selectors-bar.fm-desk-bar{
        background:linear-gradient(135deg,#0d192e 0%,#14233d 55%,#0b1324 100%);
        border:1px solid #2b456e;
        border-left:4px solid #38bdf8;
        border-radius:12px;
        padding:12px 14px;
        margin-bottom:12px;
        box-shadow:0 10px 26px rgba(2,6,23,.45);
        display:grid;
        gap:10px;
      }
      .fm-desk-head{
        display:flex;
        flex-wrap:wrap;
        justify-content:space-between;
        align-items:center;
        gap:8px;
        font-size:.78rem;
        letter-spacing:.04em;
        text-transform:uppercase;
        color:#7dd3fc;
        font-weight:700;
      }
      .fm-desk-pills{
        display:flex;
        flex-wrap:wrap;
        gap:6px;
      }
      .fm-pill{
        background:#091120;
        border:1px solid #294063;
        color:#e2e8f0;
        border-radius:999px;
        padding:3px 10px;
        font-size:.74rem;
        text-transform:none;
        letter-spacing:0;
      }
      .fm-pill-ok{border-color:#22c55e88;color:#86efac}
      .fm-pill-warn{border-color:#f59e0b88;color:#fde68a}
      .fm-pill-alert{border-color:#ef444488;color:#fca5a5}
      .fm-desk-controls{
        display:flex;
        flex-wrap:wrap;
        gap:8px;
        align-items:center;
      }
      .fm-desk-controls select,
      .fm-desk-controls input[type="search"]{
        background:#070d19;
        color:#f8fafc;
        border:1px solid #2d466d;
        border-radius:8px;
        padding:7px 10px;
        font-size:.83rem;
        min-height:36px;
      }
      .fm-desk-controls input[type="search"]{min-width:190px;flex:1 1 180px}
      .fm-desk-check{
        display:inline-flex;
        align-items:center;
        gap:6px;
        background:#091120;
        border:1px solid #ef444466;
        color:#fecaca;
        border-radius:8px;
        padding:6px 10px;
        font-size:.8rem;
        cursor:pointer;
      }
      .fm-desk-reset{
        background:#16243d;
        border:1px solid #3b5984;
        color:#e2e8f0;
        border-radius:8px;
        padding:7px 12px;
        font-size:.82rem;
        font-weight:700;
        cursor:pointer;
      }
      .fm-desk-reset:hover{background:#1e3357}
    `;
    document.head.appendChild(style);
  }

  function ensureToolbar(anchorEl) {
    ensureStyles();
    let bar = document.getElementById("fm-selectors-bar");
    if (bar) return bar;
    if (!anchorEl || !anchorEl.parentNode) return null;

    bar = document.createElement("section");
    bar.id = "fm-selectors-bar";
    bar.className = "fm-desk-bar";
    bar.setAttribute("aria-label", "Filtres et tris effectif Football Manager");
    bar.innerHTML = [
      '<div class="fm-desk-head">',
      '  <span>Squad Hub · Filtres &amp; Disponibilité Match</span>',
      '  <div class="fm-desk-pills" id="fm-squad-summary">',
      '    <span class="fm-pill fm-pill-ok" id="fm-cnt-ok">Vert: 0</span>',
      '    <span class="fm-pill fm-pill-warn" id="fm-cnt-warn">Orange: 0</span>',
      '    <span class="fm-pill fm-pill-alert" id="fm-cnt-alert">Rouge: 0</span>',
      '  </div>',
      '</div>',
      '<div class="fm-desk-controls">',
      '  <select id="fm-flt-pos" aria-label="Filtrer par poste">',
      '    <option value="ALL">Tous postes</option>',
      '    <option value="GB">GB</option><option value="DC">DC</option><option value="DG">DG</option>',
      '    <option value="DD">DD</option><option value="MDC">MDC</option><option value="MC">MC</option>',
      '    <option value="MOC">MOC</option><option value="MOD">MOD</option><option value="MOG">MOG</option>',
      '    <option value="AC">AC</option>',
      '  </select>',
      '  <select id="fm-flt-status" aria-label="Filtrer par statut">',
      '    <option value="ALL">Tous statuts</option>',
      '    <option value="disponible">Disponible</option>',
      '    <option value="incertain">Incertain</option>',
      '    <option value="blesse">Blessé</option>',
      '  </select>',
      '  <select id="fm-flt-sort" aria-label="Trier effectif">',
      '    <option value="workload_desc">Charge décroissante</option>',
      '    <option value="workload_asc">Charge croissante</option>',
      '    <option value="minutes_desc">Minutes 14j décroissantes</option>',
      '    <option value="name_asc">Nom A–Z</option>',
      '    <option value="default">Ordre catalogue</option>',
      '  </select>',
      '  <label class="fm-desk-check">',
      `    <input type="checkbox" id="fm-flt-alerts" /> Alertes charge (≥${ALERT_WORKLOAD_THRESHOLD})`,
      '  </label>',
      '  <input type="search" id="fm-flt-query" placeholder="Rechercher joueur, poste, club..." aria-label="Recherche joueur" />',
      '  <button type="button" class="fm-desk-reset" id="fm-flt-reset">Réinitialiser</button>',
      '</div>'
    ].join("");

    anchorEl.parentNode.insertBefore(bar, anchorEl);
    return bar;
  }

  function updateSummaryPills(rows) {
    if (!Array.isArray(rows)) return;
    let ok = 0, warn = 0, alert = 0;
    rows.forEach((p) => {
      const c = Number(p.workload_index ?? 0);
      const st = normText(p.status);
      if (st === "blesse" || c >= 85) alert += 1;
      else if (st === "incertain" || c >= 75) warn += 1;
      else ok += 1;
    });
    const elOk = document.getElementById("fm-cnt-ok");
    const elWarn = document.getElementById("fm-cnt-warn");
    const elAlert = document.getElementById("fm-cnt-alert");
    if (elOk) elOk.textContent = `Vert: ${ok}`;
    if (elWarn) elWarn.textContent = `Orange: ${warn}`;
    if (elAlert) elAlert.textContent = `Rouge: ${alert}`;
  }

  function mount(options) {
    if (!options || typeof options.onChange !== "function") return;
    onChangeCb = options.onChange;
    const listAnchor = document.getElementById("fm-tactical-mount") || document.querySelector('[data-tab-panel="effectif"]');
    const bar = ensureToolbar(listAnchor);
    if (!bar || bound) return;
    bound = true;

    const elPos = document.getElementById("fm-flt-pos");
    const elStatus = document.getElementById("fm-flt-status");
    const elSort = document.getElementById("fm-flt-sort");
    const elAlerts = document.getElementById("fm-flt-alerts");
    const elQuery = document.getElementById("fm-flt-query");
    const elReset = document.getElementById("fm-flt-reset");

    if (elSort) elSort.value = currentState.sort;

    const emit = () => {
      if (typeof onChangeCb === "function") onChangeCb({ ...currentState });
    };

    if (elPos) elPos.addEventListener("change", () => { currentState.position = elPos.value; emit(); });
    if (elStatus) elStatus.addEventListener("change", () => { currentState.status = elStatus.value; emit(); });
    if (elSort) elSort.addEventListener("change", () => { currentState.sort = elSort.value; emit(); });
    if (elAlerts) elAlerts.addEventListener("change", () => { currentState.alertsOnly = elAlerts.checked; emit(); });

    if (elQuery) {
      elQuery.addEventListener("input", () => {
        if (debounceTimer) clearTimeout(debounceTimer);
        debounceTimer = setTimeout(() => {
          currentState.query = elQuery.value;
          emit();
        }, SEARCH_DEBOUNCE_MS);
      });
    }

    if (elReset) {
      elReset.addEventListener("click", () => {
        currentState = { position: "ALL", status: "ALL", sort: "workload_desc", alertsOnly: false, query: "" };
        if (elPos) elPos.value = "ALL";
        if (elStatus) elStatus.value = "ALL";
        if (elSort) elSort.value = "workload_desc";
        if (elAlerts) elAlerts.checked = false;
        if (elQuery) elQuery.value = "";
        emit();
      });
    }
  }

  window.DeLegalFmSelectors = {
    apply: applyFilters,
    mount,
    updateSummaryPills,
    getState: () => ({ ...currentState }),
    ALERT_WORKLOAD_THRESHOLD
  };
})();
