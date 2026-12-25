"""`current_admin`: the dependency of every admin console route (F081). An admin is a signed-in Campus365 learner
whose uid is in `ADMIN_UIDS` (D-068: `GUIDE_ADMIN_UIDS` alone doesn't grant the console), checked with Campus365 on
every request (`current_learner_checked_now`, D-065), so a sign-out works at once in every worker. A refusal carries
the person's own uid in `details`, so a new admin can hand it to an existing one; nothing else about them is returned
or logged."""

from typing import Annotated

import structlog
from fastapi import Depends, Request

from app.core.errors import AppError
from app.modules.auth.deps import CheckedNowLearnerDep
from app.modules.auth.service import CurrentLearner, uid_hash

log = structlog.get_logger()


class NotAdminError(AppError):
    status_code = 403
    code = "not_admin"


def refuse_admin(uid: str) -> AppError:
    return NotAdminError("This Campus365 account isn't an admin of the console.", {"uid": uid})


def console_admins(request: Request) -> frozenset[str]:
    admins: frozenset[str] = request.app.state.admin_uids
    return admins


async def current_admin(request: Request, learner: CheckedNowLearnerDep) -> CurrentLearner:
    """The signed-in learner, if they are an admin; 403 `not_admin` (with their uid) otherwise."""
    if learner.uid not in console_admins(request):
        log.info("admin_refused", uid_hash=uid_hash(learner.uid))
        raise refuse_admin(learner.uid)
    return learner


AdminDep = Annotated[CurrentLearner, Depends(current_admin)]
