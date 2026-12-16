#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
KEEP_COUNT="${2:-6}"
DATA_DIR="$REPO_DIR/web_delegal/public/data"
ARCHIVE_DIR="$DATA_DIR/.archive_reports"

if [ ! -d "$DATA_DIR" ]; then
  echo "INFO: aucun répertoire de données trouvé dans $DATA_DIR"
  exit 0
fi

find "$REPO_DIR" -name "*.tmp" -type f -delete

mkdir -p "$ARCHIVE_DIR"

python3 - <<'PY_ROTATE_REPORTS' "$DATA_DIR" "$ARCHIVE_DIR" "$KEEP_COUNT"
from pathlib import Path
import shutil
import sys

data_dir = Path(sys.argv[1])
archive_dir = Path(sys.argv[2])
try:
  keep_n = max(1, min(50, int(sys.argv[3])))
except ValueError:
  keep_n = 6

report_files: list[Path] = []
for pat in ("audit_dossier_*_latest.md", "benchmark_*_latest.md"):
  report_files.extend(data_dir.glob(pat))

report_files = sorted(
    [p for p in report_files if p.is_file()],
    key=lambda p: p.stat().st_mtime,
    reverse=True,
)

archived = 0
for old_path in report_files[keep_n:]:
  dest = archive_dir / old_path.name
  shutil.move(str(old_path), str(dest))
  archived += 1

print(f"OK: rotation rapports terminée (conservés={min(len(report_files), keep_n)}, archivés={archived})")
PY_ROTATE_REPORTS

if [ -f "$REPO_DIR/src/scouting/audit_index_builder.py" ]; then
  PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/src/scouting/audit_index_builder.py" "$REPO_DIR"
fi

if [ -f "$REPO_DIR/scripts/check_ecosystem_health.py" ]; then
  PYTHONPATH="$REPO_DIR" python3 "$REPO_DIR/scripts/check_ecosystem_health.py" "$REPO_DIR"
fi
