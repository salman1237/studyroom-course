from fastapi import APIRouter, Response

from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CurrentLearnerDep
from app.modules.privacy.service import PrivacyServiceDep

router = APIRouter(tags=["me"])


@router.delete(
    "/me",
    status_code=204,
    responses={401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}},
)
async def delete_my_data(learner: CurrentLearnerDep, service: PrivacyServiceDep) -> Response:
    """Deletes my course data: every attempt with its answers and corrections, and my learner row. Campus365 keeps my
    account. 204, also when there was nothing to delete; 503 `db_unavailable` when the database can't be reached."""
    await service.delete_my_data(learner)
    return Response(status_code=204)
