from fastapi import APIRouter, Request, Response

from app.clients.campus365 import Campus365Client
from app.core.errors import ErrorEnvelope
from app.modules.auth.deps import CheckedNowLearnerDep, CurrentLearnerDep
from app.modules.privacy.schemas import AccountDeletion, AccountDeletionSignIn
from app.modules.privacy.service import PrivacyServiceDep, RefusedSignIns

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


@router.post(
    "/me/account-deletion",
    response_model=AccountDeletion,
    status_code=202,
    responses={401: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}},
)
async def delete_my_account(learner: CheckedNowLearnerDep, service: PrivacyServiceDep) -> AccountDeletion:
    """Ask for my Campus365 account to be deleted (F118). My course data is deleted now, as with DELETE /me; the account
    is Campus365's, so staff have it deleted there. 202; asked again, the first request and its date stay. The token is
    checked with Campus365 on every call. 503: nothing was deleted and nothing was asked for."""
    return await service.delete_my_account(learner, "app")


@router.post(
    "/account-deletion",
    response_model=AccountDeletion,
    status_code=202,
    responses={401: {"model": ErrorEnvelope}, 429: {"model": ErrorEnvelope}, 503: {"model": ErrorEnvelope}},
)
async def delete_account_without_the_app(
    body: AccountDeletionSignIn, request: Request, service: PrivacyServiceDep
) -> AccountDeletion:
    """The same request from the public page, without the app: a Campus365 sign-in proves whose account it is and is
    closed again at once. The email and password are never stored or logged. 401 `credentials_invalid`; 429
    `too_many_tries` after ten refused sign-ins in a minute; 503
    `identity_unavailable` or `db_unavailable`: nothing was deleted and nothing was asked for."""
    client: Campus365Client = request.app.state.c365_client
    refused: RefusedSignIns = request.app.state.refused_deletion_sign_ins
    return await service.delete_account_signing_in(client, body, refused)
