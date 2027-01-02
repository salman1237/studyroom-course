"""F133: the console shows a student's performance as their app does."""

# ruff: noqa: F401, F811  -- test_learners' fixtures are used by name

import uuid

import httpx
import respx

from tests.modules.admin.test_learners import AS_ADMIN, AS_STUDENT, STUDENTS, UID, app, c365, catalog, http, imported
from tests.modules.bank.test_bank_api import bank


async def test_a_student_who_only_practised_from_the_bank_has_a_performance_in_the_console(
    http: httpx.AsyncClient, c365: respx.MockRouter, bank: None
) -> None:
    sent = {"practice_id": str(uuid.uuid4()), "answers": {"Q1": "B", "Q3": "A"}, "seconds": 120}
    assert (await http.post("/api/v1/bank/practices", json=sent, headers=AS_STUDENT)).status_code == 200
    shown = (await http.get(f"{STUDENTS}/{UID}", headers=AS_ADMIN)).json()["performance"]
    assert shown == (await http.get("/api/v1/me/performance", headers=AS_STUDENT)).json()
    assert (shown["answered"], shown["accuracy"], shown["bank_practices"], shown["minutes"]) == (2, "50.0", 1, 2)
