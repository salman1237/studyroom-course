"""Repository paths the importer reads and writes. The importer runs from a repo checkout, not inside the container."""

from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
CONTENT_DIR = REPO_ROOT / "content"
SUBJECTS_FILE = CONTENT_DIR / "catalog" / "subjects.json"
