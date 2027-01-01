"""The deploy image carries every content folder the importer reads in production (F108).

F107's figures were committed but missing from the image, so the live sync built the sets without them. Bundles are
written only by a hand-run import (--write-bundles), never in the image.
"""

import re

from app.importer.paths import content_dir

DOCKERFILE = content_dir().parent / "infra" / "deploy" / "Dockerfile"
READ_IN_PRODUCTION = {"catalog", "universities", "figures", "file_papers"}


def test_the_image_copies_every_content_folder_the_importer_reads() -> None:
    copied = set(re.findall(r"^COPY content/([a-z_]+) /repo/content/\1\s*$", DOCKERFILE.read_text(), re.M))
    assert copied >= READ_IN_PRODUCTION, sorted(READ_IN_PRODUCTION - copied)


def test_every_content_folder_the_importer_names_is_known_here() -> None:
    """Finds only folders written as `content_dir() / "<name>"`, as paths.py does.

    A content path built another way would slip through.
    """
    names = set()
    for path in (content_dir().parent / "apps" / "backend" / "app").rglob("*.py"):
        names |= set(re.findall(r'content_dir\(\) / "([a-z_]+)"', path.read_text(encoding="utf-8")))
    assert names - {"bundles"} <= READ_IN_PRODUCTION, sorted(names - READ_IN_PRODUCTION - {"bundles"})
