from __future__ import annotations

import json
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

MAX_DOCS = 100


def utc_now_iso() -> str:
  return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def write_text_atomic(target_path: Path, content: str) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(content, encoding="utf-8")
  tmp_path.replace(target_path)


def write_json_atomic(target_path: Path, payload: dict[str, Any]) -> None:
  target_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_path = target_path.with_name(f"{target_path.name}.tmp")
  tmp_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
  tmp_path.replace(target_path)


def collect_audit_documents(data_dir: Path) -> list[dict[str, Any]]:
  if not data_dir.exists() or not data_dir.is_dir():
    return []

  patterns = [
      "audit_dossier_*_latest.md",
      "benchmark_*_latest.md",
      "club_comparison_latest.md",
      "club_report_latest.md",
  ]
  seen: set[Path] = set()
  candidates: list[Path] = []
  for pat in patterns:
    for p in sorted(data_dir.glob(pat)):
      if p not in seen and p.is_file():
        seen.add(p)
        candidates.append(p)
      if len(candidates) >= MAX_DOCS:
        break
    if len(candidates) >= MAX_DOCS:
      break

  docs: list[dict[str, Any]] = []
  for p in candidates[:MAX_DOCS]:
    try:
      raw = p.read_text(encoding="utf-8")
      first_line = ""
      for line in raw.splitlines():
        s = line.strip()
        if s:
          first_line = s.lstrip("#").strip()
          break
      docs.append(
          {
              "filename": p.name,
              "title": first_line or p.stem,
              "bytes": len(raw.encode("utf-8")),
              "lines": len(raw.splitlines()),
          }
      )
    except Exception:
      continue

  return docs


def build_index_markdown(docs: list[dict[str, Any]]) -> str:
  lines = [
      "# Index des Dossiers d'Audit & Benchmarks — DeLegal Sport",
      f"- Généré (UTC) : {utc_now_iso()}",
      f"- Documents indexés : {len(docs)}",
      "",
      "## Livrables disponibles",
  ]
  if not docs:
    lines.append("- Aucun dossier Markdown détecté dans `web_delegal/public/data/`.")
  else:
    for d in docs[:MAX_DOCS]:
      lines.append(
          f"- **{d.get('filename')}** — *{d.get('title')}* ({d.get('lines', 0)} lignes, {d.get('bytes', 0)} octets)"
      )
  lines.append("")
  return "\n".join(lines)


def main() -> int:
  repo_arg = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path.cwd().resolve()
  data_dir = repo_arg / "web_delegal" / "public" / "data"
  data_dir.mkdir(parents=True, exist_ok=True)

  docs = collect_audit_documents(data_dir)
  md_content = build_index_markdown(docs)
  json_payload = {
      "schema_version": "1.0.0",
      "generated_at_utc": utc_now_iso(),
      "documents_count": len(docs),
      "documents": docs,
  }

  write_text_atomic(data_dir / "audit_index_latest.md", md_content)
  write_json_atomic(data_dir / "audit_index_latest.json", json_payload)
  print(f"OK: index d'audit mis à jour -> {len(docs)} document(s)")
  return 0


if __name__ == "__main__":
  raise SystemExit(main())
