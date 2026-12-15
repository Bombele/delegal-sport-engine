const MAX_RENDERED_ITEMS = 100;

const FALLBACK_PAYLOAD = {
  schema_version: "1.0.0",
  generated_at_utc: "2026-12-14T00:00:00Z",
  club_id: "pilot_club",
  players: [
    {
      player_id: "p_01",
      full_name: "Joueur Démo 1",
      primary_position: "DC",
      status: "disponible",
      minutes_14d: 180,
      workload_index: 68.0
    }
  ],
  sessions: [
    {
      session_id: "s_01",
      session_type: "match",
      date_iso: "2026-12-10",
      opponent_or_focus: "Match Pilote",
      has_video: false,
      source_type: "staff_match_review_no_video",
      confidence_weight: 0.65
    }
  ],
  events: [
    {
      event_id: "e_01",
      session_id: "s_01",
      match_minute: 82,
      category: "but_encaisse",
      zone_tag: "axe_central",
      confidence_weight: 0.65
    }
  ],
  gaps: [
    {
      gap_id: "g_01",
      domain: "tactique",
      severity: "modere",
      title: "Fin de match (>= 75e min) à sécuriser",
      evidence_count: 3,
      confidence_score: 0.75,
      target_position: "DEF/MIL",
      training_action: "Séquences bloc bas sous fatigue.",
      recruitment_needed: false
    }
  ],
  candidates: [
    {
      candidate_id: "c_01",
      full_name: "Profil Cible 1",
      position: "DC",
      current_club_or_level: "Provincial",
      fit_score: 78.5,
      status: "a_evaluer"
    }
  ]
};

function setText(id, val) {
  const el = document.getElementById(id);
  if (el) {
    el.textContent = String(val);
  }
}

function renderList(containerId, items, formatter) {
  const ul = document.getElementById(containerId);
  if (!ul) return;
  ul.innerHTML = "";
  const bounded = Array.isArray(items) ? items.slice(0, MAX_RENDERED_ITEMS) : [];
  if (bounded.length === 0) {
    const li = document.createElement("li");
    li.textContent = "Aucun élément enregistré.";
    ul.appendChild(li);
    return;
  }
  for (const item of bounded) {
    const li = document.createElement("li");
    li.textContent = formatter(item);
    ul.appendChild(li);
  }
}

function applyPayload(payload, sourceLabel) {
  const data = payload && typeof payload === "object" ? payload : FALLBACK_PAYLOAD;
  const players = Array.isArray(data.players) ? data.players : [];
  const sessions = Array.isArray(data.sessions) ? data.sessions : [];
  const events = Array.isArray(data.events) ? data.events : [];
  const gaps = Array.isArray(data.gaps) ? data.gaps : [];
  const candidates = Array.isArray(data.candidates) ? data.candidates : [];

  setText("meta-club", data.club_id || "default_club");
  setText("meta-source", sourceLabel || "payload");
  setText("kpi-players", players.length);
  setText("kpi-sessions", sessions.length);
  setText("kpi-events", events.length);
  setText("kpi-gaps", gaps.length);

  renderList("list-gaps", gaps, (g) =>
    `[${String(g.severity || "").toUpperCase()}] ${g.title || g.gap_id} — Poste: ${g.target_position || "GEN"} | Action: ${g.training_action || "-"}`
  );

  renderList("list-events", events, (e) =>
    `${e.match_minute || 0}' | ${e.category || "event"} | Zone: ${e.zone_tag || "-"} | Conf: ${e.confidence_weight ?? "-"}`
  );

  renderList("list-candidates", candidates, (c) =>
    `${c.full_name || c.candidate_id} (${c.position || "GEN"}) — Score: ${c.fit_score ?? 0}/100 [${c.status || ""}]`
  );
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
        vidMeta.textContent = `Fichier chargé : ${file.name} (${sizeMb} Mo). Pour extraire les keyframes/événements, placez-le dans data/incoming/matches/ et lancez src/pipeline/runner.py.`;
      }
    });
  }
}

document.addEventListener("DOMContentLoaded", () => {
  bindControls();
  loadDefaultPayload();
});
