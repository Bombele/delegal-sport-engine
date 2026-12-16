from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_REPORT_CHARS = 50000


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_json_atomic(target_path: Path, data: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def export_bridge_bundle(repo_dir: Path) -> Path:
  data_dir = repo_dir / "web_delegal" / "public" / "data"
  payload_path = data_dir / "delegal_sport_latest.json"
  report_path = data_dir / "club_report_latest.md"
  out_bundle_path = data_dir / "bridge_export_latest.json"

  payload: dict[str, Any] = {}
  if payload_path.exists():
    loaded = json.loads(payload_path.read_text(encoding="utf-8"))
    if isinstance(loaded, dict):
      payload = loaded

  report_md = ""
  if report_path.exists():
    report_md = report_path.read_text(encoding="utf-8")[:MAX_REPORT_CHARS]

  bundle: dict[str, Any] = {
      "schema_version": "1.0.0",
      "exported_at_utc": utc_now_iso(),
      "club_id": str(payload.get("club_id") or "default_club"),
      "counts": {
          "players": len(payload.get("players", [])) if isinstance(payload.get("players"), list) else 0,
          "sessions": len(payload.get("sessions", [])) if isinstance(payload.get("sessions"), list) else 0,
          "events": len(payload.get("events", [])) if isinstance(payload.get("events"), list) else 0,
          "gaps": len(payload.get("gaps", [])) if isinstance(payload.get("gaps"), list) else 0,
          "candidates": len(payload.get("candidates", [])) if isinstance(payload.get("candidates"), list) else 0,
      },
      "payload": payload,
      "club_report_markdown": report_md,
  }

  write_json_atomic(out_bundle_path, bundle)
  return out_bundle_path


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  out_file = export_bridge_bundle(repo_arg)
  print(f"OK: bundle export pont généré -> {out_file}")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
