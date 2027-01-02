from fastapi import APIRouter

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.preferences.schemas import PreferenceChanges, Preferences
from app.modules.preferences.service import PreferencesServiceDep

router = APIRouter(tags=["preferences"])

_AUTH: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}


@router.get("/me/preferences", response_model=Preferences, responses=_AUTH)
async def my_preferences(learner: CurrentLearnerDep, service: PreferencesServiceDep) -> Preferences:
    """My choices in the app, and whether I ever saved one."""
    return await service.mine(learner)


@router.patch("/me/preferences", status_code=204, responses={**_AUTH, 422: {"model": ErrorEnvelope}})
async def change_my_preferences(
    learner: CurrentLearnerDep, payload: PreferenceChanges, service: PreferencesServiceDep
) -> None:
    """Keep these changes; the other choices stay as they are. null puts one back to its default."""
    await service.change(learner, payload)
