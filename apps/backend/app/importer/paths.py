"""Repository paths the importer reads and writes.

The importer needs `content/` (the catalogue files, the university guide and the figures): a repo checkout, or an
image that copies `content/catalog`, `content/universities` and `content/figures` like infra/deploy/Dockerfile does for
course-service's Import now (F088). apps/backend/Dockerfile ships only `app/`, so
there a run stops with ContentDirNotFoundError's ERROR/WHY/FIX. Paths are resolved when first used, so importing this
module never fails.
"""

from functools import cache
from pathlib import Path


class ContentDirNotFoundError(RuntimeError):
    pass


@cache
def content_dir() -> Path:
    for parent in Path(__file__).resolve().parents:
        candidate = parent / "content" / "catalog"
        if candidate.is_dir():
            return parent / "content"
    raise ContentDirNotFoundError(
        "ERROR  content/catalog not found above app/importer\n"
        "WHY    The importer reads content/ from a repo checkout; the course-service image ships only app/.\n"
        "FIX    Run it from the repo: cd apps/backend && uv run python -m app.importer ..."
    )


def subjects_file() -> Path:
    return content_dir() / "catalog" / "subjects.json"


def demo_sets_file() -> Path:
    return content_dir() / "catalog" / "demo_sets.json"


def course_titles_file() -> Path:
    return content_dir() / "catalog" / "course_titles.json"


def not_scored_file() -> Path:
    return content_dir() / "catalog" / "not_scored.json"


def bank_same_tests_file() -> Path:
    return content_dir() / "catalog" / "bank_same_tests.json"


def open_stem_words_file() -> Path:
    return content_dir() / "catalog" / "open_stem_words.json"


def figures_dir() -> Path:
    return content_dir() / "figures"


def old_format_file() -> Path:
    return content_dir() / "catalog" / "old_format.json"


def bundles_dir() -> Path:
    return content_dir() / "bundles"


def file_papers_file() -> Path:
    return content_dir() / "catalog" / "file_papers.json"


def file_papers_dir() -> Path:
    return content_dir() / "file_papers"


def universities_dir() -> Path:
    return content_dir() / "universities"
