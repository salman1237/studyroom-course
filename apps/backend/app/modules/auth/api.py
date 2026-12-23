from fastapi import APIRouter

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.auth.schemas import Me

router = APIRouter(tags=["me"])

_AUTH_ERRORS: dict[int | str, dict[str, object]] = {401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}}


@router.get("/me", response_model=Me, responses=_AUTH_ERRORS)
async def get_me(learner: CurrentLearnerDep) -> Me:
    """The signed-in learner as course-service sees them (a handshake for the app). 401 `auth_required` /
    `token_invalid`; 503 `identity_unavailable` when Campus365 can't confirm the token."""
    return Me(uid=learner.uid, username=learner.username)
