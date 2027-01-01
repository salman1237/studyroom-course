"""F064: the page Google sends the browser back to. It opens the app; the server reads, keeps and logs nothing of it."""

import base64
import hashlib
import io
import re

from fastapi.testclient import TestClient

from app.modules.auth.google_return import APP_PACKAGE

URL = "/auth/google/callback"


def test_the_page_opens_our_app_only_and_echoes_nothing(client: TestClient, log_stream: io.StringIO) -> None:
    plain = client.get(URL)
    response = client.get(URL, params={"code": "secret-code", "state": '"><script>alert(1)</script>'})
    assert response.status_code == 200
    assert response.headers["content-type"] == "text/html; charset=utf-8"
    assert response.text == plain.text  # the same page whatever the address holds
    assert f"scheme=admissionaid;package={APP_PACKAGE};end" in response.text
    assert "secret-code" not in log_stream.getvalue()


def test_only_the_pages_own_script_and_style_may_run_and_nothing_is_kept(client: TestClient) -> None:
    response = client.get(URL)
    policy = response.headers["content-security-policy"]
    for tag in ("script", "style"):
        [body] = re.findall(rf"<{tag}>(.*?)</{tag}>", response.text, re.S)
        digest = base64.b64encode(hashlib.sha256(body.encode()).digest()).decode()
        assert f"{tag}-src 'sha256-{digest}'" in policy
    assert "default-src 'none'" in policy
    assert response.headers["cache-control"] == "no-store"
    assert response.headers["referrer-policy"] == "no-referrer"


def test_the_contract_does_not_list_it(client: TestClient) -> None:
    assert URL not in client.get("/openapi.json").json()["paths"]
