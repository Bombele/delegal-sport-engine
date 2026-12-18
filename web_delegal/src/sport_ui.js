
async function loadLatestSportDatasetFromPaths() {
  const candidates = [
    "../public/data/delegal_sport_latest.json",
    "./public/data/delegal_sport_latest.json",
    "/public/data/delegal_sport_latest.json",
    "/web_delegal/public/data/delegal_sport_latest.json"
  ];
  for (const url of candidates) {
    try {
      const resp = await fetch(url, { cache: "no-store" });
      if (!resp.ok) continue;
      const payload = await resp.json();
      if (payload && Array.isArray(payload.players) && payload.players.length > 0) {
        return payload;
      }
    } catch (_err) {
      // essayer le chemin suivant
    }
  }
  return null;
}

const MAX_RENDERED_ITEMS = 100;
const WORKLOAD_ALERT_THRESHOLD = 85;
const MINUTES_14D_ALERT_THRESHOLD = 240;

const PRESET_PAYLOADS = {
  atletico_nacional: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "atletico_nacional",
    test_countries: ["atletico_nacional"],
    active_cases: [
      {
        case_id: "fm_case_0_atletico_nacional",
        region: "Colombie",
        club_id: "atletico_nacional",
        club_name: "Atlético Nacional (NAL)",
        focus: "Rotation Primera A / coupes, intensité haute et scouting jeunes profils",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "atletico_nacional",
        player_id: "nal_01",
        full_name: "Jorman Campuzano",
        primary_position: "MDC",
        status: "disponible",
        minutes_14d: 252,
        workload_index: 86.0,
        playstyle: "sentinelle_recuperation_axiale",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 79.0, tactique: 82.0, physique: 80.0, endurance_fraicheur: 72.5 },
        individual_training_plan: "Récupération 48h et sorties verticales contrôlées.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "en_cours", completed_sessions: 1 }
      },
      {
        club_id: "atletico_nacional",
        player_id: "nal_02",
        full_name: "William Tesillo",
        primary_position: "DC",
        status: "disponible",
        minutes_14d: 238,
        workload_index: 83.5,
        playstyle: "defenseur_couverture_et_duels",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 77.0, tactique: 81.0, physique: 81.0, endurance_fraicheur: 74.0 },
        individual_training_plan: "Gestion fraîcheur défensive et couvertures de profondeur.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "planifie", completed_sessions: 0 }
      },
      {
        club_id: "atletico_nacional",
        player_id: "nal_03",
        full_name: "Edwin Cardona",
        primary_position: "MIL",
        status: "disponible",
        minutes_14d: 170,
        workload_index: 67.5,
        playstyle: "relance_et_projection_ligne",
        weakest_criterion: "physique",
        ratings: { technique: 85.0, tactique: 83.0, physique: 73.0, endurance_fraicheur: 76.0 },
        individual_training_plan: "Intensité répétée et pressing axial après perte.",
        prescription_dosage: { duration_minutes: 28, sets_x_reps: "4 séries x 8 répétitions (récup. 60s)", tracking_status: "valide", completed_sessions: 3 }
      }
    ],
    sessions: [
      {
        club_id: "atletico_nacional",
        session_id: "s_nal_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "Atlético Nacional — Intensité transitions & rotation",
        has_video: true,
        source_type: "preset_atletico_nacional",
        confidence_weight: 0.88
      }
    ],
    events: [
      {
        club_id: "atletico_nacional",
        event_id: "e_nal_01",
        session_id: "s_nal_01",
        match_minute: 74,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.86
      }
    ],
    gaps: [
      {
        club_id: "atletico_nacional",
        gap_id: "g_nal_01",
        domain: "intensite_transitions",
        severity: "critique",
        title: "Maintien de l'intensité de pressing et sorties verticales après la 70e minute",
        evidence_count: 4,
        confidence_score: 0.88,
        target_position: "MDC",
        training_action: "Séquences de récupération axiale et relances verticales sous pression contrôlée.",
        recruitment_needed: true
      }
    ],
    candidates: [
      {
        candidate_id: "cand_nal_01",
        full_name: "Juan Pablo Ramírez",
        position: "MDC",
        current_club_or_level: "Primera A / Cantera Colombie",
        fit_score: 89.5,
        status: "a_evaluer"
      }
    ]
  },
  rsc_anderlecht: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "rsc_anderlecht",
    test_countries: ["rsc_anderlecht"],
    active_cases: [
      {
        case_id: "fm_case_1_rsc_anderlecht",
        region: "Belgique",
        club_id: "rsc_anderlecht",
        club_name: "RSC Anderlecht (Club Unique)",
        focus: "Rotation effectif D1 / Europe, intégration jeunes et intensité haute",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "rsc_anderlecht",
        player_id: "rsca_01",
        full_name: "Yari Verschaeren",
        primary_position: "MIL",
        status: "disponible",
        minutes_14d: 250,
        workload_index: 86.5,
        playstyle: "gestion_fraicheur_et_economie_course",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 83.0, tactique: 82.0, physique: 77.0, endurance_fraicheur: 72.0 },
        individual_training_plan: "Gestion fraîcheur 48h et sorties de balle sous pression contrôlée.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "en_cours", completed_sessions: 1 }
      },
      {
        club_id: "rsc_anderlecht",
        player_id: "rsca_02",
        full_name: "Jan-Carlo Simic",
        primary_position: "DC",
        status: "disponible",
        minutes_14d: 245,
        workload_index: 85.0,
        playstyle: "defenseur_couverture_et_duels",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 77.0, tactique: 81.0, physique: 83.0, endurance_fraicheur: 73.0 },
        individual_training_plan: "Couverture axiale et répétitions courtes de replacement défensif.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "planifie", completed_sessions: 0 }
      },
      {
        club_id: "rsc_anderlecht",
        player_id: "rsca_03",
        full_name: "Mario Stroeykens",
        primary_position: "MIL",
        status: "disponible",
        minutes_14d: 165,
        workload_index: 66.0,
        playstyle: "relance_et_projection_ligne",
        weakest_criterion: "physique",
        ratings: { technique: 82.0, tactique: 80.0, physique: 74.0, endurance_fraicheur: 78.0 },
        individual_training_plan: "Développement intensité répétée et pressing axial.",
        prescription_dosage: { duration_minutes: 28, sets_x_reps: "4 séries x 8 répétitions (récup. 60s)", tracking_status: "valide", completed_sessions: 3 }
      }
    ],
    sessions: [
      {
        club_id: "rsc_anderlecht",
        session_id: "s_rsca_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "RSC Anderlecht — Rotation effectif & intensité fin de match",
        has_video: true,
        source_type: "preset_rsc_anderlecht",
        confidence_weight: 0.87
      }
    ],
    events: [
      {
        club_id: "rsc_anderlecht",
        event_id: "e_rsca_01",
        session_id: "s_rsca_01",
        match_minute: 75,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.86
      }
    ],
    gaps: [
      {
        club_id: "rsc_anderlecht",
        gap_id: "g_rsca_01",
        domain: "intensite_transitions",
        severity: "critique",
        title: "Maintien du pressing axial et transitions rapides après la 70e minute",
        evidence_count: 4,
        confidence_score: 0.87,
        target_position: "MIL",
        training_action: "Séquences de contre-pressing axial et sorties sous pression à dosage contrôlé.",
        recruitment_needed: true
      }
    ],
    candidates: [
      {
        candidate_id: "cand_rsca_01",
        full_name: "Enzo Sternal",
        position: "MIL",
        current_club_or_level: "Formation / Championnat Jeunes BE-FR",
        fit_score: 88.0,
        status: "a_evaluer"
      }
    ]
  },
  millonarios: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "millonarios",
    test_countries: ["millonarios"],
    active_cases: [
      {
        case_id: "fm_case_mil_1",
        region: "Colombie",
        club_id: "millonarios",
        club_name: "Millonarios FC (Bogotá)",
        focus: "Structuration jeu collectif, fraîcheur effectif et scouting milieux/aides",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "millonarios",
        player_id: "mil_01",
        full_name: "David Mackalister Silva",
        primary_position: "MIL",
        status: "disponible",
        minutes_14d: 244,
        workload_index: 84.5,
        playstyle: "relance_et_projection_ligne",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 82.0, tactique: 83.0, physique: 76.0, endurance_fraicheur: 73.0 },
        individual_training_plan: "Gestion fraîcheur et sorties courtes sous pression.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "en_cours", completed_sessions: 1 }
      }
    ],
    sessions: [
      {
        club_id: "millonarios",
        session_id: "s_mil_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "Millonarios FC — Jeu collectif & transitions",
        has_video: true,
        source_type: "preset_millonarios",
        confidence_weight: 0.84
      }
    ],
    events: [
      {
        club_id: "millonarios",
        event_id: "e_mil_01",
        session_id: "s_mil_01",
        match_minute: 73,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.84
      }
    ],
    gaps: [
      {
        club_id: "millonarios",
        gap_id: "g_mil_01",
        domain: "intensite_transitions",
        severity: "modere",
        title: "Répétition des sorties courtes sous pressing haut après la 70e minute",
        evidence_count: 3,
        confidence_score: 0.84,
        target_position: "MIL",
        training_action: "Circuits de conservation et transitions rapides sous intensité contrôlée.",
        recruitment_needed: false
      }
    ],
    candidates: [
      {
        candidate_id: "cand_mil_01",
        full_name: "Daniel Ruiz",
        position: "MIL",
        current_club_or_level: "Primera A / Talents Colombie",
        fit_score: 86.5,
        status: "a_evaluer"
      }
    ]
  },
  america_de_cali: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "america_de_cali",
    test_countries: ["america_de_cali"],
    active_cases: [
      {
        case_id: "fm_case_ame_1",
        region: "Colombie",
        club_id: "america_de_cali",
        club_name: "América de Cali",
        focus: "Intensité offensive, gestion charge 14j et recrutement ciblé",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "america_de_cali",
        player_id: "ame_01",
        full_name: "Juan Fernando Quintero",
        primary_position: "MIL",
        status: "disponible",
        minutes_14d: 248,
        workload_index: 85.5,
        playstyle: "relance_et_projection_ligne",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 86.0, tactique: 82.0, physique: 75.0, endurance_fraicheur: 72.5 },
        individual_training_plan: "Récupération ciblée et séquences de repli rapide.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "planifie", completed_sessions: 0 }
      }
    ],
    sessions: [
      {
        club_id: "america_de_cali",
        session_id: "s_ame_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "América de Cali — Équilibre défensif & transitions",
        has_video: true,
        source_type: "preset_america_de_cali",
        confidence_weight: 0.86
      }
    ],
    events: [
      {
        club_id: "america_de_cali",
        event_id: "e_ame_01",
        session_id: "s_ame_01",
        match_minute: 78,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.85
      }
    ],
    gaps: [
      {
        club_id: "america_de_cali",
        gap_id: "g_ame_01",
        domain: "equilibre_defensif",
        severity: "critique",
        title: "Équilibre défensif sur transitions adverses en fin de match",
        evidence_count: 4,
        confidence_score: 0.86,
        target_position: "MDC",
        training_action: "Couverture d'axe et repli rapide à intensité dosée.",
        recruitment_needed: true
      }
    ],
    candidates: [
      {
        candidate_id: "cand_ame_01",
        full_name: "Josen Escobar",
        position: "MDC",
        current_club_or_level: "Primera A / Promesses Colombie",
        fit_score: 87.5,
        status: "a_evaluer"
      }
    ]
  },
  overijse: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "tempo_overijse",
    test_countries: ["overijse"],
    active_cases: [
      {
        case_id: "fm_case_2_overijse",
        region: "Belgique",
        club_id: "tempo_overijse",
        club_name: "Tempo Overijse (POC André)",
        focus: "Preuve de concept légère : charge 14j, fraîcheur fin de match et dosage",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "tempo_overijse",
        player_id: "ovj_01",
        full_name: "Joren Peeters",
        primary_position: "DEF",
        status: "disponible",
        minutes_14d: 242,
        workload_index: 85.5,
        playstyle: "defenseur_couverture_et_duels",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 76.0, tactique: 79.0, physique: 80.0, endurance_fraicheur: 71.5 },
        individual_training_plan: "Récupération active et relance courte sous pression.",
        prescription_dosage: { duration_minutes: 20, sets_x_reps: "3 séries x 6 répétitions (récup. 90s)", tracking_status: "planifie", completed_sessions: 0 }
      },
      {
        club_id: "tempo_overijse",
        player_id: "ovj_02",
        full_name: "Wout Vermeulen",
        primary_position: "MDC",
        status: "disponible",
        minutes_14d: 170,
        workload_index: 67.0,
        playstyle: "sentinelle_recuperation_axiale",
        weakest_criterion: "technique",
        ratings: { technique: 74.0, tactique: 78.0, physique: 79.0, endurance_fraicheur: 77.0 },
        individual_training_plan: "Orientation du corps et passes verticales au sol.",
        prescription_dosage: { duration_minutes: 28, sets_x_reps: "4 séries x 8 répétitions (récup. 60s)", tracking_status: "en_cours", completed_sessions: 1 }
      }
    ],
    sessions: [
      {
        club_id: "tempo_overijse",
        session_id: "s_ovj_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "Tempo Overijse — POC fraîcheur & bloc collectif",
        has_video: true,
        source_type: "preset_overijse",
        confidence_weight: 0.82
      }
    ],
    events: [
      {
        club_id: "tempo_overijse",
        event_id: "e_ovj_01",
        session_id: "s_ovj_01",
        match_minute: 76,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.82
      }
    ],
    gaps: [
      {
        club_id: "tempo_overijse",
        gap_id: "g_ovj_01",
        domain: "fraicheur_bloc",
        severity: "modere",
        title: "Gestion de la fatigue collective en fin de période",
        evidence_count: 3,
        confidence_score: 0.82,
        target_position: "MDC",
        training_action: "Blocs compacts et relances courtes sous fatigue modérée.",
        recruitment_needed: false
      }
    ],
    candidates: [
      {
        candidate_id: "cand_ovj_01",
        full_name: "Lander Claeys",
        position: "MDC",
        current_club_or_level: "Nationale / Région Bruxelloise & Brabant",
        fit_score: 81.5,
        status: "a_evaluer"
      }
    ]
  },
  colombie: {
    schema_version: "1.0.0",
    generated_at_utc: "2026-12-16T00:00:00Z",
    club_id: "atletico_nacional_lab",
    test_countries: ["colombie"],
    active_cases: [
      {
        case_id: "fm_case_3_colombie",
        region: "Colombie",
        club_id: "atletico_nacional_lab",
        club_name: "Atlético Nacional / Scouting Colombie",
        focus: "Détection jeunes profils, projection progression et score d'adéquation",
        source_mode: "ui_preset_selector"
      }
    ],
    players: [
      {
        club_id: "atletico_nacional_lab",
        player_id: "co_01",
        full_name: "Juan Arias",
        primary_position: "MDC",
        status: "disponible",
        minutes_14d: 215,
        workload_index: 78.0,
        playstyle: "sentinelle_recuperation_axiale",
        weakest_criterion: "endurance_fraicheur",
        ratings: { technique: 81.0, tactique: 82.0, physique: 79.0, endurance_fraicheur: 74.0 },
        individual_training_plan: "Sorties verticales orientées et duels de récupération.",
        prescription_dosage: { duration_minutes: 25, sets_x_reps: "4 séries x 6 répétitions (récup. 75s)", tracking_status: "en_cours", completed_sessions: 2 }
      }
    ],
    sessions: [
      {
        club_id: "atletico_nacional_lab",
        session_id: "s_co_01",
        session_type: "match",
        date_iso: "2026-12-16",
        opponent_or_focus: "Colombie Scouting — Analyse profils & transitions",
        has_video: true,
        source_type: "preset_colombie",
        confidence_weight: 0.83
      }
    ],
    events: [
      {
        club_id: "atletico_nacional_lab",
        event_id: "e_co_01",
        session_id: "s_co_01",
        match_minute: 77,
        category: "perte_balle_haute",
        zone_tag: "axe_central",
        confidence_weight: 0.83
      }
    ],
    gaps: [
      {
        club_id: "atletico_nacional_lab",
        gap_id: "g_co_01",
        domain: "scouting_projection",
        severity: "modere",
        title: "Couverture défensive et relance verticale sous pressing",
        evidence_count: 3,
        confidence_score: 0.83,
        target_position: "MDC",
        training_action: "Sorties verticales orientées et duels de récupération.",
        recruitment_needed: true
      }
    ],
    candidates: [
      {
        candidate_id: "cand_co_01",
        full_name: "Alejandro Restrepo",
        position: "MDC",
        current_club_or_level: "Primera A / Cantera Colombie",
        fit_score: 89.0,
        status: "a_evaluer"
      }
    ]
  }
};

PRESET_PAYLOADS.multi = {
  schema_version: "1.0.0",
  generated_at_utc: "2026-12-16T00:00:00Z",
  club_id: "fm_multi_club_preset",
  test_countries: ["rsc_anderlecht", "overijse", "colombie"],
  active_cases: [
    ...PRESET_PAYLOADS.rsc_anderlecht.active_cases,
    ...PRESET_PAYLOADS.overijse.active_cases,
    ...PRESET_PAYLOADS.colombie.active_cases
  ],
  players: [
    ...PRESET_PAYLOADS.rsc_anderlecht.players,
    ...PRESET_PAYLOADS.overijse.players,
    ...PRESET_PAYLOADS.colombie.players
  ],
  sessions: [
    ...PRESET_PAYLOADS.rsc_anderlecht.sessions,
    ...PRESET_PAYLOADS.overijse.sessions,
    ...PRESET_PAYLOADS.colombie.sessions
  ],
  events: [
    ...PRESET_PAYLOADS.rsc_anderlecht.events,
    ...PRESET_PAYLOADS.overijse.events,
    ...PRESET_PAYLOADS.colombie.events
  ],
  gaps: [
    ...PRESET_PAYLOADS.rsc_anderlecht.gaps,
    ...PRESET_PAYLOADS.overijse.gaps,
    ...PRESET_PAYLOADS.colombie.gaps
  ],
  candidates: [
    ...PRESET_PAYLOADS.rsc_anderlecht.candidates,
    ...PRESET_PAYLOADS.overijse.candidates,
    ...PRESET_PAYLOADS.colombie.candidates
  ]
};

const FALLBACK_PAYLOAD = PRESET_PAYLOADS.atletico_nacional;

let currentPayload = FALLBACK_PAYLOAD;
let currentSourceLabel = "preset: atletico_nacional";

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

function normalizeTrackingStatus(rawTracking) {
  const norm = String(rawTracking || "planifie").trim().toLowerCase();
  if (norm === "valide" || norm === "en_cours" || norm === "planifie") return norm;
  return "planifie";
}

function normalizeCountryKey(rawVal) {
  const norm = String(rawVal || "").trim().toLowerCase().replace(/\s+/g, "_");
  if (norm.includes("afrique") || norm === "za") return "afrique_du_sud";
  if (norm.includes("belg") || norm.includes("overijse") || norm.includes("anderlecht") || norm === "be") return "belgique";
  if (norm.includes("franc") || norm === "fr") return "france";
  if (norm.includes("argent") || norm === "ar") return "argentine";
  if (norm.includes("colomb") || norm === "co") return "colombie";
  if (norm.includes("rdc") || norm.includes("mazembe") || norm.includes("congo")) return "rdc";
  if (norm.includes("venez") || norm.includes("caracas") || norm === "ve") return "venezuela";
  return norm;
}

function buildClubCountryMap(data) {
  const map = new Map();
  const casesList = Array.isArray(data && data.active_cases) ? data.active_cases : [];
  for (const cs of casesList) {
    if (!cs || typeof cs !== "object") continue;
    const cid = String(cs.club_id || "").trim().toLowerCase();
    const reg = normalizeCountryKey(cs.region || cs.country || cs.club_name || cid);
    if (cid && reg) {
      map.set(cid, reg);
    }
  }
  return map;
}

function matchesCountry(itemClubId, selectedCountry, clubCountryMap, fallbackText = "") {
  if (!selectedCountry || selectedCountry === "all") return true;
  const cid = String(itemClubId || "").trim().toLowerCase();
  if (cid && clubCountryMap.has(cid)) {
    return clubCountryMap.get(cid) === selectedCountry;
  }
  const inferred = normalizeCountryKey(`${cid} ${fallbackText}`);
  if (!inferred) return true;
  return inferred === selectedCountry;
}

function getPlayerDosage(player) {
  const p = player && typeof player === "object" ? player : {};
  const d = p.prescription_dosage && typeof p.prescription_dosage === "object" ? p.prescription_dosage : {};
  const isHighLoad = evaluatePlayerWorkloadAlert(p).isAlert;
  const durationMin = Number.isFinite(Number(d.duration_minutes))
    ? Number(d.duration_minutes)
    : (isHighLoad ? 20 : 28);
  const setsReps = String(d.sets_x_reps || "").trim()
    || (isHighLoad ? "3 séries x 6 répétitions (récup. 90s)" : "4 séries x 8 répétitions (récup. 60s)");
  const trackingStatus = normalizeTrackingStatus(d.tracking_status || p.tracking_status);
  const completedSessions = Number.isFinite(Number(d.completed_sessions))
    ? Number(d.completed_sessions)
    : (trackingStatus === "valide" ? 3 : trackingStatus === "en_cours" ? 1 : 0);
  return {
    duration_minutes: durationMin,
    sets_x_reps: setsReps,
    tracking_status: trackingStatus,
    completed_sessions: completedSessions
  };
}

function severityRank(rawSeverity) {
  const norm = String(rawSeverity || "modere").trim().toLowerCase();
  if (norm === "critique") return 3;
  if (norm === "modere") return 2;
  if (norm === "faible") return 1;
  return 0;
}

function getFilterState() {
  const countryEl = document.getElementById("filter-country");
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
    country: (countryEl && countryEl.value ? countryEl.value : "ALL").trim().toLowerCase(),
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
  const countryEl = document.getElementById("filter-country");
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
  if (countryEl) countryEl.value = "ALL";
  if (caseEl) caseEl.value = "ALL";
  if (posEl) posEl.value = "ALL";
  if (statusEl) statusEl.value = "all";
  if (candStatusEl) candStatusEl.value = "all";
  if (sortEl) sortEl.value = "default";
  if (sortFitEl) sortEl.value = "default";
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
  const collectivePlan = String(
    g.collective_training_plan || `Groupe : ${trainingAction} · Dosage : 3x6 min (récup. 90s)`
  ).trim();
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
    collective_training_plan: collectivePlan,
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
    empty.innerHTML = "<span>Aucune donnée correspondante pour les filtres actifs.</span>";
    const resetInlineBtn = document.createElement("button");
    resetInlineBtn.type = "button";
    resetInlineBtn.className = "secondary";
    resetInlineBtn.textContent = "Réinitialiser les filtres";
    resetInlineBtn.addEventListener("click", resetFilters);
    empty.appendChild(resetInlineBtn);
    container.appendChild(empty);
    return;
  }
  for (const item of bounded) {
    container.appendChild(cardBuilder(item));
  }
}

function updateBillingSummary(data, selectedCaseClub, selectedCountry) {
  const casesList = Array.isArray(data && data.active_cases) ? data.active_cases : [];
  const filteredCases = casesList.filter((cs) => {
    const clubOk = selectedCaseClub === "all" || String(cs && cs.club_id ? cs.club_id : "").trim().toLowerCase() === selectedCaseClub;
    const countryOk = selectedCountry === "all" || normalizeCountryKey(cs && (cs.region || cs.country || cs.club_name || cs.club_id)) === selectedCountry;
    return clubOk && countryOk;
  });

  if (filteredCases.length === 0) {
    setText("billing-simulation-summary", "Aucune simulation de facturation rattachée à la sélection courante.");
    return;
  }

  const lines = [];
  for (const cs of filteredCases.slice(0, 10)) {
    const sim = cs && typeof cs.billing_simulation === "object" ? cs.billing_simulation : {};
    const focusLine = document.getElementById("club-focus-line");
    if (focusLine && cs) { focusLine.textContent = `Objectif : ${cs.focus || "Suivi effectif, lacunes et recrutement"}`; }
    const amt = sim.estimated_amount_usd != null
      ? `${sim.estimated_amount_usd} USD`
      : sim.estimated_amount_eur != null
        ? `${sim.estimated_amount_eur} EUR`
        : "À calibrer";
    lines.push(`${cs.club_name || cs.club_id} (${cs.region || "N/A"}) — ${sim.offer_type || "Suivi club"} (${amt})`);
  }
  setText("billing-simulation-summary", lines.join(" · "));
}

function advancePlayerTracking(playerId) {
  const players = Array.isArray(currentPayload && currentPayload.players) ? currentPayload.players : [];
  for (const p of players) {
    if (!p || String(p.player_id || "") !== String(playerId || "")) continue;
    const d = getPlayerDosage(p);
    const nextCompleted = d.completed_sessions + 1;
    const nextStatus = nextCompleted >= 3 ? "valide" : "en_cours";
    p.prescription_dosage = {
      ...d,
      completed_sessions: nextCompleted,
      tracking_status: nextStatus
    };
    setText(
      "action-feedback",
      `Suivi mis à jour pour ${p.full_name || p.player_id} : ${nextCompleted} séance(s) validée(s) [statut: ${nextStatus}].`
    );
    rerenderCurrentPayload();
    return;
  }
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
  const ratings = p && typeof p.ratings === "object" && p.ratings ? p.ratings : {};
  const dosage = getPlayerDosage(p);
  const proj = p && typeof p.projected_progression === "object" && p.projected_progression ? p.projected_progression : null;
  const projRatings = proj && typeof proj.projected_ratings === "object" && proj.projected_ratings ? proj.projected_ratings : {};
  const hasOverloadRisk = Boolean(proj && proj.overload_risk);
  const card = document.createElement("article");
  card.className = `item-card ${(check.isAlert || hasOverloadRisk) ? "item-card-alert" : ""}`;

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
  if (p.playstyle) {
    badges.appendChild(createBadge(`Profil : ${String(p.playstyle).replace(/_/g, " ")}`, "neutral"));
  }
  badges.appendChild(createBadge(`Suivi : ${String(dosage.tracking_status).replace(/_/g, " ")} (${dosage.completed_sessions}x)`, dosage.tracking_status === "valide" ? "ok" : "pos"));
  if (check.isAlert) {
    badges.appendChild(createBadge("Alerte charge", "alert"));
  }
  if (hasOverloadRisk) {
    badges.appendChild(createBadge("Risque surcharge", "alert"));
  }
  head.appendChild(badges);
  card.appendChild(head);

  const meta = document.createElement("div");
  meta.className = "item-meta";
  meta.textContent = `Volume 14j : ${p.minutes_14d ?? 0} min · Indice charge : ${clampedLoad}/100 (seuil ${WORKLOAD_ALERT_THRESHOLD})`;
  card.appendChild(meta);

  const ratingsMeta = document.createElement("div");
  ratingsMeta.className = "item-meta";
  ratingsMeta.textContent = `Cotes — Tech: ${ratings.technique ?? "-"} · Tact: ${ratings.tactique ?? "-"} · Phys: ${ratings.physique ?? "-"} · End/Fraîch: ${ratings.endurance_fraicheur ?? "-"} (Cible: ${p.weakest_criterion || "n/a"})`;
  card.appendChild(ratingsMeta);

  const dosageMeta = document.createElement("div");
  dosageMeta.className = "item-meta";
  dosageMeta.textContent = `Plan individuel : ${p.individual_training_plan || "Travail ciblé au poste."} | Temps: ${dosage.duration_minutes} min · Dosage: ${dosage.sets_x_reps}`;
  card.appendChild(dosageMeta);

  if (proj) {
    const projMeta = document.createElement("div");
    projMeta.className = "item-note";
    projMeta.textContent = `Projection (${proj.simulated_sessions ?? 3} séances) — Tech: ${projRatings.technique ?? "-"} · Tact: ${projRatings.tactique ?? "-"} · Phys: ${projRatings.physique ?? "-"} · End/Fraîch: ${projRatings.endurance_fraicheur ?? "-"} | Charge proj.: ${proj.projected_workload_index ?? "-"} · Style proj.: ${proj.projected_playstyle || "-"}`;
    card.appendChild(projMeta);
  }

  const track = document.createElement("div");
  track.className = "fit-track";
  const fill = document.createElement("div");
  fill.className = `fit-fill fit-fill-${loadVariant}`;
  fill.style.width = `${clampedLoad}%`;
  track.appendChild(fill);
  card.appendChild(track);

  const actionRow = document.createElement("div");
  actionRow.className = "item-head";
  const trackBtn = document.createElement("button");
  trackBtn.type = "button";
  trackBtn.className = "act secondary";
  trackBtn.textContent = "+1 séance suivie";
  trackBtn.addEventListener("click", () => advancePlayerTracking(p.player_id));
  actionRow.appendChild(trackBtn);

  if (check.isAlert) {
    const note = document.createElement("span");
    note.className = "item-note";
    note.textContent = `Seuil dépassé : ${check.reasons.join(" · ")}`;
    actionRow.appendChild(note);
  }
  card.appendChild(actionRow);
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
  meta.textContent = `Plan collectif & tactique : ${g.collective_training_plan}`;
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
  badges.appendChild(createBadge(`Action : ${catNorm.replace(/_/g, " ")}`, "warn"));
  badges.appendChild(createBadge(`Zone : ${normalizeZoneTag(e.zone_tag).replace(/_/g, " ")}`, "pos"));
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


function ensureFmWorkspacePanel(payload) {
  const mainEl = document.querySelector("main") || document.body;
  if (!mainEl) return;

  let panel = document.getElementById("fm-style-workspace");
  if (!panel) {
    panel = document.createElement("section");
    panel.id = "fm-style-workspace";
    panel.className = "item-card";
    panel.style.marginBottom = "14px";
    const firstSection = mainEl.querySelector("section");
    if (firstSection && firstSection.nextSibling) {
      mainEl.insertBefore(panel, firstSection.nextSibling);
    } else {
      mainEl.insertBefore(panel, mainEl.firstChild);
    }
  }

  const data = payload && typeof payload === "object" ? payload : {};
  const players = Array.isArray(data.players) ? data.players : [];
  const events = Array.isArray(data.events) ? data.events : [];
  const clubTitle =
      (Array.isArray(data.active_cases) &&
          data.active_cases[0] &&
          data.active_cases[0].club_name) ||
      data.club_id ||
      "Club";

  panel.innerHTML = "";

  const head = document.createElement("div");
  head.className = "item-head";

  const title = document.createElement("strong");
  title.className = "item-title";
  title.textContent = `Vue Effectif FM — ${clubTitle} (${players.length} joueurs · ${events.length} événements)`;
  head.appendChild(title);

  const bar = document.createElement("div");
  bar.style.display = "flex";
  bar.style.flexWrap = "wrap";
  bar.style.gap = "6px";

  const btnZero = document.createElement("button");
  btnZero.type = "button";
  btnZero.textContent = "Point zéro";
  btnZero.addEventListener("click", () => {
    applyPayload(
      {
        schema_version: "1.0.0",
        generated_at_utc: new Date().toISOString(),
        club_id: "point_zero",
        source_mode: "manual_zero",
        active_cases: [],
        players: [],
        sessions: [],
        events: [],
        gaps: [],
        candidates: []
      },
      "point_zero"
    );
    setText("action-feedback", "Point zéro activé : état remis à vide.");
  });

  const btnManual = document.createElement("button");
  btnManual.type = "button";
  btnManual.className = "secondary";
  btnManual.textContent = "+ Saisie manuelle";

  const btnVideo = document.createElement("button");
  btnVideo.type = "button";
  btnVideo.className = "secondary";
  btnVideo.textContent = "Vidéo & Marqueur";

  const btnReload = document.createElement("button");
  btnReload.type = "button";
  btnReload.className = "secondary";
  btnReload.textContent = "Recharger base";
  btnReload.addEventListener("click", () => {
    loadDefaultPayload();
  });

  bar.appendChild(btnZero);
  bar.appendChild(btnManual);
  bar.appendChild(btnVideo);
  bar.appendChild(btnReload);
  head.appendChild(bar);
  panel.appendChild(head);

  const manualBox = document.createElement("div");
  manualBox.style.display = "none";
  manualBox.style.paddingTop = "8px";
  manualBox.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:8px;align-items:center;">
      <input id="fm-add-player-name" type="search" placeholder="Joueur (ex. Marino Hinestroza)" />
      <input id="fm-add-player-pos" type="search" placeholder="Poste (DC, MDC, AC)" style="width:95px;" />
      <select id="fm-add-player-status">
        <option value="disponible">disponible</option>
        <option value="incertain">incertain</option>
        <option value="blesse">blesse</option>
      </select>
      <button id="fm-btn-add-player" type="button">Ajouter joueur</button>
      <input id="fm-add-ev-min" type="number" min="0" max="130" value="75" style="width:72px;" />
      <input id="fm-add-ev-cat" type="search" placeholder="Événement (ex. transition_rapide)" />
      <button id="fm-btn-add-ev" type="button" class="secondary">Ajouter événement</button>
    </div>
  `;
  panel.appendChild(manualBox);
  btnManual.addEventListener("click", () => {
    manualBox.style.display = manualBox.style.display === "none" ? "block" : "none";
  });

  manualBox.querySelector("#fm-btn-add-player").addEventListener("click", () => {
    const nEl = manualBox.querySelector("#fm-add-player-name");
    const pEl = manualBox.querySelector("#fm-add-player-pos");
    const sEl = manualBox.querySelector("#fm-add-player-status");
    const fullName = (nEl.value || "").trim();
    if (!fullName) return;
    const next = JSON.parse(JSON.stringify(data));
    next.players = Array.isArray(next.players) ? next.players : [];
    next.players.push({
      club_id: next.club_id || "club_manuel",
      player_id: `man_${Date.now()}`,
      full_name: fullName,
      primary_position: ((pEl.value || "MC").trim() || "MC").toUpperCase(),
      status: sEl.value || "disponible",
      minutes_14d: 180,
      workload_index: 76.0,
      playstyle: "saisie_manuelle",
      weakest_criterion: "endurance_fraicheur",
      ratings: { technique: 79, tactique: 79, physique: 78, endurance_fraicheur: 76 },
      individual_training_plan: "Suivi manuel paramétré."
    });
    nEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Joueur ajouté : ${fullName}`);
  });

  manualBox.querySelector("#fm-btn-add-ev").addEventListener("click", () => {
    const mEl = manualBox.querySelector("#fm-add-ev-min");
    const cEl = manualBox.querySelector("#fm-add-ev-cat");
    const cat = (cEl.value || "").trim();
    if (!cat) return;
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_manuel",
      event_id: `ev_${Date.now()}`,
      session_id: "session_manuelle",
      match_minute: Number(mEl.value || 0),
      category: cat,
      zone_tag: "axe_central",
      confidence_weight: 0.9
    });
    cEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Événement ajouté : ${cat}`);
  });

  const videoBox = document.createElement("div");
  videoBox.style.display = "none";
  videoBox.style.paddingTop = "8px";
  videoBox.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:8px;align-items:center;">
      <input id="fm-vid-file" type="file" accept="video/*" />
      <input id="fm-vid-start" type="number" min="0" value="0" style="width:75px;" title="Début (s)" />
      <input id="fm-vid-end" type="number" min="1" value="15" style="width:75px;" title="Fin (s)" />
      <button id="fm-vid-play-seg" type="button" class="secondary">Lire séquence</button>
      <button id="fm-vid-save-clip" type="button">Enregistrer marqueur clip</button>
    </div>
    <video id="fm-vid-el" controls style="width:100%;max-height:220px;margin-top:8px;"></video>
  `;
  panel.appendChild(videoBox);
  btnVideo.addEventListener("click", () => {
    videoBox.style.display = videoBox.style.display === "none" ? "block" : "none";
  });

  const fInput = videoBox.querySelector("#fm-vid-file");
  const vEl = videoBox.querySelector("#fm-vid-el");
  fInput.addEventListener("change", () => {
    const f = fInput.files && fInput.files[0];
    if (!f) return;
    vEl.src = URL.createObjectURL(f);
    vEl.play().catch(() => {});
  });
  videoBox.querySelector("#fm-vid-play-seg").addEventListener("click", () => {
    const s = Math.max(0, Number(videoBox.querySelector("#fm-vid-start").value || 0));
    if (!vEl.src) return;
    vEl.currentTime = s;
    vEl.play().catch(() => {});
  });
  videoBox.querySelector("#fm-vid-save-clip").addEventListener("click", () => {
    const s = Math.max(0, Number(videoBox.querySelector("#fm-vid-start").value || 0));
    const e = Math.max(s + 1, Number(videoBox.querySelector("#fm-vid-end").value || s + 15));
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_video",
      event_id: `clip_${Date.now()}`,
      session_id: "session_video",
      match_minute: Math.floor(s / 60),
      category: `clip_video [${s}s-${e}s]`,
      zone_tag: "clip_video",
      start_sec: s,
      end_sec: e,
      confidence_weight: 0.9
    });
    applyPayload(next, "video_marker");
    setText("action-feedback", `Marqueur clip enregistré [${s}s-${e}s].`);
  });

  const wrap = document.createElement("div");
  wrap.style.overflowX = "auto";
  const tbl = document.createElement("table");
  tbl.style.width = "100%";
  tbl.style.borderCollapse = "collapse";
  tbl.style.fontSize = "0.82rem";
  tbl.innerHTML = `
    <thead>
      <tr style="text-align:left;border-bottom:1px solid var(--border);color:var(--muted);">
        <th style="padding:6px;">Poste</th>
        <th style="padding:6px;">Joueur</th>
        <th style="padding:6px;">Statut</th>
        <th style="padding:6px;">Min 14j</th>
        <th style="padding:6px;">Charge</th>
      </tr>
    </thead>
    <tbody></tbody>
  `;
  const tbody = tbl.querySelector("tbody");
  if (!players.length) {
    const tr = document.createElement("tr");
    tr.innerHTML = '<td colspan="5" style="padding:8px;color:var(--muted);">Aucun joueur dans l état courant.</td>';
    tbody.appendChild(tr);
  } else {
    players.slice(0, 40).forEach((p) => {
      const tr = document.createElement("tr");
      tr.style.borderBottom = "1px solid var(--border)";
      const st = String((p && p.status) || "disponible");
      const dot = st === "blesse" ? "🔴" : st === "incertain" ? "🟠" : "🟢";
      tr.innerHTML = `
        <td style="padding:5px 6px;"><strong>${String((p && p.primary_position) || "GEN")}</strong></td>
        <td style="padding:5px 6px;">${String((p && p.full_name) || (p && p.player_id) || "")}</td>
        <td style="padding:5px 6px;">${dot} ${st}</td>
        <td style="padding:5px 6px;">${Number((p && p.minutes_14d) || 0)}</td>
        <td style="padding:5px 6px;">${Number((p && p.workload_index) || 0)}</td>
      `;
      tbody.appendChild(tr);
    });
  }
  wrap.appendChild(tbl);
  panel.appendChild(wrap);
}


function renderFmMatrixBoard(payload) {
  const mainEl = document.querySelector("main") || document.body;
  if (!mainEl) return;

  let board = document.getElementById("fm-matrix-board");
  if (!board) {
    board = document.createElement("section");
    board.id = "fm-matrix-board";
    board.className = "item-card";
    board.style.marginBottom = "14px";
    board.style.background = "#0b1324";
    const firstSec = mainEl.querySelector("section");
    if (firstSec && firstSec.nextSibling) {
      mainEl.insertBefore(board, firstSec.nextSibling);
    } else {
      mainEl.insertBefore(board, mainEl.firstChild);
    }
  }

  const data = payload && typeof payload === "object" ? payload : {};
  const players = Array.isArray(data.players) ? data.players : [];
  const events = Array.isArray(data.events) ? data.events : [];
  const clubLabel =
      (Array.isArray(data.active_cases) &&
          data.active_cases[0] &&
          data.active_cases[0].club_name) ||
      data.club_id ||
      "Atlético Nacional S.A.";

  board.innerHTML = "";

  // En-tête style Football Manager : club + vue + actions rapides
  const topBar = document.createElement("div");
  topBar.style.display = "flex";
  topBar.style.flexWrap = "wrap";
  topBar.style.justifyContent = "space-between";
  topBar.style.alignItems = "center";
  topBar.style.gap = "8px";

  const titleEl = document.createElement("div");
  titleEl.innerHTML = `<strong>${clubLabel}</strong> <span class="item-note">· Effectif — Sélection (${players.length} joueurs · ${events.length} événements)</span>`;
  topBar.appendChild(titleEl);

  const btnGroup = document.createElement("div");
  btnGroup.style.display = "flex";
  btnGroup.style.flexWrap = "wrap";
  btnGroup.style.gap = "6px";

  const btnZero = document.createElement("button");
  btnZero.type = "button";
  btnZero.textContent = "Point zéro";
  btnZero.addEventListener("click", () => {
    applyPayload(
      {
        schema_version: "1.0.0",
        generated_at_utc: new Date().toISOString(),
        club_id: "point_zero",
        source_mode: "manual_zero",
        active_cases: [],
        players: [],
        sessions: [],
        events: [],
        gaps: [],
        candidates: []
      },
      "point_zero"
    );
    setText("action-feedback", "Point zéro activé : base remise à zéro.");
  });

  const btnManual = document.createElement("button");
  btnManual.type = "button";
  btnManual.className = "secondary";
  btnManual.textContent = "+ Saisie manuelle";

  const btnVideo = document.createElement("button");
  btnVideo.type = "button";
  btnVideo.className = "secondary";
  btnVideo.textContent = "Vidéo & Marqueur";

  const btnReload = document.createElement("button");
  btnReload.type = "button";
  btnReload.className = "secondary";
  btnReload.textContent = "Charger Atlético Nacional";
  btnReload.addEventListener("click", () => {
    loadDefaultPayload();
  });

  const btnDlJson = document.createElement("button");
  btnDlJson.type = "button";
  btnDlJson.className = "secondary";
  btnDlJson.textContent = "Export JSON";
  btnDlJson.addEventListener("click", () => {
    exportUpdatedJson();
  });

  const btnDlMd = document.createElement("button");
  btnDlMd.type = "button";
  btnDlMd.className = "secondary";
  btnDlMd.textContent = "Export MD";
  btnDlMd.addEventListener("click", () => {
    exportClubReportMarkdown();
  });

  btnGroup.appendChild(btnZero);
  btnGroup.appendChild(btnManual);
  btnGroup.appendChild(btnVideo);
  btnGroup.appendChild(btnReload);
  btnGroup.appendChild(btnDlJson);
  btnGroup.appendChild(btnDlMd);
  topBar.appendChild(btnGroup);
  board.appendChild(topBar);

  // Bandeau de postes type FM (GB, DD, DG, DC, MDC, MC, MOD, MOG, AC)
  const slots = ["GB", "DD", "DG", "DC", "MDC", "MC", "MOD", "MOG", "AC"];
  const slotRow = document.createElement("div");
  slotRow.style.display = "grid";
  slotRow.style.gridTemplateColumns = "repeat(auto-fit, minmax(72px, 1fr))";
  slotRow.style.gap = "4px";
  slotRow.style.marginTop = "8px";
  for (const s of slots) {
    const cnt = players.filter((p) => String((p && p.primary_position) || "").toUpperCase() === s).length;
    const chip = document.createElement("div");
    chip.style.background = "#0284c7";
    chip.style.color = "#ffffff";
    chip.style.padding = "4px 6px";
    chip.style.borderRadius = "6px";
    chip.style.fontSize = "0.75rem";
    chip.style.fontWeight = "700";
    chip.style.textAlign = "center";
    chip.textContent = `${s} (${cnt})`;
    slotRow.appendChild(chip);
  }
  board.appendChild(slotRow);

  // Panneau Saisie manuelle
  const manualPanel = document.createElement("div");
  manualPanel.style.display = "none";
  manualPanel.style.marginTop = "8px";
  manualPanel.style.padding = "8px";
  manualPanel.style.border = "1px solid var(--border)";
  manualPanel.style.borderRadius = "8px";
  manualPanel.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:6px;align-items:center;">
      <input id="fm-m-name" type="search" placeholder="Nom joueur (ex. Marino Hinestroza)" />
      <input id="fm-m-pos" type="search" placeholder="Poste (DC, MDC, AC)" style="width:95px;" />
      <select id="fm-m-status">
        <option value="disponible">disponible</option>
        <option value="incertain">incertain</option>
        <option value="blesse">blesse</option>
      </select>
      <button id="fm-m-add-p" type="button">Ajouter joueur</button>
      <input id="fm-m-min" type="number" min="0" max="130" value="75" style="width:70px;" />
      <input id="fm-m-ev" type="search" placeholder="Événement / clip" />
      <button id="fm-m-add-e" type="button" class="secondary">Ajouter événement</button>
    </div>
  `;
  board.appendChild(manualPanel);
  btnManual.addEventListener("click", () => {
    manualPanel.style.display = manualPanel.style.display === "none" ? "block" : "none";
  });

  manualPanel.querySelector("#fm-m-add-p").addEventListener("click", () => {
    const nEl = manualPanel.querySelector("#fm-m-name");
    const pEl = manualPanel.querySelector("#fm-m-pos");
    const sEl = manualPanel.querySelector("#fm-m-status");
    const fullName = (nEl.value || "").trim();
    if (!fullName) return;
    const next = JSON.parse(JSON.stringify(data));
    next.players = Array.isArray(next.players) ? next.players : [];
    next.players.push({
      club_id: next.club_id || "club_manuel",
      player_id: `man_${Date.now()}`,
      full_name: fullName,
      primary_position: ((pEl.value || "MC").trim() || "MC").toUpperCase(),
      status: sEl.value || "disponible",
      minutes_14d: 180,
      workload_index: 76.0,
      playstyle: "saisie_manuelle",
      weakest_criterion: "endurance_fraicheur",
      ratings: { technique: 79, tactique: 79, physique: 78, endurance_fraicheur: 76 },
      individual_training_plan: "Suivi manuel paramétré."
    });
    nEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Joueur ajouté : ${fullName}`);
  });

  manualPanel.querySelector("#fm-m-add-e").addEventListener("click", () => {
    const mEl = manualPanel.querySelector("#fm-m-min");
    const eEl = manualPanel.querySelector("#fm-m-ev");
    const cat = (eEl.value || "").trim();
    if (!cat) return;
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_manuel",
      event_id: `ev_${Date.now()}`,
      session_id: "session_manuelle",
      match_minute: Number(mEl.value || 0),
      category: cat,
      zone_tag: "axe_central",
      confidence_weight: 0.9
    });
    eEl.value = "";
    applyPayload(next, "saisie_manuelle");
    setText("action-feedback", `Événement ajouté : ${cat}`);
  });

  // Panneau Vidéo & Marqueur temporel
  const videoPanel = document.createElement("div");
  videoPanel.style.display = "none";
  videoPanel.style.marginTop = "8px";
  videoPanel.style.padding = "8px";
  videoPanel.style.border = "1px solid var(--border)";
  videoPanel.style.borderRadius = "8px";
  videoPanel.innerHTML = `
    <div style="display:flex;flex-wrap:wrap;gap:6px;align-items:center;">
      <input id="fm-v-file" type="file" accept="video/*" />
      <input id="fm-v-start" type="number" min="0" value="0" style="width:74px;" title="Début (s)" />
      <input id="fm-v-end" type="number" min="1" value="15" style="width:74px;" title="Fin (s)" />
      <button id="fm-v-jump" type="button" class="secondary">Lire séquence</button>
      <button id="fm-v-save" type="button">Enregistrer clip</button>
    </div>
    <video id="fm-v-player" controls style="width:100%;max-height:220px;margin-top:8px;"></video>
  `;
  board.appendChild(videoPanel);
  btnVideo.addEventListener("click", () => {
    videoPanel.style.display = videoPanel.style.display === "none" ? "block" : "none";
  });

  const vFile = videoPanel.querySelector("#fm-v-file");
  const vPlayer = videoPanel.querySelector("#fm-v-player");
  vFile.addEventListener("change", () => {
    const f = vFile.files && vFile.files[0];
    if (!f) return;
    vPlayer.src = URL.createObjectURL(f);
    vPlayer.play().catch(() => {});
  });
  videoPanel.querySelector("#fm-v-jump").addEventListener("click", () => {
    const s = Math.max(0, Number(videoPanel.querySelector("#fm-v-start").value || 0));
    if (!vPlayer.src) return;
    vPlayer.currentTime = s;
    vPlayer.play().catch(() => {});
  });
  videoPanel.querySelector("#fm-v-save").addEventListener("click", () => {
    const s = Math.max(0, Number(videoPanel.querySelector("#fm-v-start").value || 0));
    const e = Math.max(s + 1, Number(videoPanel.querySelector("#fm-v-end").value || s + 15));
    const next = JSON.parse(JSON.stringify(data));
    next.events = Array.isArray(next.events) ? next.events : [];
    next.events.push({
      club_id: next.club_id || "club_video",
      event_id: `clip_${Date.now()}`,
      session_id: "session_video",
      match_minute: Math.floor(s / 60),
      category: `clip_video [${s}s-${e}s]`,
      zone_tag: "clip_video",
      start_sec: s,
      end_sec: e,
      confidence_weight: 0.9
    });
    applyPayload(next, "video_marker");
    setText("action-feedback", `Marqueur clip enregistré [${s}s-${e}s].`);
  });

  // Grille effectif dense 2 colonnes style Football Manager
  const gridWrap = document.createElement("div");
  gridWrap.style.display = "grid";
  gridWrap.style.gridTemplateColumns = "repeat(auto-fit, minmax(280px, 1fr))";
  gridWrap.style.gap = "8px";
  gridWrap.style.marginTop = "10px";

  const makeTable = (rows) => {
    const tbl = document.createElement("table");
    tbl.style.width = "100%";
    tbl.style.borderCollapse = "collapse";
    tbl.style.fontSize = "0.78rem";
    tbl.innerHTML = `
      <thead>
        <tr style="text-align:left;border-bottom:1px solid var(--border);color:var(--muted);">
          <th style="padding:4px;">Rôle</th>
          <th style="padding:4px;">Joueur</th>
          <th style="padding:4px;">Poste</th>
          <th style="padding:4px;">Charge</th>
        </tr>
      </thead>
      <tbody></tbody>
    `;
    const tb = tbl.querySelector("tbody");
    rows.forEach((p, i) => {
      const slotCode = i < 9 ? slots[i] : `R${i - 8}`;
      const st = String((p && p.status) || "disponible");
      const dot = st === "blesse" ? "🔴" : st === "incertain" ? "🟠" : "🟢";
      const tr = document.createElement("tr");
      tr.style.borderBottom = "1px solid var(--border)";
      tr.innerHTML = `
        <td style="padding:4px;"><span style="background:#0284c7;color:#fff;padding:1px 5px;border-radius:4px;font-weight:700;">${slotCode}</span></td>
        <td style="padding:4px;">${dot} ${String((p && p.full_name) || (p && p.player_id) || "")}</td>
        <td style="padding:4px;"><strong>${String((p && p.primary_position) || "GEN")}</strong></td>
        <td style="padding:4px;">${Number((p && p.workload_index) || 0)}</td>
      `;
      tb.appendChild(tr);
    });
    return tbl;
  };

  if (!players.length) {
    const emptyNote = document.createElement("div");
    emptyNote.className = "item-note";
    emptyNote.textContent = "Aucun joueur dans l état courant (Point zéro actif ou effectif vide).";
    gridWrap.appendChild(emptyNote);
  } else {
    const half = Math.ceil(players.length / 2);
    gridWrap.appendChild(makeTable(players.slice(0, half)));
    gridWrap.appendChild(makeTable(players.slice(half, 40)));
  }

  board.appendChild(gridWrap);
}

function rerenderCurrentPayload() {
  const data = currentPayload && typeof currentPayload === "object" ? currentPayload : FALLBACK_PAYLOAD;
  const filters = getFilterState();
  const clubCountryMap = buildClubCountryMap(data);

  const allPlayers = Array.isArray(data.players) ? data.players : [];
  const allSessions = Array.isArray(data.sessions) ? data.sessions : [];
  const allEvents = Array.isArray(data.events) ? data.events : [];
  const allGaps = Array.isArray(data.gaps)
    ? data.gaps.slice(0, MAX_RENDERED_ITEMS).map((item, idx) => normalizeGapItem(item, idx))
    : [];
  const allCandidates = Array.isArray(data.candidates) ? data.candidates : [];

  const baseFilteredSessions = allSessions.filter((s) => {
    if (!matchesCaseClub(s && s.club_id, filters.caseClub)) return false;
    if (!matchesCountry(s && s.club_id, filters.country, clubCountryMap, `${s.session_id || ""} ${s.opponent_or_focus || ""}`)) return false;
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
    if (!matchesCountry(p && p.club_id, filters.country, clubCountryMap, `${p.player_id || ""} ${p.full_name || ""}`)) return false;
    const posOk = filters.position === "ALL" || String(p.primary_position || "").toUpperCase().includes(filters.position);
    const normStatus = normalizePlayerStatus(p.status);
    const statusOk = filters.status === "all" || normStatus === filters.status;
    const label = `${p.full_name || ""} ${p.primary_position || ""} ${normStatus} ${p.playstyle || ""}`;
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
    if (!matchesCountry(g && g.club_id, filters.country, clubCountryMap, `${g.gap_id || ""} ${g.title || ""}`)) return false;
    const sevOk = filters.severity === "ALL" || g.severity === filters.severity;
    const posOk = filters.position === "ALL" || g.target_position.includes(filters.position);
    const recOk =
      filters.recruitmentNeeded === "all" ||
      (filters.recruitmentNeeded === "true" && g.recruitment_needed) ||
      (filters.recruitmentNeeded === "false" && !g.recruitment_needed);
    const label = `${g.gap_id} ${g.title} ${g.target_position} ${g.collective_training_plan} ${g.severity}`;
    return sevOk && posOk && recOk && matchesQuery(label, filters.query);
  });

  const filteredGaps = sortGapsBySeverity(baseFilteredGaps, filters.sortSeverity);

  const baseFilteredEvents = allEvents.filter((e) => {
    if (!matchesCaseClub(e && e.club_id, filters.caseClub)) return false;
    if (!matchesCountry(e && e.club_id, filters.country, clubCountryMap, `${e.event_id || ""} ${e.zone_tag || ""}`)) return false;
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

  const scopeLabel = filters.country !== "all"
    ? `${filters.country}`
    : (filters.caseClub !== "all" ? filters.caseClub : (data.club_id || "default_club"));

  setText("meta-club", scopeLabel);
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

  updateBillingSummary(data, filters.caseClub, filters.country);

  renderCards("list-sessions", filteredSessions, buildSessionCard);
  renderCards("list-players", displayedPlayers, buildPlayerCard);
  renderCards("list-gaps", filteredGaps, buildGapCard);
  renderCards("list-events", filteredEvents, buildEventCard);
  renderCards("list-candidates", filteredCandidates, buildCandidateCard);

  syncActionSelectors(filteredGaps, filteredCandidates);
  renderFmMatrixBoard(data);
  ensureFmWorkspacePanel(data);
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
    const dosage = getPlayerDosage(p);
    if (check.isAlert) {
      alertLines.push(
        `- ${p.full_name || p.player_id} (${p.primary_position || "GEN"}) : ${check.reasons.join(", ")} · Dosage: ${dosage.duration_minutes}m / ${dosage.sets_x_reps} [${dosage.tracking_status}]`
      );
    }
  }

  const targetedGaps = [];
  for (const g of gaps) {
    if (g.recruitment_needed) {
      targetedGaps.push(`- [${g.gap_id}] ${g.title} (${g.target_position}) -> Plan: ${g.collective_training_plan}`);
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


function buildClubReportMarkdownFromPayload(payload) {
  const data = payload && typeof payload === "object" ? payload : {};
  const clubId = String(data.club_id || "default_club");
  const players = Array.isArray(data.players) ? data.players.slice(0, 100) : [];
  const gaps = Array.isArray(data.gaps) ? data.gaps.slice(0, 100) : [];
  const candidates = Array.isArray(data.candidates) ? data.candidates.slice(0, 100) : [];

  const lines = [
    `# Rapport Club — ${clubId}`,
    `- Généré (UTC) : ${new Date().toISOString()}`,
    `- Effectif analysé : ${players.length}`,
    `- Lacunes identifiées : ${gaps.length}`,
    `- Candidats scouting : ${candidates.length}`,
    "",
    "## Effectif & Charge (14j)"
  ];

  players.forEach((p) => {
    if (!p || typeof p !== "object") return;
    lines.push(
      `- **${p.full_name || p.player_id || "Joueur"}** (${p.primary_position || "GEN"}) — 14j: ${p.minutes_14d ?? 0} min | Charge: ${p.workload_index ?? 0}/100`
    );
  });

  lines.push("", "## Lacunes & Recrutement");
  gaps.forEach((g) => {
    if (!g || typeof g !== "object") return;
    lines.push(
      `- **[${String(g.severity || "modere").toUpperCase()}] ${g.title || g.gap_id || "Lacune"}** — Poste: ${g.target_position || "GEN"} | Recrutement: ${g.recruitment_needed ? "Oui" : "Non"}`
    );
  });

  lines.push("", "## Candidats Scouting");
  candidates.forEach((c) => {
    if (!c || typeof c !== "object") return;
    lines.push(
      `- **${c.full_name || c.candidate_id || "Candidat"}** (${c.position || "GEN"}) — Fit score: ${c.fit_score ?? 0}/100`
    );
  });

  return lines.join("\n") + "\n";
}

function exportClubReportMarkdown() {
  const club = String((currentPayload && currentPayload.club_id) || "pilot_club").replace(/[^a-zA-Z0-9_-]/g, "_");
  const stamp = new Date().toISOString().replace(/[:.]/g, "-");
  const mdText = buildClubReportMarkdownFromPayload(currentPayload);
  const blob = new Blob([mdText], { type: "text/markdown;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = `${club}_club_report_${stamp}.md`;
  document.body.appendChild(a);
  a.click();
  document.body.removeChild(a);
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  setText("action-feedback", `Export Rapport MD généré : ${a.download}`);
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

function applyPresetKey(presetKey) {
  const key = String(presetKey || "rsc_anderlecht").trim().toLowerCase();
  const chosen = PRESET_PAYLOADS[key] || FALLBACK_PAYLOAD;
  const cloned = JSON.parse(JSON.stringify(chosen));
  cloned.generated_at_utc = new Date().toISOString();
  applyPayload(cloned, `preset: ${key}`);
  setText("action-feedback", `Preset chargé : ${key} (${cloned.club_id || "club"}).`);
}

async function loadDefaultPayload() {
  try {
    const resp = await fetch("../public/data/delegal_sport_latest.json", { cache: "no-store" });
    if (!resp.ok) {
      applyPayload(FALLBACK_PAYLOAD, "preset: atletico_nacional");
      return;
    }
    const json = await resp.json();
    applyPayload(json, "./public/data/delegal_sport_latest.json");
  } catch (_err) {
    applyPayload(FALLBACK_PAYLOAD, "preset: atletico_nacional");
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

  const btnApplyPreset = document.getElementById("btn-apply-preset");
  const presetSelect = document.getElementById("preset-scenario-select");
  if (btnApplyPreset && presetSelect) {
    btnApplyPreset.addEventListener("click", () => {
      applyPresetKey(presetSelect.value);
    });
    presetSelect.addEventListener("change", () => {
      applyPresetKey(presetSelect.value);
    });
  }

  for (const ctrlId of ["filter-country", "filter-case-club", "filter-position", "filter-status", "filter-candidate-status", "sort-workload", "sort-fit", "sort-severity", "sort-event-minute", "sort-session-date", "filter-event-zone", "filter-event-category", "filter-session-type", "filter-session-has-video", "filter-severity", "filter-recruitment-needed", "filter-query", "filter-alerts-only"]) {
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
        setText("action-feedback", `Lacune ${found.gap_id} marquée "recrutement_needed=true" — Plan: ${found.collective_training_plan}`);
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

  const btnExportReportMd = document.getElementById("btn-export-report-md");
  if (btnExportReportMd) {
    btnExportReportMd.addEventListener("click", exportClubReportMarkdown);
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

(function delegalInitTeamDbBridge() {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  function setStatus(msg) {
    const el = document.getElementById("team-loader-status");
    if (el) el.textContent = msg;
  }
  async function fetchJsonTry(paths) {
    for (const u of paths) {
      try {
        const r = await fetch(u, { cache: "no-store" });
        if (r.ok) return await r.json();
      } catch (_e) {}
    }
    return null;
  }
  function parseCsvText(text) {
    const lines = text.split(/\r?\n/).filter((l) => l.trim().length > 0);
    if (lines.length < 2) return [];
    const headers = lines[0].split(",").map((h) => h.trim());
    return lines.slice(1).map((line, i) => {
      const cols = line.split(",").map((c) => c.trim());
      const row = {};
      headers.forEach((h, idx) => { row[h] = cols[idx] || ""; });
      return {
        player_id: row.player_id || `csv_${i + 1}`,
        club_id: row.club_id || "imported_team",
        full_name: row.full_name || row.name || `Joueur ${i + 1}`,
        primary_position: row.primary_position || row.position || "MC",
        status: row.status || "disponible",
        minutes_14d: Number(row.minutes_14d || 0),
        workload_index: Number(row.workload_index || 70),
        source: "local_csv_import",
      };
    });
  }
  window.addEventListener("DOMContentLoaded", async () => {
    const sel = document.getElementById("team-catalog-select");
    const btnDb = document.getElementById("btn-load-opponent-db");
    const fileInp = document.getElementById("team-file-input");
    const latest = await fetchJsonTry(["../public/data/delegal_sport_latest.json", "./public/data/delegal_sport_latest.json"]);
    const opp = await fetchJsonTry(["../public/data/opponent_scouting_latest.json", "./public/data/opponent_scouting_latest.json"]);
    const teams = (latest && Array.isArray(latest.available_teams) && latest.available_teams.length)
      ? latest.available_teams
      : (opp && Array.isArray(opp.teams_catalog) ? opp.teams_catalog : []);
    if (sel && teams.length) {
      teams.forEach((t) => {
        const opt = document.createElement("option");
        opt.value = t.club_id || t.club_name;
        opt.textContent = `${t.club_name || t.club_id} (${t.players_count || 0})`;
        sel.appendChild(opt);
      });
    }
    if (latest && Array.isArray(latest.players)) {
      const kpiP = document.getElementById("kpi-players");
      if (kpiP && Number(kpiP.textContent || "0") < latest.players.length) {
        kpiP.textContent = String(latest.players.length);
      }
      setStatus(`Catalogue chargé: ${latest.players.length} joueurs`);
    }
    if (btnDb) {
      btnDb.addEventListener("click", async () => {
        const data = await fetchJsonTry(["../public/data/opponent_scouting_latest.json", "./public/data/opponent_scouting_latest.json"]);
        if (!data) { setStatus("DB adversaires indisponible"); return; }
        const count = (data.totals && data.totals.players) || 0;
        setStatus(`DB adversaires: ${count} joueurs, ${(data.opponents || []).length} matchs`);
      });
    }
    if (fileInp) {
      fileInp.addEventListener("change", async (ev) => {
        const f = ev.target && ev.target.files && ev.target.files[0];
        if (!f) return;
        const txt = await f.text();
        if (f.name.toLowerCase().endsWith(".json")) {
          const obj = JSON.parse(txt);
          const n = Array.isArray(obj.players) ? obj.players.length : 0;
          setStatus(`JSON chargé (${f.name}): ${n} joueurs`);
        } else {
          const rows = parseCsvText(txt);
          setStatus(`CSV chargé (${f.name}): ${rows.length} joueurs`);
        }
      });
    }
  });
})();
;(function () {
  if (typeof window === "undefined" || typeof document === "undefined") return;
  if (window.__DELEGAL_FM_WIRED__) return;
  window.__DELEGAL_FM_WIRED__ = true;

  const DATA_CANDIDATES = [
    "../public/data/delegal_sport_latest.json",
    "../../public/data/delegal_sport_latest.json",
    "./public/data/delegal_sport_latest.json"
  ];
  const OPP_CANDIDATES = [
    "../public/data/opponent_scouting_latest.json",
    "../../public/data/opponent_scouting_latest.json",
    "./public/data/opponent_scouting_latest.json"
  ];

  async function fetchFirstJson(urls) {
    for (const u of urls) {
      try {
        const res = await fetch(u, { cache: "no-store" });
        if (res.ok) return await res.json();
      } catch (_err) {}
    }
    return null;
  }

  function esc(v) {
    return String(v ?? "").replace(/[&<>"']/g, (c) => ({
      "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    }[c]));
  }

  function normalizePlayer(p, idx, fallbackClub) {
    return {
      player_id: p.player_id || p.id || `p_${idx + 1}`,
      club_id: p.club_id || fallbackClub || "atletico_nacional",
      full_name: p.full_name || p.name || p.player_id || `Joueur ${idx + 1}`,
      primary_position: p.primary_position || p.position || "MC",
      status: p.status || "disponible",
      minutes_14d: Number(p.minutes_14d ?? 0),
      workload_index: Number(p.workload_index ?? 70),
      source: p.source || "delegal_sport_latest"
    };
  }

  function renderFmRoster(players, label) {
    const kpiPlayers = document.getElementById("kpi-players");
    if (kpiPlayers) kpiPlayers.textContent = String(players.length);

    const statusEl = document.getElementById("team-loader-status");
    if (statusEl) statusEl.textContent = `${label} · ${players.length} joueurs`;

    const tbodies = Array.from(document.querySelectorAll("tbody"));
    const rosterTbody = tbodies.find((tb) => tb.closest("table")) || null;
    if (rosterTbody && players.length > 0) {
      rosterTbody.innerHTML = players.slice(0, 60).map((p) => (
        "<tr>"
        + `<td>${esc(p.primary_position)}</td>`
        + `<td>${esc(p.full_name)}</td>`
        + `<td>${esc(p.status)}</td>`
        + `<td>${esc(p.minutes_14d)}</td>`
        + `<td>${esc(p.workload_index)}</td>`
        + "</tr>"
      )).join("");
    }
  }

  function parseCsvRoster(text, fallbackClub) {
    const lines = text.split(/\r?\n/).filter((l) => l.trim().length > 0);
    if (lines.length < 2) return [];
    const headers = lines[0].split(",").map((h) => h.trim());
    return lines.slice(1).map((line, i) => {
      const cols = line.split(",").map((c) => c.trim());
      const row = {};
      headers.forEach((h, idx) => { row[h] = cols[idx] || ""; });
      return normalizePlayer({
        player_id: row.player_id,
        club_id: row.club_id || fallbackClub,
        full_name: row.full_name || row.name,
        primary_position: row.primary_position || row.position,
        status: row.status,
        minutes_14d: row.minutes_14d,
        workload_index: row.workload_index,
        source: "local_csv_import"
      }, i, fallbackClub);
    });
  }

  window.addEventListener("DOMContentLoaded", async () => {
    const latest = await fetchFirstJson(DATA_CANDIDATES);
    const opp = await fetchFirstJson(OPP_CANDIDATES);

    const sel = document.getElementById("team-catalog-select");
    const btnDb = document.getElementById("btn-load-opponent-db");
    const fileInp = document.getElementById("team-file-input");

    const teams = (latest && Array.isArray(latest.available_teams) && latest.available_teams.length)
      ? latest.available_teams
      : ((opp && Array.isArray(opp.teams_catalog)) ? opp.teams_catalog : []);

    if (sel && teams.length > 0) {
      const seen = new Set(Array.from(sel.options).map((o) => o.value));
      teams.forEach((t) => {
        const key = String(t.club_id || t.club_name || "");
        if (!key || seen.has(key)) return;
        seen.add(key);
        const opt = document.createElement("option");
        opt.value = key;
        opt.textContent = `${t.club_name || key} (${t.players_count || (t.players || []).length})`;
        sel.appendChild(opt);
      });
    }

    const baseClub = (latest && latest.club_id) || "atletico_nacional";
    const basePlayers = ((latest && Array.isArray(latest.players)) ? latest.players : [])
      .map((p, i) => normalizePlayer(p, i, baseClub));

    if (basePlayers.length > 0) {
      renderFmRoster(basePlayers, `Catalogue ${baseClub}`);
    }

    if (sel) {
      sel.addEventListener("change", () => {
        if (sel.value === "active") {
          renderFmRoster(basePlayers, `Catalogue ${baseClub}`);
          return;
        }
        const team = teams.find((t) => String(t.club_id || t.club_name) === sel.value);
        const list = ((team && team.players) || []).map((p, i) => normalizePlayer(p, i, sel.value));
        renderFmRoster(list, `Équipe ${sel.value}`);
      });
    }

    if (btnDb) {
      btnDb.addEventListener("click", async () => {
        const dbData = opp || await fetchFirstJson(OPP_CANDIDATES);
        const opps = (dbData && Array.isArray(dbData.opponents)) ? dbData.opponents : [];
        const merged = [];
        opps.forEach((o) => {
          const cid = o.opponent_club_id || o.opponent_name || "adversaire";
          (o.players || []).forEach((p, i) => merged.push(normalizePlayer({ ...p, club_id: cid, source: "sqlite_wal" }, i, cid)));
        });
        renderFmRoster(merged, `DB Adversaires (${opps.length} matchs)`);
      });
    }

    if (fileInp) {
      fileInp.addEventListener("change", async (ev) => {
        const f = ev.target && ev.target.files && ev.target.files[0];
        if (!f) return;
        const txt = await f.text();
        if (f.name.toLowerCase().endsWith(".json")) {
          const parsed = JSON.parse(txt);
          const arr = Array.isArray(parsed) ? parsed : (parsed.players || []);
          renderFmRoster(arr.map((p, i) => normalizePlayer(p, i, "import_json")), `JSON ${f.name}`);
        } else {
          renderFmRoster(parseCsvRoster(txt, "import_csv"), `CSV ${f.name}`);
        }
      });
    }
  });
})();
