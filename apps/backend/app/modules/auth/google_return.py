"""Where Google sends the student's browser back to after "Continue with Google" in the app (F064, D-091):
`GET /auth/google/callback?code=…&state=…`, the `redirect_uri` registered with Campus365 and Google.

The page only opens the app with what Google added to the address; the app then finishes the sign-in with Campus365.
course-service reads nothing of the address, stores nothing and logs nothing (the code is good for one sign-in). An
`intent:` link naming our package opens our app and no other, with any build's signature, which an App Link would not
(each APK on GitHub is signed with another debug key). Never add a plain `admissionaid:` link: any app could claim it
and take the code."""

import base64
import hashlib
import re
from pathlib import Path

from fastapi import APIRouter, Response

router = APIRouter(include_in_schema=False)

# The package the page's intent link names (apps/mobile/android).
APP_PACKAGE = "app.campus365.admissionaid"
PAGE = Path(__file__).with_suffix(".html").read_text(encoding="utf-8")


def _only(tag: str) -> str:
    """The CSP source for the page's one inline <tag>: nothing else may run or style."""
    [body] = re.findall(rf"<{tag}>(.*?)</{tag}>", PAGE, re.DOTALL)
    return "'sha256-" + base64.b64encode(hashlib.sha256(body.encode("utf-8")).digest()).decode("ascii") + "'"


HEADERS = {
    "Cache-Control": "no-store",
    "Content-Security-Policy": (
        f"default-src 'none'; script-src {_only('script')}; style-src {_only('style')}; "
        "base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    ),
    "Referrer-Policy": "no-referrer",
    "X-Content-Type-Options": "nosniff",
}


@router.get("/auth/google/callback")
async def google_return() -> Response:
    return Response(content=PAGE, media_type="text/html; charset=utf-8", headers=HEADERS)
