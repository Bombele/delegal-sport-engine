# delegal-sport-engine

Moteur d'aide à la décision sportive **Delegal Sport** et passerelle vers l'interface web **Delegal** (déploiement Cloudflare).

## Architecture modulaire
- `src/core_schema/` : schéma canonique des données (joueurs, matchs, séances, événements vidéo, charges, lacunes, recrutement, rôles).
- `src/ingestion/` & `src/reconciliation/` : normalisation, mode dégradé sans vidéo, pondération de confiance et réconciliation.
- `src/video_scout/` : détection bornée de moments candidats, extraction de *keyframes*/clips et saisie éclair.
- `src/diagnostics/` & `src/recruitment/` : détection des lacunes, recommandations d'entraînement et profilage recrutement.
- `src/delegal_bridge/` & `src/retention/` : export atomique des payloads vers l'interface Delegal et politique de rétention/purge.
- `web_delegal/` : interface web Delegal (`delegal/sport`) configurée pour Cloudflare (`wrangler.jsonc`).
