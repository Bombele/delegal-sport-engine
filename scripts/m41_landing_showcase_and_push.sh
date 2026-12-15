#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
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

if [ ! -d "$REPO_DIR/.git" ]; then
  log_err "Dépôt Git introuvable dans : $REPO_DIR"
  exit 1
fi

mkdir -p "$REPO_DIR/web_delegal"

cat <<'EOF_INDEX' > "$REPO_DIR/web_delegal/index.html.tmp"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>DELEGAL — Décision & Performance Club Football</title>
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
    .brand {
      font-weight: 800;
      letter-spacing: 0.08em;
      color: #38bdf8;
      font-size: 0.98rem;
    }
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
    .container {
      max-width: 1080px;
      margin: 0 auto;
      padding: 28px 18px 44px;
      display: grid;
      gap: 22px;
    }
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
    h1 {
      margin: 0;
      font-size: 1.85rem;
      line-height: 1.2;
      color: #ffffff;
    }
    .lead {
      margin: 0;
      color: #cbd5e1;
      font-size: 0.98rem;
      max-width: 72ch;
    }
    .cta-row {
      display: flex;
      flex-wrap: wrap;
      gap: 12px;
      margin-top: 4px;
    }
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
    .grid-3 {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
      gap: 14px;
    }
    .panel {
      background: #0f172a;
      border: 1px solid #1e293b;
      border-radius: 12px;
      padding: 18px;
      display: grid;
      gap: 8px;
    }
    .panel-tag {
      font-size: 0.74rem;
      font-weight: 700;
      color: #38bdf8;
      text-transform: uppercase;
      letter-spacing: 0.05em;
    }
    .panel h2 {
      margin: 0;
      font-size: 1.08rem;
      color: #f8fafc;
    }
    .panel p {
      margin: 0;
      font-size: 0.88rem;
      color: #cbd5e1;
    }
    .workflow-list {
      margin: 4px 0 0;
      padding-left: 18px;
      display: grid;
      gap: 6px;
      font-size: 0.88rem;
      color: #cbd5e1;
    }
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
        <span class="panel-tag">01 · Effectif & Charge</span>
        <h2>Prévention de la surcharge</h2>
        <p>
          Surveillez le volume sur 14 jours, la disponibilité et les seuils d'alerte charge pour arbitrer les rotations
          avant la blessure.
        </p>
      </article>

      <article class="panel">
        <span class="panel-tag">02 · Diagnostics & Vidéo</span>
        <h2>Diagnostic relié à l'action</h2>
        <p>
          Croisez moments clés, zones de jeu et niveau de confiance des preuves pour transformer chaque lacune en séance
          ciblée.
        </p>
      </article>

      <article class="panel">
        <span class="panel-tag">03 · Recrutement & Export</span>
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
EOF_INDEX
mv "$REPO_DIR/web_delegal/index.html.tmp" "$REPO_DIR/web_delegal/index.html"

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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(web_delegal): vitrine accueil club et navigation manager desk m41" >/dev/null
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
