"""Test databases. The developer's `course` database is never touched.

Test databases are created when missing and kept between runs: per-test rollback keeps `course_test` clean, and the
migration test empties `course_test_migrations` with Alembic's own `downgrade base`. To start over locally, reset the
compose volume (`docker compose -f infra/docker-compose.yml down -v`).
"""

from pathlib import Path

from alembic.config import Config
from sqlalchemy import URL, make_url, text
from sqlalchemy.ext.asyncio import AsyncEngine, create_async_engine
from sqlalchemy.pool import NullPool

from app.core.config import Settings

BACKEND_DIR = Path(__file__).resolve().parents[1]


def database_url(name: str) -> URL:
    """The configured server (DATABASE_URL or the local default) with another database name."""
    return make_url(Settings(_env_file=None).database_url).set(database=name)


def engine_for(url: URL, *, autocommit: bool = False) -> AsyncEngine:
    if autocommit:
        return create_async_engine(url, poolclass=NullPool, isolation_level="AUTOCOMMIT")
    return create_async_engine(url, poolclass=NullPool)


async def ensure_database(name: str) -> URL:
    admin = engine_for(database_url("postgres"), autocommit=True)
    try:
        async with admin.connect() as conn:
            exists = await conn.scalar(text("SELECT 1 FROM pg_database WHERE datname = :name"), {"name": name})
            if not exists:
                await conn.execute(text(f'CREATE DATABASE "{name}"'))
    finally:
        await admin.dispose()
    return database_url(name)


def alembic_config(url: URL) -> Config:
    cfg = Config(str(BACKEND_DIR / "alembic.ini"))
    cfg.set_main_option("sqlalchemy.url", url.render_as_string(hide_password=False).replace("%", "%%"))
    cfg.attributes["configure_logging"] = False
    return cfg
