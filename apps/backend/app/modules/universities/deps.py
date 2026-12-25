"""`current_guide_admin`: the dependency of every admin-panel route (F077, Q-32): a signed-in Campus365 learner whose
uid is in `GUIDE_ADMIN_UIDS`, checked with Campus365 on every request (`current_learner_checked_now`, D-065): the
identity cache is per worker process, so only a fresh check makes a sign-out work at once in all of them."""

from typing import Annotated

import structlog
from fastapi import Depends, Request

from app.core.errors import AppError
from app.modules.auth.deps import CheckedNowLearnerDep
from app.modules.auth.service import CurrentLearner, uid_hash

log = structlog.get_logger()


class NotGuideAdminError(AppError):
    status_code = 403
    code = "not_guide_admin"


def guide_admins(request: Request) -> frozenset[str]:
    admins: frozenset[str] = request.app.state.guide_admin_uids
    return admins


async def current_guide_admin(request: Request, learner: CheckedNowLearnerDep) -> CurrentLearner:
    """The signed-in learner, if they are a guide admin; 403 `not_guide_admin` otherwise."""
    if learner.uid not in guide_admins(request):
        log.info("guide_admin_refused", uid_hash=uid_hash(learner.uid))
        raise NotGuideAdminError("This Campus365 account can't edit the university guide.")
    return learner


GuideAdminDep = Annotated[CurrentLearner, Depends(current_guide_admin)]
