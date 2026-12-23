"""course-service app factory. Run: `uvicorn --factory app.main:create_app --port 8100 --no-access-log`."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI

from app.core.config import Settings, get_settings
from app.core.db import create_engine, create_sessionmaker
from app.core.errors import install_error_handling
from app.core.logging import configure_logging, reapply_logging
from app.modules.health.api import router as health_router

API_PREFIX = "/api/v1"


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    reapply_logging()
    try:
        yield
    finally:
        await app.state.engine.dispose()


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or get_settings()
    configure_logging(settings.log_level)
    docs = settings.app_env != "production"
    app = FastAPI(
        title="course-service",
        version="0.1.0",
        summary="StudyRoom Admission Course: course content, attempts, grading and progress.",
        docs_url="/docs" if docs else None,
        redoc_url=None,
        openapi_url="/openapi.json" if docs else None,
        lifespan=lifespan,
    )
    app.state.engine = create_engine(settings)
    app.state.sessionmaker = create_sessionmaker(app.state.engine)
    install_error_handling(app)
    app.include_router(health_router, prefix=API_PREFIX)
    return app
