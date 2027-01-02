"""A student's choices, kept with their account (F134, D-105). The app decides what they mean; here they are kept."""

from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from typing import Annotated

from fastapi import Depends
from sqlalchemy.exc import InterfaceError, OperationalError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import SessionDep
from app.core.errors import DatabaseUnavailableError
from app.modules.auth.service import CurrentLearner
from app.modules.preferences import repo
from app.modules.preferences.schemas import PreferenceChanges, Preferences


@asynccontextmanager
async def _database() -> AsyncIterator[None]:
    try:
        yield
    except (OperationalError, InterfaceError, OSError, TimeoutError):
        raise DatabaseUnavailableError("The database is unavailable; try again shortly.") from None


class PreferencesService:
    def __init__(self, session: AsyncSession) -> None:
        self._session = session

    @_database()
    async def mine(self, learner: CurrentLearner) -> Preferences:
        kept = await repo.choices(self._session, learner.uid)
        return Preferences.model_validate({"saved": kept is not None, "choices": kept or {}})

    @_database()
    async def change(self, learner: CurrentLearner, given: PreferenceChanges) -> None:
        await repo.change(
            self._session, learner.uid, learner.username, {key: value for key, value in given.choices.items()}
        )
        await self._session.commit()


def get_preferences_service(session: SessionDep) -> PreferencesService:
    return PreferencesService(session)


PreferencesServiceDep = Annotated[PreferencesService, Depends(get_preferences_service)]
