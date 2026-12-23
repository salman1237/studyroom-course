"""structlog setup: one JSON line per event, personal data redacted (Rules B2, D8).

Both structlog loggers and stdlib loggers (uvicorn, libraries) go through the same chain:
- keys that name personal data or credentials are replaced by `[redacted]`, at any depth;
- e-mail addresses and bearer tokens are masked inside every string, the event text included;
- exceptions are rendered as type names and frames only: never `str(exc)` (messages can carry input values) and never
  local variables. pydantic `ValidationError`s add `loc`/`type` per error, without the input.
Still: put values in key/value pairs, never in the event text.
"""

import logging
import re
import sys
import traceback
from collections.abc import Mapping, MutableMapping
from types import TracebackType
from typing import Any, TextIO

import structlog
from pydantic import ValidationError

REDACTED = "[redacted]"

_EXACT_KEYS = frozenset({"authorization", "ip", "client_ip", "remote_addr", "x_forwarded_for", "cookie", "dob"})
_KEY_PARTS = (
    "token",
    "password",
    "passwd",
    "secret",
    "credential",
    "session",
    "cookie",
    "key",
    "email",
    "phone",
    "mobile",
    "msisdn",
    "name",
    "answer",
    "address",
)
_EMAIL = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
_BEARER = re.compile(r"(?i)bearer\s+\S+")
_MAX_CHAIN = 10
_FIELD_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")

_handler: logging.Handler | None = None
_last_config: tuple[str, TextIO | None] = ("INFO", None)
# Libraries that log full request URLs at INFO (query strings can carry data): only warnings and errors.
_QUIET_LOGGERS = ("httpx", "httpcore")


def _is_sensitive(key: str) -> bool:
    k = key.lower().replace("-", "_")
    return k in _EXACT_KEYS or any(part in k for part in _KEY_PARTS)


def _scrub_text(text: str) -> str:
    return _BEARER.sub(REDACTED, _EMAIL.sub(REDACTED, text))


def _scrub(value: Any) -> Any:
    if isinstance(value, str):
        return _scrub_text(value)
    if isinstance(value, Mapping):
        return {k: REDACTED if isinstance(k, str) and _is_sensitive(k) else _scrub(v) for k, v in value.items()}
    if isinstance(value, list | tuple):
        return [_scrub(v) for v in value]
    return value


def redact_pii(_logger: Any, _method: str, event_dict: MutableMapping[str, Any]) -> MutableMapping[str, Any]:
    for key in list(event_dict):
        if key in ("event", "exc_info"):
            continue
        event_dict[key] = REDACTED if _is_sensitive(key) else _scrub(event_dict[key])
    if isinstance(event_dict.get("event"), str):
        event_dict["event"] = _scrub_text(event_dict["event"])
    return event_dict


def _as_exception(exc_info: Any) -> BaseException | None:
    if isinstance(exc_info, BaseException):
        return exc_info
    if isinstance(exc_info, tuple) and len(exc_info) == 3 and isinstance(exc_info[1], BaseException):
        return exc_info[1]
    if exc_info is True:
        return sys.exc_info()[1]
    return None


def _frames(tb: TracebackType | None) -> list[str]:
    return [f"{frame.filename}:{frame.lineno} in {frame.name}" for frame in traceback.extract_tb(tb)]


def _loc_part(part: int | str) -> int | str:
    """Field names and list indexes are kept; anything else is a dict key from the input and is masked."""
    if isinstance(part, int) or _FIELD_NAME.fullmatch(part):
        return part
    return "*"


def describe_exception(exc: BaseException) -> list[dict[str, Any]]:
    """The exception chain (outermost first) as type names and frames, without any message text."""
    chain: list[dict[str, Any]] = []
    seen: set[int] = set()
    current: BaseException | None = exc
    while current is not None and id(current) not in seen and len(chain) < _MAX_CHAIN:
        seen.add(id(current))
        entry: dict[str, Any] = {
            "type": f"{type(current).__module__}.{type(current).__qualname__}",
            "frames": _frames(current.__traceback__),
        }
        if isinstance(current, ValidationError):
            entry["errors"] = [
                {"loc": [_loc_part(part) for part in e["loc"]], "type": e["type"]}
                for e in current.errors(include_input=False, include_context=False, include_url=False)
            ]
        chain.append(entry)
        current = current.__cause__ or (None if current.__suppress_context__ else current.__context__)
    return chain


def render_exception(_logger: Any, _method: str, event_dict: MutableMapping[str, Any]) -> MutableMapping[str, Any]:
    exc = _as_exception(event_dict.pop("exc_info", None))
    if exc is not None:
        event_dict["exception"] = describe_exception(exc)
    return event_dict


def configure_logging(level: str, stream: TextIO | None = None) -> None:
    """Configure structlog and route stdlib logging (root, uvicorn) through the same redacting chain.

    uvicorn's access log is switched off: it writes raw paths, query strings and client IPs. The app logs one
    `http_request` line per request with the route template instead.
    """
    global _handler, _last_config
    _last_config = (level, stream)
    out = stream if stream is not None else sys.stdout
    numeric_level = logging.getLevelNamesMapping()[level.upper()]
    shared: list[Any] = [
        structlog.contextvars.merge_contextvars,
        structlog.processors.add_log_level,
        structlog.processors.TimeStamper(fmt="iso", utc=True),
        render_exception,  # before redact_pii, so the rendered exception is scrubbed too
        redact_pii,
    ]
    structlog.configure(
        processors=[*shared, structlog.processors.JSONRenderer(ensure_ascii=False)],
        wrapper_class=structlog.make_filtering_bound_logger(numeric_level),
        logger_factory=structlog.WriteLoggerFactory(file=out),
        cache_logger_on_first_use=False,
    )

    handler = logging.StreamHandler(out)
    handler.setFormatter(
        structlog.stdlib.ProcessorFormatter(
            foreign_pre_chain=[structlog.stdlib.add_logger_name, *shared],
            processors=[
                structlog.stdlib.ProcessorFormatter.remove_processors_meta,
                structlog.processors.JSONRenderer(ensure_ascii=False),
            ],
        )
    )
    root = logging.getLogger()
    if _handler is not None:
        root.removeHandler(_handler)
    root.addHandler(handler)
    root.setLevel(numeric_level)
    _handler = handler

    for name in ("uvicorn", "uvicorn.error"):
        uv_logger = logging.getLogger(name)
        uv_logger.handlers.clear()
        uv_logger.propagate = True
    access = logging.getLogger("uvicorn.access")
    access.handlers.clear()
    access.propagate = False
    access.disabled = True
    for name in _QUIET_LOGGERS:
        logging.getLogger(name).setLevel(max(numeric_level, logging.WARNING))


def reapply_logging() -> None:
    """Re-install the last configuration. Called at app startup: uvicorn applies its own `dictConfig` when its
    `Config` is created, which can be after `create_app` (an app object passed to `uvicorn.Config`)."""
    configure_logging(*_last_config)
