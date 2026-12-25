"""One error envelope for every response: {"error": {"code", "message", "details"}} (Rule D4, API_Design §1)."""

import time
from collections.abc import Awaitable, Callable, Mapping
from types import MappingProxyType
from typing import Any, ClassVar

import structlog
from fastapi import FastAPI, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from starlette.exceptions import HTTPException as StarletteHTTPException

log = structlog.get_logger()


class ErrorBody(BaseModel):
    code: str
    message: str
    details: dict[str, Any] = Field(default_factory=dict)


class ErrorEnvelope(BaseModel):
    error: ErrorBody


class AppError(Exception):
    """Base for domain errors. Subclasses set `status_code` and `code`; services raise them, never HTTPException."""

    status_code: ClassVar[int] = 400
    code: ClassVar[str] = "bad_request"
    headers: ClassVar[Mapping[str, str]] = MappingProxyType({})  # e.g. WWW-Authenticate on 401, Retry-After on 503

    def __init__(self, message: str, details: dict[str, Any] | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.details = details or {}


class DatabaseUnavailableError(AppError):
    status_code = 503
    code = "db_unavailable"


_HTTP_CODES = {
    400: "bad_request",
    401: "auth_required",
    403: "forbidden",
    404: "not_found",
    405: "method_not_allowed",
    406: "not_acceptable",
    413: "payload_too_large",
    415: "unsupported_media_type",
    429: "rate_limited",
}


def error_response(status: int, code: str, message: str, details: dict[str, Any] | None = None) -> JSONResponse:
    body = ErrorEnvelope(error=ErrorBody(code=code, message=message, details=details or {}))
    return JSONResponse(status_code=status, content=body.model_dump())


def route_template(request: Request) -> str:
    """The matched route's path template (e.g. `/api/v1/sets/{note_code}/bundle`), or `<unmatched>`.

    Raw paths can carry anything a client typed, so logs never contain them. The router stores the matched route in
    the scope; its `path` lacks the `include_router` prefix, which is recovered from the request path. That is safe
    only because our prefixes are static: a parameterised `include_router` prefix is not supported. When the
    rendered route can't be matched (`{x:path}` params, converters that normalise values such as `007` → `7`), the
    route path without its prefix is returned: less precise, never client data.
    """
    route = request.scope.get("route")
    route_path = getattr(route, "path", None)
    if not isinstance(route_path, str):
        return "<unmatched>"
    params = request.scope.get("path_params") or {}
    try:
        rendered = route_path.format(**{k: str(v) for k, v in params.items()})
    except (KeyError, IndexError, ValueError):
        return route_path
    path = str(request.scope.get("path", ""))
    if rendered and path.endswith(rendered):
        return path[: len(path) - len(rendered)] + route_path
    return route_path


async def _app_error(_request: Request, exc: AppError) -> JSONResponse:
    response = error_response(exc.status_code, exc.code, exc.message, exc.details)
    response.headers.update(exc.headers)
    return response


async def _http_error(_request: Request, exc: StarletteHTTPException) -> Response:
    code = _HTTP_CODES.get(exc.status_code, "http_error")
    message = exc.detail if isinstance(exc.detail, str) and exc.detail else code.replace("_", " ").capitalize()
    response = error_response(exc.status_code, code, message)
    if exc.headers:
        response.headers.update(exc.headers)
    return response


async def _validation_error(_request: Request, exc: RequestValidationError) -> JSONResponse:
    # Only loc/msg/type: the rejected input itself may be a student's answers or personal data.
    errors = [
        {"loc": list(e.get("loc", ())), "msg": str(e.get("msg", "")), "type": str(e.get("type", ""))}
        for e in exc.errors()
    ]
    return error_response(422, "validation_error", "The request is not valid.", {"errors": errors})


async def _unhandled_error(request: Request, exc: Exception) -> JSONResponse:
    log.error("unhandled_error", path=route_template(request), error_type=type(exc).__name__, exc_info=exc)
    response = error_response(500, "internal_error", "Something went wrong on our side.")
    response.headers["Cache-Control"] = "no-store"  # never cached, here or in front of an admin route (F077)
    return response


async def _log_request(request: Request, call_next: Callable[[Request], Awaitable[Response]]) -> Response:
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        log.info(
            "http_request",
            method=request.method,
            path=route_template(request),
            status=status,
            duration_ms=round((time.perf_counter() - start) * 1000, 2),
        )


def install_error_handling(app: FastAPI) -> None:
    app.exception_handler(AppError)(_app_error)
    app.exception_handler(StarletteHTTPException)(_http_error)
    app.exception_handler(RequestValidationError)(_validation_error)
    app.exception_handler(Exception)(_unhandled_error)
    app.middleware("http")(_log_request)
