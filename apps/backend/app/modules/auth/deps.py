"""`current_learner`: the dependency every route except health uses (API_Design §1).

It may commit the request's session (the learner upsert on a cache miss), so declare it before any dependency that
writes; the service refuses a session with pending changes. The `HTTPBearer` scheme is for the OpenAPI contract only
(it marks routes as bearer-protected); the header is parsed by the service, which owns the error codes.
"""

from typing import Annotated

from fastapi import Depends, Request, Security
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.db import SessionDep
from app.modules.auth.service import AuthService, CurrentLearner


def get_auth_service(request: Request, session: SessionDep) -> AuthService:
    return AuthService(request.app.state.c365_client, request.app.state.identity_cache, session)


_bearer = HTTPBearer(auto_error=False, description="A Campus365 access token")


async def current_learner(
    request: Request,
    service: Annotated[AuthService, Depends(get_auth_service)],
    _documented: Annotated[HTTPAuthorizationCredentials | None, Security(_bearer)],
) -> CurrentLearner:
    return await service.authenticate(request.headers.get("authorization"))


CurrentLearnerDep = Annotated[CurrentLearner, Depends(current_learner)]


async def current_learner_checked_now(
    request: Request,
    service: Annotated[AuthService, Depends(get_auth_service)],
    _documented: Annotated[HTTPAuthorizationCredentials | None, Security(_bearer)],
) -> CurrentLearner:
    """Like `current_learner`, but always asks Campus365 (never the per-process identity cache): for the admin panel,
    whose sign-out must take effect at once in every worker (D-065)."""
    return await service.authenticate(request.headers.get("authorization"), use_cache=False)


CheckedNowLearnerDep = Annotated[CurrentLearner, Depends(current_learner_checked_now)]
