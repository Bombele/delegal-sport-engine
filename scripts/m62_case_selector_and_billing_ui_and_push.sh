#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$HOME/delegal-sport-engine}"
REMOTE_URL="${2:-https://github.com/Bombele/delegal-sport-engine.git}"
BRANCH_NAME="main"
MAX_GIT_SECONDS=45
MAX_CHECK_SECONDS=15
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

mkdir -p \
  "$REPO_DIR/web_delegal/pages/sport" \
  "$REPO_DIR/web_delegal/src"

cat <<'EOF_JS' > "$REPO_DIR/web_delegal/src/sport_ui.js.tmp"
const MAX_RENDERED_ITEMS = 100;
const WORKLOAD_ALERT_THRESHOLD = 85;
const MINUTES_14D_ALERT_THRESHOLD = 240;

const FALLBACK_PAYLOAD = {
  schema_version: "1.0.0",
  generated_at_utc: "2026-12-16T00:00:00Z",
  club_id: "multi_club_cases_rdc_ven_bel",
  active_cases: [
    {
      case_id: "case_rdc_tpm",
      region: "RDC",
      club_id: "tp_mazembe",
      club_name: "TP Mazembe",
      billing_simulation: {
        offer_type: "Audit Match + Diagnostic Charge & Recrutement",
        billing_mode: "forfait_mission",
        estimated_amount_usd: 1200.0,
        currency: "USD",
        simulation_status: "simulation_interne_a_valider"
      }
    },
    {
      case_id: "case_ven_caracas",
      region: "Venezuela",
      club_id: "caracas_fc",
      club_name: "Caracas FC",
      billing_simulation: {
        offer_type: "Mission Intégration Données & Diagnostic Club",
        billing_mode: "mission_1_3_jours_ou_pilote",
        estimated_amount_usd: 950.0,
        currency: "USD",
        simulation_status: "simulation_interne_a_valider"
      }
    },
    {
      case_id: "case_bel_overijse",
      region: "Belgique",
      club_id: "tempo_overijse",
      club_name: "Tempo Overijse",
      billing_simulation: {
        offer_type: "Pack Scouting & Analyse Vidéo Match",
        billing_mode: "forfait_dossier",
        estimated_amount_eur: 850.0,
        currency: "EUR",
        simulation_status: "simulation_interne_a_valider"
      }
    }
  ],
  players: [
    {
      club_id: "tp_mazembe",
      player_id: "tpm_01",
      full_name: "Joël Beya",
      primary_position: "MDC",
      status: "disponible",
      minutes_14d: 265,
      workload_index: 88.0
    },
    {
      club_id: "caracas_fc",
      player_id: "ven_01",
      full_name: "Brayan Rodríguez",
      primary_position: "DC",
      status: "disponible",
      minutes_14d: 250,
      workload_index: 86.0
    },
    {
      club_id: "tempo_overijse",
      player_id: "bel_01",
      full_name: "Joren Peeters",
      primary_position: "DEF",
      status: "disponible",
      minutes_14d: 190,
      workload_index: 72.0
    }
  ],
  sessions: [
    {
      club_id: "tp_mazembe",
      session_id: "s_tpm_01",
      session_type: "match",
      date_iso: "2026-12-12",
      opponent_or_focus: "TP Mazembe — Analyse Match CAF / Linafoot",
      has_video: true,
      source_type: "match_video_pipeline",
      confidence_weight: 0.85
    }
  ],
  events: [
    {
      club_id: "tp_mazembe",
      event_id: "e_tpm_01",
      session_id: "s_tpm_01",
      match_minute: 79,
      category: "perte_balle_haute",
      zone_tag: "axe_central",
      confidence_weight: 0.85
    }
  ],
  gaps: [
    {
      club_id: "tp_mazembe",
      gap_id: "g_tpm_01",
      domain: "tactique_physique",
      severity: "critique",
      title: "Protection axe central et transitions en fin de match",
      evidence_count: 4,
      confidence_score: 0.85,
      target_position: "MDC/DC",
      training_action: "Blocs compacts sous fatigue + sorties de balle sous pression.",
      recruitment_needed: true
    }
  ],
  candidates: [
    {
      candidate_id: "c_tpm_01",
      full_name: "Glody Likonza",
      position: "MDC",
      current_club_or_level: "Linafoot / Sélection RDC",
      fit_score: 86.0,
      status: "a_evaluer"
    }
  ]
};

let currentPayload = FALLBACK_PAYLOAD;
let currentSourceLabel = "démo locale";

function setText(id, val) {
  const el = document.getElementById(id);
  if (el) {
    el.textContent = String(val);
  }
}

function clampScore100(rawValue) {
  const num = Number(rawValue);
  if (!Number.isFinite(num)) return 0;
  return Math.max(0, Math.min(100, num));
}

function matchMinuteRank(rawMinute) {
  const num = Number(rawMinute);
  if (!Number.isFinite(num)) return 0;
  return Math.max(0, Math.min(130, num));
}

function sessionDateRank(rawDateIso) {
  const str = String(rawDateIso || "").trim();
  if (!str) return 0;
  const parsed = Date.parse(str);
  return Number.isFinite(parsed) ? parsed : 0;
}

function normalizeHasVideo(rawHasVideo) {
  if (typeof rawHasVideo === "boolean") return rawHasVideo;
  if (typeof rawHasVideo === "number") return rawHasVideo !== 0;
  const norm = String(rawHasVideo || "").trim().toLowerCase();
  return norm === "true" || norm === "1" || norm === "yes" || norm === "oui";
}

function normalizeZoneTag(rawZone) {
  return String(rawZone || "n/a").trim().toLowerCase();
}

function normalizeEventCategory(rawCategory) {
  return String(rawCategory || "evenement").trim().toLowerCase();
}

function normalizeSessionType(rawType) {
  return String(rawType || "seance").trim().toLowerCase();
}

function normalizePlayerStatus(rawStatus) {
  return String(rawStatus || "disponible").trim().toLowerCase();
}

function normalizeCandidateStatus(rawStatus) {
  return String(rawStatus || "a_evaluer").trim().toLowerCase();
}

function severityRank(rawSeverity) {
  const norm = String(rawSeverity || "modere").trim().toLowerCase();
  if (norm === "critique") return 3;
  if (norm === "modere") return 2;
  if (norm === "faible") return 1;
  return 0;
}

function getFilterState() {
  const caseEl = document.getElementById("filter-case-club");
  const posEl = document.getElementById("filter-position");
  const statusEl = document.getElementById("filter-status");
  const candStatusEl = document.getElementById("filter-candidate-status");
  const sortEl = document.getElementById("sort-workload");
  const sortFitEl = document.getElementById("sort-fit");
  const sortSevEl = document.getElementById("sort-severity");
  const sortEventMinEl = document.getElementById("sort-event-minute");
  const sortSessionDateEl = document.getElementById("sort-session-date");
  const eventZoneEl = document.getElementById("filter-event-zone");
  const eventCatEl = document.getElementById("filter-event-category");
  const sessionTypeEl = document.getElementById("filter-session-type");
  const sessionVideoEl = document.getElementById("filter-session-has-video");
  const sevEl = document.getElementById("filter-severity");
  const recEl = document.getElementById("filter-recruitment-needed");
  const qEl = document.getElementById("filter-query");
  const alertsOnlyEl = document.getElementById("filter-alerts-only");
  return {
    caseClub: (caseEl && caseEl.value ? caseEl.value : "ALL").trim().toLowerCase(),
    position: (posEl && posEl.value ? posEl.value : "ALL").trim().toUpperCase(),
    status: (statusEl && statusEl.value ? statusEl.value : "all").trim().toLowerCase(),
    candidateStatus: (candStatusEl && candStatusEl.value ? candStatusEl.value : "all").trim().toLowerCase(),
    sortWorkload: (sortEl && sortEl.value ? sortEl.value : "default").trim().toLowerCase(),
    sortFit: (sortFitEl && sortFitEl.value ? sortFitEl.value : "default").trim().toLowerCase(),
    sortSeverity: (sortSevEl && sortSevEl.value ? sortSevEl.value : "default").trim().toLowerCase(),
    sortEventMinute: (sortEventMinEl && sortEventMinEl.value ? sortEventMinEl.value : "default").trim().toLowerCase(),
    sortSessionDate: (sortSessionDateEl && sortSessionDateEl.value ? sortSessionDateEl.value : "default").trim().toLowerCase(),
    eventZone: (eventZoneEl && eventZoneEl.value ? eventZoneEl.value : "ALL").trim().toLowerCase(),
    eventCategory: (eventCatEl && eventCatEl.value ? eventCatEl.value : "ALL").trim().toLowerCase(),
    sessionType: (sessionTypeEl && sessionTypeEl.value ? sessionTypeEl.value : "ALL").trim().toLowerCase(),
    sessionHasVideo: (sessionVideoEl && sessionVideoEl.value ? sessionVideoEl.value : "all").trim().toLowerCase(),
    severity: (sevEl && sevEl.value ? sevEl.value : "ALL").trim().toLowerCase(),
    recruitmentNeeded: (recEl && recEl.value ? recEl.value : "all").trim().toLowerCase(),
    query: (qEl && qEl.value ? qEl.value : "").trim().toLowerCase(),
    alertsOnly: Boolean(alertsOnlyEl && alertsOnlyEl.checked)
  };
}

function resetFilters() {
  const caseEl = document.getElementById("filter-case-club");
  const posEl = document.getElementById("filter-position");
  const statusEl = document.getElementById("filter-status");
  const candStatusEl = document.getElementById("filter-candidate-status");
  const sortEl = document.getElementById("sort-workload");
  const sortFitEl = document.getElementById("sort-fit");
  const sortSevEl = document.getElementById("sort-severity");
  const sortEventMinEl = document.getElementById("sort-event-minute");
  const sortSessionDateEl = document.getElementById("sort-session-date");
  const eventZoneEl = document.getElementById("filter-event-zone");
  const eventCatEl = document.getElementById("filter-event-category");
  const sessionTypeEl = document.getElementById("filter-session-type");
  const sessionVideoEl = document.getElementById("filter-session-has-video");
  const sevEl = document.getElementById("filter-severity");
  const recEl = document.getElementById("filter-recruitment-needed");
  const qEl = document.getElementById("filter-query");
  const alertsOnlyEl = document.getElementById("filter-alerts-only");
  if (caseEl) caseEl.value = "ALL";
  if (posEl) posEl.value = "ALL";
  if (statusEl) statusEl.value = "all";
  if (candStatusEl) candStatusEl.value = "all";
  if (sortEl) sortEl.value = "default";
  if (sortFitEl) sortFitEl.value = "default";
  if (sortSevEl) sortSevEl.value = "default";
  if (sortEventMinEl) sortEventMinEl.value = "default";
  if (sortSessionDateEl) sortSessionDateEl.value = "default";
  if (eventZoneEl) eventZoneEl.value = "ALL";
  if (eventCatEl) eventCatEl.value = "ALL";
  if (sessionTypeEl) sessionTypeEl.value = "ALL";
  if (sessionVideoEl) sessionVideoEl.value = "all";
  if (sevEl) sevEl.value = "ALL";
  if (recEl) recEl.value = "all";
  if (qEl) qEl.value = "";
  if (alertsOnlyEl) alertsOnlyEl.checked = false;
  rerenderCurrentPayload();
  setText("action-feedback", "Filtres et tris réinitialisés.");
}

function matchesQuery(text, query) {
  if (!query) return true;
  return String(text || "").toLowerCase().includes(query);
}

function matchesCaseClub(itemClubId, selectedCaseClub) {
  if (!selectedCaseClub || selectedCaseClub === "all") return true;
  const itemNorm = String(itemClubId || "").trim().toLowerCase();
  if (!itemNorm) return true;
  return itemNorm === selectedCaseClub;
}

function evaluatePlayerWorkloadAlert(player) {
  const workload = Number(player && player.workload_index != null ? player.workload_index : 0);
  const mins14d = Number(player && player.minutes_14d != null ? player.minutes_14d : 0);
  const reasons = [];
  if (!Number.isNaN(workload) && workload >= WORKLOAD_ALERT_THRESHOLD) {
    reasons.push(`Charge ${workload} >= ${WORKLOAD_ALERT_THRESHOLD}`);
  }
  if (!Number.isNaN(mins14d) && mins14d >= MINUTES_14D_ALERT_THRESHOLD) {
    reasons.push(`14j ${mins14d} >= ${MINUTES_14D_ALERT_THRESHOLD} min`);
  }
  return {
    isAlert: reasons.length > 0,
    reasons
  };
}

function sortPlayersByWorkload(players, sortMode) {
  const copy = Array.isArray(players) ? [...players] : [];
  if (sortMode === "desc") {
    copy.sort((a, b) => clampScore100(b.workload_index) - clampScore100(a.workload_index));
  } else if (sortMode === "asc") {
    copy.sort((a, b) => clampScore100(a.workload_index) - clampScore100(b.workload_index));
  }
  return copy;
}

function sortCandidatesByFit(candidates, sortMode) {
  const copy = Array.isArray(candidates) ? [...candidates] : [];
  if (sortMode === "desc") {
    copy.sort((a, b) => clampScore100(b.fit_score) - clampScore100(a.fit_score));
  } else if (sortMode === "asc") {
    copy.sort((a, b) => clampScore100(a.fit_score) - clampScore100(b.fit_score));
  }
  return copy;
}

function sortGapsBySeverity(gaps, sortMode) {
  const copy = Array.isArray(gaps) ? [...gaps] : [];
  if (sortMode === "desc") {
    copy.sort((a, b) => severityRank(b.severity) - severityRank(a.severity));
  } else if (sortMode === "asc") {
    copy.sort((a, b) => severityRank(a.severity) - severityRank(b.severity));
  }
  return copy;
}

function sortEventsByMinute(events, sortMode) {
  const copy = Array.isArray(events) ? [...events] : [];
  if (sortMode === "asc") {
    copy.sort((a, b) => matchMinuteRank(a.match_minute) - matchMinuteRank(b.match_minute));
  } else if (sortMode === "desc") {
    copy.sort((a, b) => matchMinuteRank(b.match_minute) - matchMinuteRank(a.match_minute));
  }
  return copy;
}

function sortSessionsByDate(sessions, sortMode) {
  const copy = Array.isArray(sessions) ? [...sessions] : [];
  if (sortMode === "desc") {
    copy.sort((a, b) => sessionDateRank(b && b.date_iso) - sessionDateRank(a && a.date_iso));
  } else if (sortMode === "asc") {
    copy.sort((a, b) => sessionDateRank(a && a.date_iso) - sessionDateRank(b && b.date_iso));
  }
  return copy;
}

function normalizeGapItem(rawGap, idx) {
  const g = rawGap && typeof rawGap === "object" ? rawGap : {};
  const gapId = String(g.gap_id || g.id || `g_${idx + 1}`).trim();
  const title = String(g.title || g.label || g.domain || `Lacune ${gapId}`).trim();
  const severity = String(g.severity || "modere").trim().toLowerCase();
  const targetPosition = String(g.target_position || g.position || "GEN").trim().toUpperCase();
  const trainingAction = String(g.training_action || g.action || "Ajuster séance ciblée.").trim();
  const evidenceCount = Number.isFinite(Number(g.evidence_count)) ? Number(g.evidence_count) : 0;
  const confidenceScore = g.confidence_score != null && g.confidence_score !== "" ? g.confidence_score : "-";
  const recruitmentNeeded = Boolean(g.recruitment_needed);
  return {
    ...g,
    gap_id: gapId,
    title,
    severity,
    target_position: targetPosition,
    training_action: trainingAction,
    evidence_count: evidenceCount,
    confidence_score: confidenceScore,
    recruitment_needed: recruitmentNeeded
  };
}

function createBadge(text, variant) {
  const span = document.createElement("span");
  span.className = `badge badge-${variant || "neutral"}`;
  span.textContent = text;
  return span;
}

function renderCards(containerId, items, cardBuilder) {
  const container = document.getElementById(containerId);
  if (!container) return;
  container.innerHTML = "";
  const bounded = Array.isArray(items) ? items.slice(0, MAX_RENDERED_ITEMS) : [];
  if (bounded.length === 0) {
    const empty = document.createElement("div");
    empty.className = "empty-state";
    empty.textContent = "Aucune donnée correspondante pour les filtres actifs.";
    container.appendChild(empty);
    return;
  }
  for (const item of bounded) {
    container.appendChild(cardBuilder(item));
  }
}

function updateBillingSummary(data, selectedCaseClub) {
  const casesList = Array.isArray(data && data.active_cases) ? data.active_cases : [];
  const filteredCases = selectedCaseClub === "all"
    ? casesList
    : casesList.filter((cs) => String(cs && cs.club_id ? cs.club_id : "").trim().toLowerCase() === selectedCaseClub);

  if (filteredCases.length === 0) {
    setText("billing-simulation-summary", "Aucune simulation de facturation rattachée à la sélection courante.");
    return;
  }

  const lines = [];
  for (const cs of filteredCases.slice(0, 10)) {
    const sim = cs && typeof cs.billing_simulation === "object" ? cs.billing_simulation : {};
    const amt = sim.estimated_amount_usd != null
      ? `${sim.estimated_amount_usd} USD`
      : sim.estimated_amount_eur != null
        ? `${sim.estimated_amount_eur} EUR`
        : "À calibrer";
    lines.push(`${cs.club_name || cs.club_id} (${cs.region || "N/A"}) : ${sim.offer_type || "Mission"} — ${amt} [${sim.simulation_status || "simulation"}]`);
  }
  setText("billing-simulation-summary", lines.join(" · "));
}

function buildSessionCard(s) {
  const typeNorm = normalizeSessionType(s && s.session_type);
  const typeVariant = typeNorm === "match" ? "warn" : typeNorm === "entrainement" ? "pos" : "neutral";
  const hasVideo = normalizeHasVideo(s && s.has_video);
  const card = document.createElement("article");
  card.className = "item-card";

  const head = document.createElement("div");
  head.className = "item-head";
  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = `${s.date_iso || "Date N/A"} · ${s.opponent_or_focus || s.session_id || "Séance"}`;
  head.appendChild(title);

  const badges = document.createElement("div");
  badges.className = "item-badges";
  badges.appendChild(createBadge(`Type : ${typeNorm}`, typeVariant));
  badges.appendChild(createBadge(hasVideo ? "Vidéo : oui" : "Vidéo : non", hasVideo ? "ok" : "neutral"));
  head.appendChild(badges);
  card.appendChild(head);

  const meta = document.createElement("div");
  meta.className = "item-meta";
  meta.textContent = `Source : ${s.source_type || "N/A"} · Fiabilité : ${s.confidence_weight ?? "-"}`;
  card.appendChild(meta);
  return card;
}

function buildPlayerCard(p) {
  const check = evaluatePlayerWorkloadAlert(p);
  const clampedLoad = clampScore100(p.workload_index);
  const loadVariant = clampedLoad >= WORKLOAD_ALERT_THRESHOLD ? "alert" : clampedLoad >= 70 ? "warn" : "ok";
  const normStatus = normalizePlayerStatus(p.status);
  const statusVariant = normStatus === "blesse" ? "alert" : normStatus === "incertain" ? "warn" : "ok";
  const card = document.createElement("article");
  card.className = `item-card ${check.isAlert ? "item-card-alert" : ""}`;

  const head = document.createElement("div");
  head.className = "item-head";
  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = p.full_name || p.player_id || "Joueur";
  head.appendChild(title);

  const badges = document.createElement("div");
  badges.className = "item-badges";
  badges.appendChild(createBadge(p.primary_position || "GEN", "pos"));
  badges.appendChild(createBadge(normStatus, statusVariant));
  if (check.isAlert) {
    badges.appendChild(createBadge("Alerte charge", "alert"));
  }
  head.appendChild(badges);
  card.appendChild(head);

  const meta = document.createElement("div");
  meta.className = "item-meta";
  meta.textContent = `Volume 14j : ${p.minutes_14d ?? 0} min · Indice charge : ${clampedLoad}/100 (seuil ${WORKLOAD_ALERT_THRESHOLD})`;
  card.appendChild(meta);

  const track = document.createElement("div");
  track.className = "fit-track";
  const fill = document.createElement("div");
  fill.className = `fit-fill fit-fill-${loadVariant}`;
  fill.style.width = `${clampedLoad}%`;
  track.appendChild(fill);
  card.appendChild(track);

  if (check.isAlert) {
    const note = document.createElement("div");
    note.className = "item-note";
    note.textContent = `Seuil dépassé : ${check.reasons.join(" · ")}`;
    card.appendChild(note);
  }
  return card;
}

function buildGapCard(rawGap) {
  const g = normalizeGapItem(rawGap, 0);
  const variant = g.severity === "critique" ? "alert" : g.severity === "modere" ? "warn" : "neutral";
  const card = document.createElement("article");
  card.className = "item-card";

  const head = document.createElement("div");
  head.className = "item-head";
  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = g.title;
  head.appendChild(title);

  const badges = document.createElement("div");
  badges.className = "item-badges";
  badges.appendChild(createBadge(g.severity.toUpperCase(), variant));
  badges.appendChild(createBadge(`Poste : ${g.target_position}`, "pos"));
  if (g.recruitment_needed) {
    badges.appendChild(createBadge("Recrutement ciblé", "alert"));
  }
  head.appendChild(badges);
  card.appendChild(head);

  const meta = document.createElement("div");
  meta.className = "item-meta";
  meta.textContent = `Plan séance : ${g.training_action}`;
  card.appendChild(meta);

  const note = document.createElement("div");
  note.className = "item-note";
  note.textContent = `ID : ${g.gap_id} · Preuves : ${g.evidence_count} · Confiance : ${g.confidence_score}`;
  card.appendChild(note);
  return card;
}

function buildEventCard(e) {
  const catNorm = normalizeEventCategory(e && e.category);
  const card = document.createElement("article");
  card.className = "item-card";

  const head = document.createElement("div");
  head.className = "item-head";
  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = `${e.match_minute ?? 0}' · ${catNorm}`;
  head.appendChild(title);

  const badges = document.createElement("div");
  badges.className = "item-badges";
  badges.appendChild(createBadge(`Catégorie : ${catNorm}`, "warn"));
  badges.appendChild(createBadge(`Zone : ${normalizeZoneTag(e.zone_tag)}`, "pos"));
  badges.appendChild(createBadge(`Fiabilité : ${e.confidence_weight ?? "-"}`, "neutral"));
  head.appendChild(badges);
  card.appendChild(head);
  return card;
}

function buildCandidateCard(c) {
  const score = clampScore100(c.fit_score);
  const scoreVariant = score >= 80 ? "ok" : score >= 65 ? "pos" : "warn";
  const normStatus = normalizeCandidateStatus(c.status);
  const card = document.createElement("article");
  card.className = "item-card";

  const head = document.createElement("div");
  head.className = "item-head";
  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = c.full_name || c.candidate_id || "Candidat";
  head.appendChild(title);

  const badges = document.createElement("div");
  badges.className = "item-badges";
  badges.appendChild(createBadge(c.position || "GEN", "pos"));
  badges.appendChild(createBadge(`Fit : ${score}/100`, scoreVariant));
  badges.appendChild(createBadge(normStatus, normStatus === "retenu_essai" ? "warn" : "neutral"));
  head.appendChild(badges);
  card.appendChild(head);

  const meta = document.createElement("div");
  meta.className = "item-meta";
  meta.textContent = `Niveau / Club : ${c.current_club_or_level || "-"}`;
  card.appendChild(meta);

  const track = document.createElement("div");
  track.className = "fit-track";
  const fill = document.createElement("div");
  fill.className = `fit-fill fit-fill-${scoreVariant}`;
  fill.style.width = `${score}%`;
  track.appendChild(fill);
  card.appendChild(track);
  return card;
}

function switchTab(tabName) {
  const panels = document.querySelectorAll("[data-tab-panel]");
  const buttons = document.querySelectorAll("[data-tab-btn]");
  for (const p of panels) {
    p.classList.toggle("active", p.getAttribute("data-tab-panel") === tabName);
  }
  for (const b of buttons) {
    b.classList.toggle("active", b.getAttribute("data-tab-btn") === tabName);
  }
}

function syncActionSelectors(gaps, candidates) {
  const gapSelect = document.getElementById("action-gap-select");
  if (gapSelect) {
    gapSelect.innerHTML = "";
    for (const g of gaps.slice(0, MAX_RENDERED_ITEMS)) {
      const opt = document.createElement("option");
      opt.value = g.gap_id || "";
      opt.textContent = `${g.gap_id || "gap"} — ${g.title || ""}`;
      gapSelect.appendChild(opt);
    }
  }

  const candSelect = document.getElementById("action-candidate-select");
  if (candSelect) {
    candSelect.innerHTML = "";
    for (const c of candidates.slice(0, MAX_RENDERED_ITEMS)) {
      const opt = document.createElement("option");
      opt.value = c.candidate_id || "";
      opt.textContent = `${c.full_name || c.candidate_id} (${c.position || "GEN"})`;
      candSelect.appendChild(opt);
    }
  }
}

function rerenderCurrentPayload() {
  const data = currentPayload && typeof currentPayload === "object" ? currentPayload : FALLBACK_PAYLOAD;
  const filters = getFilterState();

  const allPlayers = Array.isArray(data.players) ? data.players : [];
  const allSessions = Array.isArray(data.sessions) ? data.sessions : [];
  const allEvents = Array.isArray(data.events) ? data.events : [];
  const allGaps = Array.isArray(data.gaps)
    ? data.gaps.slice(0, MAX_RENDERED_ITEMS).map((item, idx) => normalizeGapItem(item, idx))
    : [];
  const allCandidates = Array.isArray(data.candidates) ? data.candidates : [];

  const baseFilteredSessions = allSessions.filter((s) => {
    if (!matchesCaseClub(s && s.club_id, filters.caseClub)) return false;
    const typeNorm = normalizeSessionType(s && s.session_type);
    const typeOk = filters.sessionType === "all" || typeNorm === filters.sessionType;
    const hasVideo = normalizeHasVideo(s && s.has_video);
    const videoOk =
      filters.sessionHasVideo === "all" ||
      (filters.sessionHasVideo === "true" && hasVideo) ||
      (filters.sessionHasVideo === "false" && !hasVideo);
    const label = `${s.session_id || ""} ${typeNorm} ${hasVideo ? "video" : "sans_video"} ${s.date_iso || ""} ${s.opponent_or_focus || ""} ${s.source_type || ""}`;
    return typeOk && videoOk && matchesQuery(label, filters.query);
  });

  const filteredSessions = sortSessionsByDate(baseFilteredSessions, filters.sortSessionDate);

  let sessionsWithVideoCount = 0;
  let sessionsWithoutVideoCount = 0;
  for (const s of filteredSessions.slice(0, MAX_RENDERED_ITEMS)) {
    if (normalizeHasVideo(s && s.has_video)) {
      sessionsWithVideoCount += 1;
    } else {
      sessionsWithoutVideoCount += 1;
    }
  }

  const baseFilteredPlayers = allPlayers.filter((p) => {
    if (!matchesCaseClub(p && p.club_id, filters.caseClub)) return false;
    const posOk = filters.position === "ALL" || String(p.primary_position || "").toUpperCase().includes(filters.position);
    const normStatus = normalizePlayerStatus(p.status);
    const statusOk = filters.status === "all" || normStatus === filters.status;
    const label = `${p.full_name || ""} ${p.primary_position || ""} ${normStatus}`;
    return posOk && statusOk && matchesQuery(label, filters.query);
  });

  let alertCount = 0;
  const alertNames = [];
  for (const p of baseFilteredPlayers.slice(0, MAX_RENDERED_ITEMS)) {
    const check = evaluatePlayerWorkloadAlert(p);
    if (check.isAlert) {
      alertCount += 1;
      alertNames.push(`${p.full_name || p.player_id} (${check.reasons.join(", ")})`);
    }
  }

  const alertsFiltered = filters.alertsOnly
    ? baseFilteredPlayers.filter((p) => evaluatePlayerWorkloadAlert(p).isAlert)
    : baseFilteredPlayers;

  const displayedPlayers = sortPlayersByWorkload(alertsFiltered, filters.sortWorkload);

  const baseFilteredGaps = allGaps.filter((g) => {
    if (!matchesCaseClub(g && g.club_id, filters.caseClub)) return false;
    const sevOk = filters.severity === "ALL" || g.severity === filters.severity;
    const posOk = filters.position === "ALL" || g.target_position.includes(filters.position);
    const recOk =
      filters.recruitmentNeeded === "all" ||
      (filters.recruitmentNeeded === "true" && g.recruitment_needed) ||
      (filters.recruitmentNeeded === "false" && !g.recruitment_needed);
    const label = `${g.gap_id} ${g.title} ${g.target_position} ${g.training_action} ${g.severity}`;
    return sevOk && posOk && recOk && matchesQuery(label, filters.query);
  });

  const filteredGaps = sortGapsBySeverity(baseFilteredGaps, filters.sortSeverity);

  const baseFilteredEvents = allEvents.filter((e) => {
    if (!matchesCaseClub(e && e.club_id, filters.caseClub)) return false;
    const zoneNorm = normalizeZoneTag(e && e.zone_tag);
    const catNorm = normalizeEventCategory(e && e.category);
    const zoneOk = filters.eventZone === "all" || zoneNorm === filters.eventZone;
    const catOk = filters.eventCategory === "all" || catNorm === filters.eventCategory;
    const label = `${e.match_minute || ""} ${catNorm} ${zoneNorm}`;
    return zoneOk && catOk && matchesQuery(label, filters.query);
  });

  const filteredEvents = sortEventsByMinute(baseFilteredEvents, filters.sortEventMinute);

  const baseFilteredCandidates = allCandidates.filter((c) => {
    const posOk = filters.position === "ALL" || String(c.position || "").toUpperCase().includes(filters.position);
    const normCandStatus = normalizeCandidateStatus(c.status);
    const candStatusOk = filters.candidateStatus === "all" || normCandStatus === filters.candidateStatus;
    const label = `${c.full_name || ""} ${c.position || ""} ${c.current_club_or_level || ""} ${normCandStatus}`;
    return posOk && candStatusOk && matchesQuery(label, filters.query);
  });

  const filteredCandidates = sortCandidatesByFit(baseFilteredCandidates, filters.sortFit);

  const displayedGapsCount = Math.min(filteredGaps.length, MAX_RENDERED_ITEMS);

  setText("meta-club", filters.caseClub === "all" ? (data.club_id || "default_club") : filters.caseClub);
  setText("meta-source", currentSourceLabel || "payload");
  setText("kpi-players", displayedPlayers.length);
  setText("kpi-sessions", filteredSessions.length);
  setText("kpi-events", filteredEvents.length);
  setText("kpi-gaps", displayedGapsCount);
  setText("kpi-candidates", filteredCandidates.length);
  setText("sessions-video-count", sessionsWithVideoCount);
  setText("sessions-no-video-count", sessionsWithoutVideoCount);
  setText("workload-alert-count", alertCount);
  setText(
    "workload-alert-summary",
    alertCount > 0
      ? `Alertes actives : ${alertNames.join(" ; ")}`
      : "Aucune surcharge détectée sur la sélection."
  );

  updateBillingSummary(data, filters.caseClub);

  renderCards("list-sessions", filteredSessions, buildSessionCard);
  renderCards("list-players", displayedPlayers, buildPlayerCard);
  renderCards("list-gaps", filteredGaps, buildGapCard);
  renderCards("list-events", filteredEvents, buildEventCard);
  renderCards("list-candidates", filteredCandidates, buildCandidateCard);

  syncActionSelectors(filteredGaps, filteredCandidates);
}

function buildOperationalSummaryText() {
  const data = currentPayload && typeof currentPayload === "object" ? currentPayload : FALLBACK_PAYLOAD;
  const clubId = data.club_id || "default_club";
  const players = Array.isArray(data.players) ? data.players.slice(0, MAX_RENDERED_ITEMS) : [];
  const gaps = Array.isArray(data.gaps)
    ? data.gaps.slice(0, MAX_RENDERED_ITEMS).map((item, idx) => normalizeGapItem(item, idx))
    : [];
  const candidates = Array.isArray(data.candidates) ? data.candidates.slice(0, MAX_RENDERED_ITEMS) : [];

  const alertLines = [];
  for (const p of players) {
    const check = evaluatePlayerWorkloadAlert(p);
    if (check.isAlert) {
      alertLines.push(`- ${p.full_name || p.player_id} (${p.primary_position || "GEN"}) : ${check.reasons.join(", ")}`);
    }
  }

  const targetedGaps = [];
  for (const g of gaps) {
    if (g.recruitment_needed) {
      targetedGaps.push(`- [${g.gap_id}] ${g.title} (${g.target_position}) -> Séance: ${g.training_action}`);
    }
  }

  const shortlisted = [];
  for (const c of candidates) {
    if (normalizeCandidateStatus(c.status) === "retenu_essai") {
      shortlisted.push(`- ${c.full_name || c.candidate_id} (${c.position || "GEN"}) · Fit ${clampScore100(c.fit_score)}/100`);
    }
  }

  return [
    `RÉSUMÉ OPÉRATIONNEL — ${clubId}`,
    `Alertes charge (${alertLines.length}) :`,
    alertLines.length > 0 ? alertLines.join("\n") : "- Aucune alerte active.",
    `Lacunes recrutement ciblé (${targetedGaps.length}) :`,
    targetedGaps.length > 0 ? targetedGaps.join("\n") : "- Aucune lacune marquée recrutement_needed.",
    `Candidats retenus (${shortlisted.length}) :`,
    shortlisted.length > 0 ? shortlisted.join("\n") : "- Aucun candidat retenu à l'essai."
  ].join("\n");
}

function fallbackCopyText(text) {
  const ta = document.createElement("textarea");
  ta.value = text;
  ta.setAttribute("readonly", "");
  ta.style.position = "fixed";
  ta.style.left = "-9999px";
  document.body.appendChild(ta);
  ta.select();
  let ok = false;
  try {
    ok = Boolean(document.execCommand("copy"));
  } catch (_e) {
    ok = false;
  }
  document.body.removeChild(ta);
  return ok;
}

async function copyOperationalSummary() {
  const summary = buildOperationalSummaryText();
  if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
    try {
      await navigator.clipboard.writeText(summary);
      setText("action-feedback", "Résumé opérationnel copié dans le presse-papiers.");
      return;
    } catch (_err) {
      // Repli vers execCommand ci-dessous
    }
  }
  if (fallbackCopyText(summary)) {
    setText("action-feedback", "Résumé opérationnel copié (mode secours).");
  } else {
    setText("action-feedback", "Copie presse-papiers refusée par le navigateur.");
  }
}

function exportUpdatedJson() {
  const club = String((currentPayload && currentPayload.club_id) || "pilot_club").replace(/[^a-zA-Z0-9_-]/g, "_");
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const serialized = JSON.stringify(currentPayload, null, 2);
  const blob = new Blob([serialized], { type: "application/json;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `${club}_manager_state_${stamp}.json`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  setText("action-feedback", `Export JSON généré : ${a.download}`);
}

function applyPayload(payload, sourceLabel) {
  currentPayload = payload && typeof payload === "object" ? payload : FALLBACK_PAYLOAD;
  currentSourceLabel = sourceLabel || "payload";
  rerenderCurrentPayload();
}

async function loadDefaultPayload() {
  try {
    const resp = await fetch("./public/data/delegal_sport_latest.json", { cache: "no-store" });
    if (!resp.ok) {
      applyPayload(FALLBACK_PAYLOAD, "démo locale (payload non encore généré)");
      return;
    }
    const json = await resp.json();
    applyPayload(json, "./public/data/delegal_sport_latest.json");
  } catch (_err) {
    applyPayload(FALLBACK_PAYLOAD, "démo locale (hors ligne / fichier absent)");
  }
}

function bindControls() {
  const buttons = document.querySelectorAll("[data-tab-btn]");
  for (const b of buttons) {
    b.addEventListener("click", () => {
      const target = b.getAttribute("data-tab-btn");
      if (target) switchTab(target);
    });
  }

  for (const ctrlId of ["filter-case-club", "filter-position", "filter-status", "filter-candidate-status", "sort-workload", "sort-fit", "sort-severity", "sort-event-minute", "sort-session-date", "filter-event-zone", "filter-event-category", "filter-session-type", "filter-session-has-video", "filter-severity", "filter-recruitment-needed", "filter-query", "filter-alerts-only"]) {
    const el = document.getElementById(ctrlId);
    if (el) {
      el.addEventListener("input", rerenderCurrentPayload);
      el.addEventListener("change", rerenderCurrentPayload);
    }
  }

  const btnResetFilters = document.getElementById("btn-reset-filters");
  if (btnResetFilters) {
    btnResetFilters.addEventListener("click", resetFilters);
  }

  const btnAssignGap = document.getElementById("btn-assign-gap");
  if (btnAssignGap) {
    btnAssignGap.addEventListener("click", () => {
      const gapSelect = document.getElementById("action-gap-select");
      const targetGapId = gapSelect ? gapSelect.value : "";
      const gaps = Array.isArray(currentPayload.gaps)
        ? currentPayload.gaps.slice(0, MAX_RENDERED_ITEMS).map((item, idx) => normalizeGapItem(item, idx))
        : [];
      const found = gaps.find((g) => g.gap_id === targetGapId);
      if (found) {
        currentPayload.gaps = gaps.map((g) => (g.gap_id === targetGapId ? { ...g, recruitment_needed: true } : g));
        setText("action-feedback", `Lacune ${found.gap_id} marquée "recrutement_needed=true" — Séance: ${found.training_action}`);
        rerenderCurrentPayload();
      }
    });
  }

  const btnShortlist = document.getElementById("btn-shortlist-candidate");
  if (btnShortlist) {
    btnShortlist.addEventListener("click", () => {
      const candSelect = document.getElementById("action-candidate-select");
      const targetCandId = candSelect ? candSelect.value : "";
      const cands = Array.isArray(currentPayload.candidates) ? currentPayload.candidates : [];
      const found = cands.find((c) => c.candidate_id === targetCandId);
      if (found) {
        found.status = "retenu_essai";
        setText("action-feedback", `Candidat ${found.full_name || found.candidate_id} passé en statut "retenu_essai".`);
        rerenderCurrentPayload();
      }
    });
  }

  const btnCopySummary = document.getElementById("btn-copy-summary");
  if (btnCopySummary) {
    btnCopySummary.addEventListener("click", copyOperationalSummary);
  }

  const btnExportJson = document.getElementById("btn-export-json");
  if (btnExportJson) {
    btnExportJson.addEventListener("click", exportUpdatedJson);
  }

  const jsonInput = document.getElementById("json-file-input");
  if (jsonInput) {
    jsonInput.addEventListener("change", (ev) => {
      const file = ev.target.files && ev.target.files[0];
      if (!file) return;
      const reader = new FileReader();
      reader.onload = () => {
        try {
          const parsed = JSON.parse(String(reader.result || "{}"));
          applyPayload(parsed, `fichier: ${file.name}`);
        } catch (_e) {
          setText("meta-source", `JSON invalide (${file.name})`);
        }
      };
      reader.readAsText(file);
    });
  }

  const vidInput = document.getElementById("video-file-input");
  const vidPlayer = document.getElementById("video-preview");
  const vidMeta = document.getElementById("video-meta");
  if (vidInput && vidPlayer) {
    vidInput.addEventListener("change", (ev) => {
      const file = ev.target.files && ev.target.files[0];
      if (!file) return;
      const url = URL.createObjectURL(file);
      vidPlayer.src = url;
      const sizeMb = (file.size / (1024 * 1024)).toFixed(2);
      if (vidMeta) {
        vidMeta.textContent = `Vidéo chargée : ${file.name} (${sizeMb} Mo). Pour extraction pipeline complète, placez-la dans data/incoming/matches/ et lancez runner.py.`;
      }
    });
  }
}

document.addEventListener("DOMContentLoaded", () => {
  bindControls();
  switchTab("effectif");
  loadDefaultPayload();
});
EOF_JS
mv "$REPO_DIR/web_delegal/src/sport_ui.js.tmp" "$REPO_DIR/web_delegal/src/sport_ui.js"

cat <<'EOF_HTML' > "$REPO_DIR/web_delegal/pages/sport/index.html.tmp"
<!doctype html>
<html lang="fr">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Delegal Sport — Manager Desk</title>
  <style>
    * { box-sizing: border-box; }
    body { font-family: system-ui, -apple-system, sans-serif; margin: 0; background: #070d19; color: #f8fafc; line-height: 1.45; }
    .topbar { background: linear-gradient(90deg, #0b1326, #172554); border-bottom: 1px solid #1e3a8a; padding: 12px 18px; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; }
    .brand { font-weight: 800; letter-spacing: 0.05em; color: #38bdf8; }
    .meta-pill { font-size: 0.84rem; color: #cbd5e1; }
    .layout { max-width: 1180px; margin: 16px auto; padding: 0 14px; display: grid; grid-template-columns: 228px 1fr; gap: 14px; }
    @media (max-width: 780px) { .layout { grid-template-columns: 1fr; } }
    .sidebar { background: #0f172a; border: 1px solid #1e293b; border-radius: 10px; padding: 10px; display: flex; flex-direction: column; gap: 6px; height: fit-content; }
    .nav-btn { background: #162033; color: #e2e8f0; border: 1px solid #293852; border-radius: 8px; padding: 10px 12px; text-align: left; font-weight: 600; cursor: pointer; transition: background 0.15s ease, border-color 0.15s ease; }
    .nav-btn.active { background: #0284c7; border-color: #38bdf8; color: #ffffff; }
    .content { display: grid; gap: 14px; }
    .kpis { display: grid; grid-template-columns: repeat(auto-fit, minmax(130px, 1fr)); gap: 10px; }
    .card { background: #0f172a; border: 1px solid #1e293b; border-radius: 10px; padding: 14px; }
    .kpi-label { font-size: 0.74rem; color: #94a3b8; text-transform: uppercase; letter-spacing: 0.04em; }
    .kpi-val { font-size: 1.55rem; font-weight: 800; color: #38bdf8; margin-top: 4px; }
    .alert-banner { background: #171936; border: 1px solid #3730a3; border-radius: 8px; padding: 10px 12px; margin-bottom: 12px; font-size: 0.88rem; display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
    .billing-banner { background: #0c2338; border: 1px solid #0369a1; border-radius: 8px; padding: 10px 12px; font-size: 0.85rem; color: #e0f2fe; display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
    .alert-pill { display: inline-block; background: #991b1b; color: #fef2f2; font-weight: 700; padding: 2px 9px; border-radius: 999px; font-size: 0.8rem; }
    .info-pill { display: inline-block; background: #0c4a6e; color: #7dd3fc; font-weight: 700; padding: 2px 9px; border-radius: 999px; font-size: 0.8rem; margin-left: 8px; }
    .muted-pill { display: inline-block; background: #1e293b; color: #cbd5e1; font-weight: 700; padding: 2px 9px; border-radius: 999px; font-size: 0.8rem; }
    .toggle-lbl { display: inline-flex; align-items: center; gap: 6px; font-size: 0.84rem; color: #e2e8f0; cursor: pointer; margin-left: auto; }
    .controls { display: flex; flex-wrap: wrap; gap: 10px; align-items: center; font-size: 0.88rem; }
    select, input[type="search"], button.act { background: #09101f; color: #f8fafc; border: 1px solid #334155; border-radius: 7px; padding: 6px 10px; font-size: 0.86rem; }
    button.act { background: #0369a1; border-color: #38bdf8; font-weight: 600; cursor: pointer; }
    button.act-secondary { background: #162033; border-color: #475569; }
    video { width: 100%; max-height: 340px; background: #020617; border-radius: 8px; margin-top: 10px; }
    .cards-grid { display: grid; gap: 10px; margin-top: 10px; }
    .item-card { background: #131d31; border: 1px solid #24334d; border-radius: 8px; padding: 11px 13px; display: grid; gap: 5px; }
    .item-card-alert { border-color: #ef4444; background: #1e1624; }
    .item-head { display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px; }
    .item-title { font-size: 0.96rem; color: #f8fafc; }
    .item-badges { display: flex; flex-wrap: wrap; gap: 6px; }
    .badge { font-size: 0.74rem; font-weight: 700; padding: 2px 8px; border-radius: 999px; }
    .badge-pos { background: #0c4a6e; color: #7dd3fc; }
    .badge-ok { background: #14532d; color: #86efac; }
    .badge-warn { background: #78350f; color: #fde68a; }
    .badge-alert { background: #7f1d1d; color: #fca5a5; }
    .badge-neutral { background: #1e293b; color: #cbd5e1; }
    .item-meta { font-size: 0.86rem; color: #cbd5e1; }
    .item-note { font-size: 0.82rem; color: #94a3b8; }
    .fit-track { width: 100%; height: 6px; background: #09101f; border-radius: 999px; overflow: hidden; margin-top: 2px; }
    .fit-fill { height: 100%; border-radius: 999px; transition: width 0.2s ease; }
    .fit-fill-ok { background: #22c55e; }
    .fit-fill-pos { background: #38bdf8; }
    .fit-fill-warn { background: #f59e0b; }
    .fit-fill-alert { background: #ef4444; }
    .empty-state { font-size: 0.88rem; color: #94a3b8; padding: 8px 0; }
    [data-tab-panel] { display: none; }
    [data-tab-panel].active { display: block; }
    a { color: #38bdf8; text-decoration: none; font-size: 0.9rem; font-weight: 600; }
    h3 { margin: 0 0 8px; font-size: 1.05rem; }
    h4 { margin: 14px 0 6px; font-size: 0.95rem; color: #cbd5e1; display: flex; align-items: center; flex-wrap: wrap; gap: 6px; }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="meta-pill">
      <span class="brand">DELEGAL SPORT MANAGER</span> — Club : <strong id="meta-club">-</strong> · Source : <span id="meta-source">-</span>
    </div>
    <a href="../../index.html">Accueil</a>
  </header>

  <div class="layout">
    <aside class="sidebar">
      <button class="nav-btn active" data-tab-btn="effectif">Effectif & Charge</button>
      <button class="nav-btn" data-tab-btn="diagnostics">Diagnostics & Tactique</button>
      <button class="nav-btn" data-tab-btn="video">Vidéo & Moments Clés</button>
      <button class="nav-btn" data-tab-btn="recrutement">Recrutement & Cibles</button>
    </aside>

    <main class="content">
      <section class="kpis">
        <div class="card"><div class="kpi-label">Joueurs</div><div id="kpi-players" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Séances / Matchs</div><div id="kpi-sessions" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Événements</div><div id="kpi-events" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Lacunes</div><div id="kpi-gaps" class="kpi-val">0</div></div>
        <div class="card"><div class="kpi-label">Candidats</div><div id="kpi-candidates" class="kpi-val">0</div></div>
      </section>

      <section class="card billing-banner">
        <span class="badge badge-pos">Facturation simulée</span>
        <span id="billing-simulation-summary">Chargement de la simulation de facturation...</span>
      </section>

      <section class="card controls">
        <label>Dossier / Club :
          <select id="filter-case-club">
            <option value="ALL">Tous (RDC / VEN / BEL)</option>
            <option value="tp_mazembe">TP Mazembe (RDC)</option>
            <option value="caracas_fc">Caracas FC (Venezuela)</option>
            <option value="tempo_overijse">Tempo Overijse (Belgique)</option>
          </select>
        </label>
        <label>Poste :
          <select id="filter-position">
            <option value="ALL">Tous</option>
            <option value="DC">DC</option>
            <option value="MDC">MDC</option>
            <option value="DEF">DEF</option>
            <option value="MIL">MIL</option>
          </select>
        </label>
        <label>Statut joueur :
          <select id="filter-status">
            <option value="all">Tous</option>
            <option value="disponible">Disponible</option>
            <option value="blesse">Blessé</option>
            <option value="incertain">Incertain</option>
          </select>
        </label>
        <label>Statut candidat :
          <select id="filter-candidate-status">
            <option value="all">Tous</option>
            <option value="a_evaluer">À évaluer</option>
            <option value="retenu_essai">Retenu essai</option>
          </select>
        </label>
        <label>Tri charge :
          <select id="sort-workload">
            <option value="default">Ordre source</option>
            <option value="desc">Charge décroissante</option>
            <option value="asc">Charge croissante</option>
          </select>
        </label>
        <label>Tri fit :
          <select id="sort-fit">
            <option value="default">Ordre source</option>
            <option value="desc">Fit décroissant</option>
            <option value="asc">Fit croissant</option>
          </select>
        </label>
        <label>Tri gravité :
          <select id="sort-severity">
            <option value="default">Ordre source</option>
            <option value="desc">Gravité décroissante</option>
            <option value="asc">Gravité croissante</option>
          </select>
        </label>
        <label>Tri minute :
          <select id="sort-event-minute">
            <option value="default">Ordre source</option>
            <option value="asc">Minute croissante</option>
            <option value="desc">Minute décroissante</option>
          </select>
        </label>
        <label>Tri date séance :
          <select id="sort-session-date">
            <option value="default">Ordre source</option>
            <option value="desc">Plus récente d'abord</option>
            <option value="asc">Plus ancienne d'abord</option>
          </select>
        </label>
        <label>Zone événement :
          <select id="filter-event-zone">
            <option value="all">Toutes</option>
            <option value="axe_central">axe_central</option>
            <option value="couloir_gauche">couloir_gauche</option>
            <option value="couloir_droit">couloir_droit</option>
            <option value="surface_adverse">surface_adverse</option>
          </select>
        </label>
        <label>Catégorie événement :
          <select id="filter-event-category">
            <option value="ALL">Toutes</option>
            <option value="but_encaisse">but_encaisse</option>
            <option value="but_marque">but_marque</option>
            <option value="perte_balle_haute">perte_balle_haute</option>
            <option value="tir_cadre">tir_cadre</option>
          </select>
        </label>
        <label>Type séance :
          <select id="filter-session-type">
            <option value="ALL">Tous</option>
            <option value="match">match</option>
            <option value="entrainement">entrainement</option>
            <option value="recuperation">recuperation</option>
          </select>
        </label>
        <label>Vidéo séance :
          <select id="filter-session-has-video">
            <option value="all">Tous</option>
            <option value="true">Avec vidéo</option>
            <option value="false">Sans vidéo</option>
          </select>
        </label>
        <label>Gravité :
          <select id="filter-severity">
            <option value="ALL">Toutes</option>
            <option value="critique">Critique</option>
            <option value="modere">Modéré</option>
            <option value="faible">Faible</option>
          </select>
        </label>
        <label>Recrutement lacune :
          <select id="filter-recruitment-needed">
            <option value="all">Tous</option>
            <option value="true">Recrutement requis</option>
            <option value="false">Séance uniquement</option>
          </select>
        </label>
        <label>Recherche : <input id="filter-query" type="search" placeholder="Nom, zone, action..." /></label>
        <button id="btn-reset-filters" class="act act-secondary" type="button">Réinitialiser filtres</button>
        <label>Payload JSON : <input id="json-file-input" type="file" accept=".json,application/json" /></label>
        <label>Vidéo locale : <input id="video-file-input" type="file" accept="video/*" /></label>
      </section>

      <section class="card controls">
        <select id="action-gap-select"></select>
        <button id="btn-assign-gap" class="act" type="button">Cibler recrutement lacune</button>
        <select id="action-candidate-select"></select>
        <button id="btn-shortlist-candidate" class="act" type="button">Retenir candidat</button>
        <button id="btn-copy-summary" class="act act-secondary" type="button">Copier résumé</button>
        <button id="btn-export-json" class="act" type="button">Exporter état JSON</button>
        <span id="action-feedback" style="font-size:0.86rem; color:#38bdf8;"></span>
      </section>

      <section class="card active" data-tab-panel="effectif">
        <h3>Effectif, Disponibilité & Charge (14 jours)</h3>
        <div class="alert-banner">
          <span class="alert-pill">Alertes charge : <strong id="workload-alert-count">0</strong></span>
          <span id="workload-alert-summary">Aucune surcharge détectée sur la sélection.</span>
          <label class="toggle-lbl"><input id="filter-alerts-only" type="checkbox" /> Uniquement alertes charge</label>
        </div>
        <div id="list-players" class="cards-grid"></div>
      </section>

      <section class="card" data-tab-panel="diagnostics">
        <h3>Diagnostics Club & Plan d'Entraînement</h3>
        <div id="list-gaps" class="cards-grid"></div>
        <h4>
          Séances & Matchs enregistrés
          <span class="info-pill">Avec vidéo : <strong id="sessions-video-count">0</strong></span>
          <span class="muted-pill">Sans vidéo : <strong id="sessions-no-video-count">0</strong></span>
        </h4>
        <div id="list-sessions" class="cards-grid"></div>
      </section>

      <section class="card" data-tab-panel="video">
        <h3>Lecteur Vidéo & Événements / Moments Clés</h3>
        <div id="video-meta" class="item-note">Aucune vidéo locale chargée.</div>
        <video id="video-preview" controls playsinline></video>
        <h4>Événements détectés / consignés</h4>
        <div id="list-events" class="cards-grid"></div>
      </section>

      <section class="card" data-tab-panel="recrutement">
        <h3>Profilage Recrutement & Adéquation Poste</h3>
        <div id="list-candidates" class="cards-grid"></div>
      </section>
    </main>
  </div>

  <script src="../../src/sport_ui.js"></script>
</body>
</html>
EOF_HTML
mv "$REPO_DIR/web_delegal/pages/sport/index.html.tmp" "$REPO_DIR/web_delegal/pages/sport/index.html"

if command -v node >/dev/null 2>&1; then
  run_with_timeout "$MAX_CHECK_SECONDS" node --check "$REPO_DIR/web_delegal/src/sport_ui.js"
  log_info "Syntaxe JS validée : web_delegal/src/sport_ui.js"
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
  run_with_timeout "$MAX_GIT_SECONDS" git -C "$REPO_DIR" commit -m "feat(web_delegal): selecteur dossier club et synthese facturation m62" >/dev/null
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
