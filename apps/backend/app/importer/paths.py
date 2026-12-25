"""Repository paths the importer reads and writes.

The importer runs from a repo checkout (it needs `content/`), never inside the course-service image, which ships only
`app/`. Paths are resolved when first used, so importing this module never fails.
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


def bundles_dir() -> Path:
    return content_dir() / "bundles"


def universities_dir() -> Path:
    return content_dir() / "universities"
