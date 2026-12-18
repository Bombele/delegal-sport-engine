#!/usr/bin/env bash
set -euo pipefail

# Point de rupture : désalignement potentiel entre web_delegal/pages/sport/index.html, web_delegal/index.html et web_delegal/dist/
# Solution : écriture atomique des pages web, régénération données Atlético Nacional, synchro dist/ et push Git borné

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
}

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p \
  "$REPO_DIR/web_delegal/pages/sport" \
  "$REPO_DIR/web_delegal/src" \
  "$REPO_DIR/web_delegal/public/data" \
  "$REPO_DIR/web_delegal/dist/pages/sport" \
  "$REPO_DIR/web_delegal/dist/src" \
  "$REPO_DIR/web_delegal/dist/public/data"

cat <<'EOF_INDEX_SPORT_HTML' > "$REPO_DIR/web_delegal/pages/sport/index.html.tmp"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>DeLegal Sport — Desk Club &amp; Scouting</title>
  <style>
    :root {
      --bg: #0b1120;
      --panel: #131c31;
      --card: #0f172a;
      --text: #f8fafc;
      --muted: #94a3b8;
      --accent: #38bdf8;
      --ok: #22c55e;
      --warn: #f59e0b;
      --alert: #ef4444;
      --border: #26344d;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: var(--bg);
      color: var(--text);
      line-height: 1.5;
    }
    header {
      padding: 14px 18px;
      border-bottom: 1px solid var(--border);
      background: #080d18;
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
      align-items: center;
      justify-content: space-between;
    }
    .brand h1 { margin: 0; font-size: 1.15rem; letter-spacing: 0.01em; }
    .brand p { margin: 2px 0 0; color: var(--muted); font-size: 0.82rem; }
    .meta-bar { display: flex; flex-wrap: wrap; gap: 8px; font-size: 0.78rem; color: var(--muted); }
    .meta-pill {
      background: var(--panel);
      border: 1px solid var(--border);
      padding: 4px 10px;
      border-radius: 999px;
    }
    main { max-width: 1180px; margin: 0 auto; padding: 16px 18px 44px; }
    .club-strip {
      background: linear-gradient(90deg, #13213c 0%, #0f172a 100%);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 12px 14px;
      margin-bottom: 14px;
      display: flex;
      flex-wrap: wrap;
      gap: 12px;
      align-items: center;
      justify-content: space-between;
    }
    .club-focus { font-size: 0.84rem; color: #cbd5e1; margin-top: 2px; }
    .preset-group { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
    .kpis {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(130px, 1fr));
      gap: 10px;
      margin-bottom: 14px;
    }
    .kpi {
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 10px 12px;
    }
    .kpi .label { font-size: 0.75rem; color: var(--muted); }
    .kpi .val { font-size: 1.25rem; font-weight: 700; margin-top: 2px; }
    .banner {
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 10px 14px;
      margin-bottom: 12px;
      font-size: 0.85rem;
      display: flex;
      flex-wrap: wrap;
      gap: 8px 16px;
      align-items: center;
      justify-content: space-between;
    }
    details.filters-drawer {
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 10px 12px;
      margin-bottom: 14px;
    }
    details.filters-drawer > summary {
      cursor: pointer;
      font-weight: 600;
      font-size: 0.88rem;
      color: var(--accent);
      list-style: none;
    }
    .controls {
      margin-top: 10px;
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
      align-items: center;
    }
    label { font-size: 0.82rem; color: #cbd5e1; display: inline-flex; flex-direction: column; gap: 4px; }
    label.checkbox-label { flex-direction: row; align-items: center; gap: 6px; padding-top: 14px; }
    select, input[type="search"], button {
      background: var(--card);
      color: var(--text);
      border: 1px solid var(--border);
      border-radius: 8px;
      padding: 7px 10px;
      font-size: 0.84rem;
    }
    button { cursor: pointer; background: #0284c7; border-color: #0284c7; font-weight: 600; }
    button:hover { filter: brightness(1.08); }
    button.secondary { background: var(--card); border-color: var(--border); font-weight: 500; }
    .tabs {
      display: flex;
      flex-wrap: wrap;
      gap: 8px;
      margin-bottom: 14px;
      padding-bottom: 4px;
    }
    .tab-btn {
      background: var(--panel);
      border: 1px solid var(--border);
      color: #cbd5e1;
      border-radius: 8px;
      padding: 8px 12px;
      font-size: 0.84rem;
    }
    .tab-btn.active {
      background: var(--accent);
      color: #06101e;
      border-color: var(--accent);
      font-weight: 700;
    }
    [data-tab-panel] { display: none; }
    [data-tab-panel].active { display: block; }
    .grid-cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(300px, 1fr)); gap: 14px; }
    .item-card {
      background: var(--card);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 14px;
      display: flex;
      flex-direction: column;
      gap: 9px;
    }
    .item-card-alert { border-color: var(--alert); box-shadow: inset 3px 0 0 var(--alert); }
    .item-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 8px; flex-wrap: wrap; }
    .item-title { font-size: 1rem; font-weight: 700; }
    .item-badges { display: flex; flex-wrap: wrap; gap: 6px; }
    .badge {
      font-size: 0.72rem;
      padding: 2px 8px;
      border-radius: 999px;
      border: 1px solid var(--border);
      background: var(--panel);
      color: #e2e8f0;
    }
    .badge-ok { border-color: var(--ok); color: #86efac; }
    .badge-warn { border-color: var(--warn); color: #fde68a; }
    .badge-alert { border-color: var(--alert); color: #fca5a5; }
    .badge-pos { border-color: var(--accent); color: #bae6fd; font-weight: 700; }
    .item-meta, .item-note { font-size: 0.82rem; color: var(--muted); }
    .fit-track { height: 7px; background: #1e293b; border-radius: 999px; overflow: hidden; }
    .fit-fill { height: 100%; }
    .fit-fill-ok { background: var(--ok); }
    .fit-fill-pos { background: var(--accent); }
    .fit-fill-warn { background: var(--warn); }
    .fit-fill-alert { background: var(--alert); }
    .actions-bar {
      margin-top: 18px;
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 12px;
      display: flex;
      flex-wrap: wrap;
      gap: 10px;
      align-items: center;
    }
    .io-box {
      margin-top: 14px;
      background: var(--panel);
      border: 1px solid var(--border);
      border-radius: 10px;
      padding: 12px;
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(260px, 1fr));
      gap: 14px;
      align-items: start;
      font-size: 0.84rem;
    }
    video { width: 100%; max-height: 220px; border-radius: 8px; background: #000; margin-top: 8px; }
    .pitch-box {
      background: linear-gradient(180deg, #0d3b24 0%, #14532d 100%);
      border: 1px solid #22c55e55;
      border-radius: 12px;
      padding: 12px;
      margin-bottom: 14px;
    }
    .pitch-head {
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      gap: 8px;
      margin-bottom: 8px;
      font-size: 0.84rem;
    }
    .pitch-svg { width: 100%; max-height: 210px; display: block; border-radius: 8px; }
  </style>
</head>
<body>
  <header>
    <div class="brand">
      <h1>DeLegal Sport — Desk Club &amp; Scouting</h1>
      <p>Charge physique, lacunes collectives, dosage &amp; recrutement</p>
    </div>
    <div class="meta-bar">
      <span class="meta-pill">Club actif : <strong id="meta-club">-</strong></span>
      <span class="meta-pill">Données : <strong id="meta-source">-</strong></span>
    </div>
  </header>

  <main>
    <section class="club-strip" aria-label="Contexte club et changement de preset">
      <div>
        <div><strong>Mission &amp; contexte :</strong> <span id="billing-simulation-summary">-</span></div>
        <div class="club-focus" id="club-focus-line">Sélectionnez un club ou chargez un fichier de données.</div>
      </div>
      <div class="preset-group">
        <label style="flex-direction:row;align-items:center;gap:6px;">
          <span>Club / Cas :</span>
          <select id="preset-scenario-select">
            <option value="atletico_nacional">Atlético Nacional (NAL)</option>
            <option value="millonarios">Millonarios FC</option>
            <option value="america_de_cali">América de Cali</option>
            <option value="rsc_anderlecht">RSC Anderlecht</option>
            <option value="overijse">Tempo Overijse (POC)</option>
            <option value="colombie">Scouting Colombie</option>
            <option value="multi">Multi-clubs</option>
          </select>
        </label>
        <button type="button" id="btn-apply-preset">Charger</button>
      </div>
    </section>

    <section class="kpis" aria-label="Indicateurs clés">
      <div class="kpi"><div class="label">Joueurs</div><div class="val" id="kpi-players">0</div></div>
      <div class="kpi"><div class="label">Séances / Matchs</div><div class="val" id="kpi-sessions">0</div></div>
      <div class="kpi"><div class="label">Événements</div><div class="val" id="kpi-events">0</div></div>
      <div class="kpi"><div class="label">Lacunes</div><div class="val" id="kpi-gaps">0</div></div>
      <div class="kpi"><div class="label">Candidats</div><div class="val" id="kpi-candidates">0</div></div>
    </section>

    <section class="banner" aria-label="Alertes charge et synthèses">
      <div>
        <strong>Charge &amp; alertes :</strong> <span id="workload-alert-count">0</span> — <span id="workload-alert-summary">-</span>
      </div>
      <div>
        <strong>Vidéo :</strong> <span id="sessions-video-count">0</span> avec / <span id="sessions-no-video-count">0</span> sans
      </div>
    </section>

    <details class="filters-drawer" open>
      <summary>Filtres, tris &amp; recherche</summary>
      <div class="controls">
        <label>Pays
          <select id="filter-country">
            <option value="ALL">Tous pays</option>
            <option value="belgique">Belgique</option>
            <option value="france">France</option>
            <option value="argentine">Argentine</option>
            <option value="afrique_du_sud">Afrique du Sud</option>
            <option value="colombie">Colombie</option>
            <option value="rdc">RDC</option>
            <option value="venezuela">Venezuela</option>
          </select>
        </label>
        <label>Club
          <select id="filter-case-club">
            <option value="ALL">Tous</option>
            <option value="atletico_nacional">Atlético Nacional (NAL)</option>
            <option value="millonarios">Millonarios FC</option>
            <option value="america_de_cali">América de Cali</option>
            <option value="rsc_anderlecht">RSC Anderlecht</option>
            <option value="tempo_overijse">Tempo Overijse</option>
            <option value="atletico_nacional_lab">Colombie Scouting</option>
            <option value="tempo_overijse_lab">Tempo Overijse (BE)</option>
            <option value="fr_tactical_lab">Scénario France (FR)</option>
            <option value="ar_scouting_lab">Scénario Argentine (AR)</option>
            <option value="za_afrique_lab">Scénario Afrique du Sud (ZA)</option>
            <option value="tp_mazembe">TP Mazembe</option>
            <option value="caracas_fc">Caracas FC</option>
          </select>
        </label>
        <label>Poste
          <select id="filter-position">
            <option value="ALL">Tous</option>
            <option value="MDC">MDC</option>
            <option value="DC">DC</option>
            <option value="DEF">DEF</option>
            <option value="MIL">MIL</option>
          </select>
        </label>
        <label>Statut joueur
          <select id="filter-status">
            <option value="all">Tous</option>
            <option value="disponible">Disponible</option>
            <option value="incertain">Incertain</option>
            <option value="blesse">Blessé</option>
          </select>
        </label>
        <label>Tri charge
          <select id="sort-workload">
            <option value="default">Par défaut</option>
            <option value="desc">Charge décroissante</option>
            <option value="asc">Charge croissante</option>
          </select>
        </label>
        <label>Gravité lacune
          <select id="filter-severity">
            <option value="ALL">Toutes</option>
            <option value="critique">Critique</option>
            <option value="modere">Modéré</option>
            <option value="faible">Faible</option>
          </select>
        </label>
        <label>Recrutement
          <select id="filter-recruitment-needed">
            <option value="all">Tous</option>
            <option value="true">Recrutement requis</option>
            <option value="false">Entraînement seul</option>
          </select>
        </label>
        <label class="checkbox-label"><input type="checkbox" id="filter-alerts-only" /> Alertes charge uniquement</label>
        <label>Recherche
          <input type="search" id="filter-query" placeholder="Nom, poste, zone..." />
        </label>
        <div style="padding-top:14px;">
          <button type="button" class="secondary" id="btn-reset-filters">Réinitialiser</button>
        </div>
      </div>
    </details>

    <nav class="tabs" aria-label="Sections du club">
      <button type="button" class="tab-btn active" data-tab-btn="effectif">Effectif &amp; Charge</button>
      <button type="button" class="tab-btn" data-tab-btn="lacunes">Lacunes &amp; Plans</button>
      <button type="button" class="tab-btn" data-tab-btn="scouting">Scouting</button>
      <button type="button" class="tab-btn" data-tab-btn="seances">Séances &amp; Matchs</button>
      <button type="button" class="tab-btn" data-tab-btn="evenements">Événements</button>
      <button type="button" class="tab-btn" data-tab-btn="conseil">Conseil &amp; Missions</button>
    </nav>

    <section data-tab-panel="effectif" class="active">
      <div id="tactical-pitch-panel" class="pitch-box"></div>
      <div class="grid-cards" id="list-players"></div>
    </section>
    <section data-tab-panel="lacunes">
      <div class="grid-cards" id="list-gaps"></div>
    </section>
    <section data-tab-panel="scouting">
      <div class="grid-cards" id="list-candidates"></div>
    </section>
    <section data-tab-panel="seances">
      <div class="grid-cards" id="list-sessions"></div>
    </section>
    <section data-tab-panel="evenements">
      <div class="grid-cards" id="list-events"></div>
    </section>
    <section data-tab-panel="conseil">
      <div class="grid-cards" id="list-consulting"></div>
    </section>

    <section class="actions-bar" aria-label="Décisions rapides et exports">
      <select id="action-gap-select"></select>
      <button type="button" id="btn-assign-gap">Prioriser recrutement</button>
      <select id="action-candidate-select"></select>
      <button type="button" id="btn-shortlist-candidate">Retenir à l'essai</button>
      <button type="button" class="secondary" id="btn-copy-summary">Copier résumé</button>
      <button type="button" class="secondary" id="btn-export-json">Exporter JSON</button>
      <button type="button" class="secondary" id="btn-export-report-md">Exporter Rapport MD</button>
      <span id="action-feedback" class="item-note"></span>
    </section>

    <details id="io-media-drawer" class="filters-drawer" style="margin-top:14px;">
      <summary>Import JSON local &amp; Lecteur vidéo</summary>
      <section class="io-box" aria-label="Import base locale et vidéo">
        <div>
          <label>Charger une base JSON locale
            <input type="file" id="json-file-input" accept=".json,application/json" />
          </label>
        </div>
        <div>
          <label>Prévisualiser une vidéo locale
            <input type="file" id="video-file-input" accept="video/*" />
          </label>
          <div id="video-meta" class="item-note"></div>
          <video id="video-preview" controls></video>
        </div>
      </section>
    </details>
  </main>

  <script src="../../src/sport_ui.js"></script>
</body>
</html>
EOF_INDEX_SPORT_HTML
mv "$REPO_DIR/web_delegal/pages/sport/index.html.tmp" "$REPO_DIR/web_delegal/pages/sport/index.html"

cat <<'EOF_INDEX_ROOT_HTML' > "$REPO_DIR/web_delegal/index.html.tmp"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>DELEGAL — Décision &amp; Performance Club Football</title>
  <style>
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: system-ui, -apple-system, sans-serif;
      background: radial-gradient(circle at top, #102040 0%, #070d19 58%);
      color: #f8fafc;
      line-height: 1.5;
    }
    .topbar {
      border-bottom: 1px solid #1e3a8a;
      background: rgba(9, 17, 34, 0.92);
      padding: 14px 20px;
      display: flex;
      justify-content: space-between;
      align-items: center;
      flex-wrap: wrap;
      gap: 12px;
    }
    .brand { font-weight: 800; letter-spacing: 0.08em; color: #38bdf8; font-size: 0.98rem; }
    .top-link {
      color: #e2e8f0;
      text-decoration: none;
      font-size: 0.88rem;
      font-weight: 600;
      border: 1px solid #334155;
      padding: 7px 12px;
      border-radius: 7px;
      background: #0f172a;
    }
    .container { max-width: 1080px; margin: 0 auto; padding: 28px 18px 44px; display: grid; gap: 22px; }
    .hero {
      background: linear-gradient(135deg, rgba(15, 23, 42, 0.95), rgba(23, 37, 84, 0.78));
      border: 1px solid #254273;
      border-radius: 14px;
      padding: 26px 22px;
      display: grid;
      gap: 14px;
    }
    .eyebrow {
      display: inline-block;
      width: fit-content;
      font-size: 0.76rem;
      font-weight: 700;
      text-transform: uppercase;
      letter-spacing: 0.06em;
      color: #7dd3fc;
      background: rgba(2, 132, 199, 0.22);
      border: 1px solid rgba(56, 189, 248, 0.45);
      padding: 4px 10px;
      border-radius: 999px;
    }
    h1 { margin: 0; font-size: 1.85rem; line-height: 1.2; color: #ffffff; }
    .lead { margin: 0; color: #cbd5e1; font-size: 0.98rem; max-width: 72ch; }
    .cta-row { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 4px; }
    .cta-primary {
      display: inline-block;
      background: #0284c7;
      color: #ffffff;
      text-decoration: none;
      font-weight: 700;
      font-size: 0.92rem;
      padding: 11px 16px;
      border-radius: 8px;
      border: 1px solid #38bdf8;
    }
    .cta-secondary {
      display: inline-block;
      background: #0f172a;
      color: #e2e8f0;
      text-decoration: none;
      font-weight: 600;
      font-size: 0.92rem;
      padding: 11px 15px;
      border-radius: 8px;
      border: 1px solid #334155;
    }
    .grid-3 { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 14px; }
    .panel {
      background: #0f172a;
      border: 1px solid #1e293b;
      border-radius: 12px;
      padding: 18px;
      display: grid;
      gap: 8px;
    }
    .panel-tag { font-size: 0.74rem; font-weight: 700; color: #38bdf8; text-transform: uppercase; letter-spacing: 0.05em; }
    .panel h2 { margin: 0; font-size: 1.08rem; color: #f8fafc; }
    .panel p { margin: 0; font-size: 0.88rem; color: #cbd5e1; }
    .workflow-list { margin: 4px 0 0; padding-left: 18px; display: grid; gap: 6px; font-size: 0.88rem; color: #cbd5e1; }
    .foot {
      border-top: 1px solid #1e293b;
      padding-top: 14px;
      display: flex;
      justify-content: space-between;
      flex-wrap: wrap;
      gap: 10px;
      font-size: 0.82rem;
      color: #94a3b8;
    }
  </style>
</head>
<body>
  <header class="topbar">
    <span class="brand">DELEGAL SPORT</span>
    <a class="top-link" href="./pages/sport/index.html">Accéder au Manager Desk</a>
  </header>

  <main class="container">
    <section class="hero">
      <span class="eyebrow">Aide à la Décision Club · Football</span>
      <h1>Pilotez la charge, les diagnostics et le recrutement depuis un poste unique.</h1>
      <p class="lead">
        Delegal relie l'état physique de l'effectif, les événements de match, les plans d'entraînement et les profils ciblés
        pour accélérer les décisions du coach, du staff médical et de la direction sportive.
      </p>
      <div class="cta-row">
        <a class="cta-primary" href="./pages/sport/index.html">Ouvrir Manager Desk</a>
        <a class="cta-secondary" href="#architecture">Voir les 3 piliers club</a>
      </div>
    </section>

    <section id="architecture" class="grid-3">
      <article class="panel">
        <span class="panel-tag">01 · Effectif &amp; Charge</span>
        <h2>Prévention de la surcharge</h2>
        <p>
          Surveillez le volume sur 14 jours, la disponibilité et les seuils d'alerte charge pour arbitrer les rotations
          avant la blessure.
        </p>
      </article>

      <article class="panel">
        <span class="panel-tag">02 · Diagnostics &amp; Vidéo</span>
        <h2>Diagnostic relié à l'action</h2>
        <p>
          Croisez moments clés, zones de jeu et niveau de confiance des preuves pour transformer chaque lacune en séance
          ciblée.
        </p>
      </article>

      <article class="panel">
        <span class="panel-tag">03 · Recrutement &amp; Export</span>
        <h2>Ciblage et partage staff</h2>
        <p>
          Qualifiez les candidats par poste et score d'adéquation, copiez le résumé opérationnel et exportez l'état JSON
          du club.
        </p>
      </article>
    </section>

    <section class="panel">
      <span class="panel-tag">Cycle Opérationnel Club</span>
      <h2>De la donnée terrain à la décision validée</h2>
      <ol class="workflow-list">
        <li><strong>Diagnostic effectif et match :</strong> identifier les joueurs en alerte de charge et les séquences critiques.</li>
        <li><strong>Arbitrage séance ou recrutement :</strong> rattacher une séance spécifique ou marquer un besoin de renfort ciblé.</li>
        <li><strong>Diffusion et suivi :</strong> copier le résumé pour le staff ou exporter le payload mis à jour.</li>
      </ol>
    </section>

    <footer class="foot">
      <span>DELEGAL — Plateforme d'aide à la décision sportive</span>
      <span>Domaine : delegal.dev</span>
    </footer>
  </main>
</body>
</html>
EOF_INDEX_ROOT_HTML
mv "$REPO_DIR/web_delegal/index.html.tmp" "$REPO_DIR/web_delegal/index.html"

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

# Synchroniser web_delegal/dist avec web_delegal/
cp -f "$REPO_DIR/web_delegal/index.html" "$REPO_DIR/web_delegal/dist/index.html"
cp -f "$REPO_DIR/web_delegal/pages/sport/index.html" "$REPO_DIR/web_delegal/dist/pages/sport/index.html"
[ -f "$REPO_DIR/web_delegal/src/sport_ui.js" ] && cp -f "$REPO_DIR/web_delegal/src/sport_ui.js" "$REPO_DIR/web_delegal/dist/src/sport_ui.js"
cp -f "$REPO_DIR/web_delegal/public/data/"* "$REPO_DIR/web_delegal/dist/public/data/" 2>/dev/null || true
log_info "web_delegal/ et web_delegal/dist/ synchronisés."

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "fix(web_delegal): alignement pages sport index dist et donnees m122" >/dev/null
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
