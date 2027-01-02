"""course-service app factory. Run: `uvicorn --factory app.main:create_app --port 8100 --no-access-log`."""

import json
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI

from app.clients.campus365 import Campus365Client
from app.core.config import Settings, get_settings
from app.core.db import create_engine, create_sessionmaker
from app.core.errors import install_error_handling
from app.core.logging import configure_logging, reapply_logging
from app.domain.grading import GradingError, GradingRules, load_rules
from app.domain.ranked import load_ranked
from app.domain.readiness import ReadinessRules
from app.modules.admin.api import router as admin_router
from app.modules.admin.import_now import ImportNow, database_job
from app.modules.attempts.api import router as attempts_router
from app.modules.attempts.models import Attempt
from app.modules.auth.api import router as auth_router
from app.modules.auth.cache import IdentityCache
from app.modules.auth.google_return import router as google_return_router
from app.modules.bank.api import router as bank_router
from app.modules.corrections.api import router as corrections_router
from app.modules.courses.api import router as courses_router
from app.modules.health.api import router as health_router
from app.modules.insights.api import router as insights_router
from app.modules.performance.api import router as performance_router
from app.modules.preferences.api import router as preferences_router
from app.modules.privacy.api import router as privacy_router
from app.modules.privacy.service import RefusedSignIns
from app.modules.progress.api import router as progress_router
from app.modules.ranked.api import router as ranked_router
from app.modules.reports.api import admin_router as reports_admin_router
from app.modules.reports.api import router as reports_router
from app.modules.universities.admin_api import install_no_store
from app.modules.universities.admin_api import page_router as guide_admin_page_router
from app.modules.universities.admin_api import router as guide_admin_router
from app.modules.universities.api import router as guide_router
from app.modules.xp.api import router as xp_router

API_PREFIX = "/api/v1"
# A checked copy of content/grading/rules.json (scripts/sync_assets.py): the image ships only app/ (D-026).
GRADING_RULES = Path(__file__).parent / "domain" / "rules.json"
# A checked copy of content/ranked/ranked_sets.json (F050): which papers' answers stay on the server.
RANKED_SETS = Path(__file__).parent / "domain" / "ranked_sets.json"


def check_storable(rules: GradingRules) -> GradingRules:
    """The attempt columns must hold the reported places exactly, or the DB would round marks silently (review)."""
    columns = Attempt.__table__.c
    for name, places in (("mark", rules.mark_decimals), ("percent", rules.percent_decimals)):
        scale = getattr(columns[name].type, "scale", None)
        if scale != places:
            raise GradingError(f"rules give {places} decimal place(s) for {name}; attempt.{name} stores {scale}")
    return rules


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    reapply_logging()
    try:
        yield
    finally:
        try:
            await app.state.c365_client.aclose()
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
    app.state.c365_client = Campus365Client.from_settings(settings)
    app.state.identity_cache = IdentityCache(settings.c365_me_cache_seconds)
    app.state.guide_admin_uids = settings.guide_admin_uid_set  # F077, Q-32
    app.state.admin_uids = settings.admin_uid_set  # F081, D-068
    app.state.catalog_sync_at = settings.catalog_sync_at  # the console shows the next daily sync (F082)
    app.state.import_now = ImportNow(database_job(settings))  # the console's Import now (F088)
    app.state.refused_deletion_sign_ins = RefusedSignIns()  # the public page (F118)
    app.state.grading_rules = check_storable(load_rules(GRADING_RULES))  # bad rules stop start-up, never grade wrongly
    app.state.ranked_sets = load_ranked(RANKED_SETS)  # malformed: start-up fails, never "nothing is ranked"
    app.state.readiness_rules = ReadinessRules.from_mapping(json.loads(GRADING_RULES.read_text(encoding="utf-8")))
    install_error_handling(app)
    install_no_store(app)
    app.include_router(health_router, prefix=API_PREFIX)
    app.include_router(auth_router, prefix=API_PREFIX)
    app.include_router(courses_router, prefix=API_PREFIX)
    app.include_router(attempts_router, prefix=API_PREFIX)
    app.include_router(progress_router, prefix=API_PREFIX)
    app.include_router(performance_router, prefix=API_PREFIX)
    app.include_router(preferences_router, prefix=API_PREFIX)
    app.include_router(corrections_router, prefix=API_PREFIX)
    app.include_router(privacy_router, prefix=API_PREFIX)
    app.include_router(guide_router, prefix=API_PREFIX)
    app.include_router(guide_admin_router, prefix=API_PREFIX)
    app.include_router(ranked_router, prefix=API_PREFIX)
    app.include_router(reports_router, prefix=API_PREFIX)
    app.include_router(reports_admin_router, prefix=API_PREFIX)
    app.include_router(admin_router, prefix=API_PREFIX)
    app.include_router(insights_router, prefix=API_PREFIX)
    app.include_router(bank_router, prefix=API_PREFIX)
    app.include_router(xp_router, prefix=API_PREFIX)
    app.include_router(guide_admin_page_router)
    app.include_router(google_return_router)
    return app
