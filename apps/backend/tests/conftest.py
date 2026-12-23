import asyncio
import io
from collections.abc import AsyncIterator, Iterator

import pytest
from alembic import command
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import URL
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import Settings
from app.core.logging import configure_logging
from app.main import create_app
from tests.db_utils import alembic_config, engine_for, ensure_database

TEST_DB = "course_test"


@pytest.fixture
def settings() -> Settings:
    # c365.invalid can never resolve: a test that forgets to mock Campus365 fails instead of calling the real API
    return Settings(_env_file=None, app_env="ci", log_level="INFO", c365_api_base="https://c365.invalid")


@pytest.fixture
def app(settings: Settings) -> FastAPI:
    return create_app(settings)


@pytest.fixture
def log_stream(app: FastAPI) -> Iterator[io.StringIO]:
    """Captures every log line. Depends on `app` because `create_app` configures logging too."""
    stream = io.StringIO()
    configure_logging("DEBUG", stream=stream)
    yield stream
    configure_logging("INFO")


@pytest.fixture
def client(app: FastAPI) -> Iterator[TestClient]:
    with TestClient(app, raise_server_exceptions=False) as c:
        yield c


@pytest.fixture(scope="session")
def migrated_db_url() -> URL:
    """The `course_test` database rebuilt from base to head once per run (needs the compose Postgres on 5433).

    Rebuilding (not just upgrading) keeps it in step with migrations edited before they are committed; it is cheap
    because per-test rollback leaves every table empty.
    """
    url = asyncio.run(ensure_database(TEST_DB))
    cfg = alembic_config(url)
    command.downgrade(cfg, "base")
    command.upgrade(cfg, "head")
    return url


@pytest.fixture
async def db_session(migrated_db_url: URL) -> AsyncIterator[AsyncSession]:
    """A session inside an outer transaction that is rolled back after the test, so tests never see each other's rows.

    Code under test may call `commit()`: with `create_savepoint` that only releases a savepoint.
    """
    engine = engine_for(migrated_db_url)
    try:
        async with engine.connect() as conn:
            outer = await conn.begin()
            session = AsyncSession(bind=conn, join_transaction_mode="create_savepoint", expire_on_commit=False)
            try:
                yield session
            finally:
                await session.close()
                await outer.rollback()
    finally:
        await engine.dispose()
