"""F006: course-service's OpenAPI document is exported deterministically and the committed contract matches it."""

import json
import subprocess
import sys

from app.export_openapi import export_openapi
from tests.db_utils import BACKEND_DIR

CONTRACT = BACKEND_DIR.parent.parent / "packages" / "api-contract" / "openapi.json"


def test_export_is_deterministic_json() -> None:
    first, second = export_openapi(), export_openapi()
    assert first == second
    assert first.endswith("\n")
    spec = json.loads(first)
    assert spec["openapi"].startswith("3.")
    assert spec["info"]["title"] == "course-service"


def test_export_lists_the_health_routes_with_the_error_envelope() -> None:
    spec = json.loads(export_openapi())
    assert {"/api/v1/health", "/api/v1/health/ready"} <= set(spec["paths"])
    ready_503 = spec["paths"]["/api/v1/health/ready"]["get"]["responses"]["503"]
    assert ready_503["content"]["application/json"]["schema"]["$ref"] == "#/components/schemas/ErrorEnvelope"


def test_module_entry_point_prints_the_export() -> None:
    out = subprocess.run(
        [sys.executable, "-m", "app.export_openapi"], cwd=BACKEND_DIR, capture_output=True, text=True, check=True
    )
    assert out.stdout == export_openapi()
    assert out.stderr == ""


def test_committed_contract_is_up_to_date() -> None:
    assert CONTRACT.exists(), "packages/api-contract/openapi.json is missing: run `bash scripts/verify.sh contract`"
    assert CONTRACT.read_text(encoding="utf-8") == export_openapi(), (
        "packages/api-contract/openapi.json is stale: run `bash scripts/verify.sh contract` and commit it"
    )
