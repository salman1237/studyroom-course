"""F004: the initial migration creates every Data_Model §1 table, downgrades cleanly and matches the models."""

import asyncio
import re
from collections.abc import Iterator
from typing import Any

import pytest
from alembic import command
from alembic.autogenerate import compare_metadata
from alembic.runtime.migration import MigrationContext
from alembic.script import ScriptDirectory
from sqlalchemy import URL, CheckConstraint, inspect
from sqlalchemy.engine import Connection

from app.db_models import Base
from tests.db_utils import alembic_config, engine_for, ensure_database

DB = "course_test_migrations"
DATA_MODEL_TABLES = {
    "learner",
    "university",
    "course",
    "question_set",
    "question_set_release",
    "question",
    "attempt",
    "attempt_answer",
    "import_run",
}


def run_sync_on(url: URL, fn: Any) -> Any:
    async def go() -> Any:
        engine = engine_for(url)
        try:
            async with engine.connect() as conn:
                return await conn.run_sync(fn)
        finally:
            await engine.dispose()

    return asyncio.run(go())


def tables(url: URL) -> set[str]:
    return set(run_sync_on(url, lambda conn: inspect(conn).get_table_names())) - {"alembic_version"}


@pytest.fixture
def empty_db() -> Iterator[URL]:
    """`course_test_migrations` at base (no tables), left at base afterwards."""
    url = asyncio.run(ensure_database(DB))
    cfg = alembic_config(url)
    command.downgrade(cfg, "base")
    assert tables(url) == set(), "course_test_migrations has tables Alembic doesn't know; reset the compose volume"
    yield url
    command.downgrade(cfg, "base")


def test_upgrade_downgrade_upgrade(empty_db: URL) -> None:
    cfg = alembic_config(empty_db)
    command.upgrade(cfg, "head")
    assert tables(empty_db) == DATA_MODEL_TABLES
    command.downgrade(cfg, "base")
    assert tables(empty_db) == set()
    command.upgrade(cfg, "head")
    assert tables(empty_db) == DATA_MODEL_TABLES


def test_models_match_migrations(empty_db: URL) -> None:
    command.upgrade(alembic_config(empty_db), "head")

    def diff(conn: Connection) -> list[Any]:
        ctx = MigrationContext.configure(conn, opts={"compare_type": True, "compare_server_default": True})
        return list(compare_metadata(ctx, Base.metadata))

    assert run_sync_on(empty_db, diff) == []


def test_check_constraints_match_models(empty_db: URL) -> None:
    """Alembic's comparison ignores CHECK constraints, so compare their names and what each one allows."""
    command.upgrade(alembic_config(empty_db), "head")

    def db_checks(conn: Connection) -> dict[str, dict[str, str]]:
        insp = inspect(conn)
        return {
            t: {str(c["name"]): normalise(c["sqltext"]) for c in insp.get_check_constraints(t)}
            for t in DATA_MODEL_TABLES
        }

    in_db = run_sync_on(empty_db, db_checks)
    for table_name, table in Base.metadata.tables.items():
        expected = {str(c.name): str(c.sqltext) for c in table.constraints if isinstance(c, CheckConstraint)}
        assert set(in_db[table_name]) == set(expected), table_name
        for name, sql in expected.items():
            assert check_signature(in_db[table_name][name]) == check_signature(sql), (table_name, name)


def check_signature(sql: str) -> tuple[set[str], set[tuple[str, str, str]]]:
    """What a CHECK allows, independent of how Postgres re-renders it (`IN (...)` → `= ANY (ARRAY[...::text])`):
    the exact set of quoted literals, and every `column <op> number` comparison."""
    literals = set(re.findall(r"'([^']*)'", sql))
    comparisons = set(re.findall(r"(\w+)\s*(>=|<=|<>|!=|>|<|=)\s*(-?\d+(?:\.\d+)?)", sql))
    return literals, comparisons


def normalise(sql: str) -> str:
    return " ".join(sql.split())


def test_models_cover_the_data_model() -> None:
    assert set(Base.metadata.tables) == DATA_MODEL_TABLES


def test_one_head() -> None:
    script = ScriptDirectory.from_config(alembic_config(URL.create("postgresql+asyncpg")))
    assert len(script.get_heads()) == 1
