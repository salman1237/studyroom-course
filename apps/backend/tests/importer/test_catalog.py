"""F011: the importer reads the catalogue (dashboard_data.json) into typed models. No network: fixtures and respx."""

import io
import json
from decimal import Decimal
from pathlib import Path
from typing import Any

import httpx
import pytest
import respx

from app.importer.__main__ import main
from app.importer.catalog import CATALOG_PATH, Catalog, CatalogError, fetch_catalog
from app.importer.fetch import USER_AGENT, Fetcher, FetchError
from app.importer.paths import content_dir

FIXTURE = content_dir() / "fixtures" / "publications" / "dashboard_data.sample.json"
BASE = "https://publications.example"
# Order: university, unit, newest year first, then note code.
PUBLISHED = ["DU_A_2025-26", "DU_A_2025-26_EN", "DU_A_2024-25", "DU_B_2025-26", "JU_A_2022-23_S1"]


def fixture_data() -> dict[str, Any]:
    data: dict[str, Any] = json.loads(FIXTURE.read_text(encoding="utf-8"))
    return data


def note(data: dict[str, Any], code: str) -> dict[str, Any]:
    found: dict[str, Any] = next(n for n in data["notes"] if n["note_code"] == code)
    return found


@pytest.fixture
def catalog() -> Catalog:
    return Catalog.load(FIXTURE)


# --- reading the fixture ------------------------------------------------------------------------------------------


def test_published_sets_exclude_upcoming(catalog: Catalog) -> None:
    assert [n.note_code for n in catalog.published()] == PUBLISHED
    assert len(catalog.notes) == 6
    assert catalog.get("DU_B_2026-27").status == "UPCOMING"
    assert not catalog.get("DU_B_2026-27").is_published


def test_published_order_does_not_depend_on_source_order() -> None:
    data = fixture_data()
    data["notes"] = list(reversed(data["notes"]))
    assert [n.note_code for n in Catalog.from_data(data).published()] == PUBLISHED


def test_published_order_breaks_ties_by_note_code() -> None:
    data = fixture_data()
    for code in ["JU_A_2022-23_S3", "JU_A_2022-23_S2"]:
        data["notes"].append({**note(data, "JU_A_2022-23_S1"), "note_code": code})
    codes = [n.note_code for n in Catalog.from_data(data).published()]
    assert codes[-3:] == ["JU_A_2022-23_S1", "JU_A_2022-23_S2", "JU_A_2022-23_S3"]


def test_note_fields_are_typed(catalog: Catalog) -> None:
    ju = catalog.get("JU_A_2022-23_S1")
    assert ju.university_code == "JU"
    assert ju.unit_code == "Unit_A"
    assert ju.unit_label == "Unit-A"
    assert ju.academic_year == "2022-23"
    assert ju.set_label == "Set-I"
    assert ju.edition_version == "Bangla-Version"
    assert ju.total_questions == 80
    assert ju.bonus_questions == 0
    assert ju.has_explanations is True
    assert ju.latest_qa_score == Decimal("100.00")
    assert ju.offline_html_url is not None
    assert ju.offline_html_url.startswith("files/publications/Jahangirnagar_University/")


def test_subjects_json_string_becomes_a_list(catalog: Catalog) -> None:
    assert catalog.get("DU_A_2025-26_EN").subjects == [
        "Physics",
        "Chemistry",
        "Higher Mathematics",
        "Biology",
        "Bangla",
        "English",
    ]
    assert catalog.get("DU_A_2025-26").subjects is None  # null in the source


def test_qa_score_keeps_its_decimal_digits(catalog: Catalog) -> None:
    assert catalog.get("DU_B_2025-26").latest_qa_score == Decimal("92.50")
    assert catalog.get("DU_B_2026-27").latest_qa_score is None


def test_universities_carry_negative_marking_exactly(catalog: Catalog) -> None:
    assert catalog.university("DU").negative_marking_default == Decimal("0.25")
    assert catalog.university("JU").negative_marking_default == Decimal("0.2")
    assert catalog.university("RU").negative_marking_default == Decimal("0.2")
    assert catalog.university("DU").name_en == "University of Dhaka"
    assert catalog.university_for(catalog.get("JU_A_2022-23_S1")).code == "JU"


def test_generated_at_is_kept(catalog: Catalog) -> None:
    assert catalog.generated_at_utc == "2026-12-19T15:25:52.053464+00:00"


def test_unknown_note_code_fails_with_error_why_fix(catalog: Catalog) -> None:
    with pytest.raises(CatalogError) as excinfo:
        catalog.get("DU_Z_1999-00")
    message = str(excinfo.value)
    assert message.startswith("ERROR  ")
    assert "\nWHY    " in message
    assert "\nFIX    " in message
    assert "DU_Z_1999-00" in message


# --- defensive parsing: one bad note is reported, not fatal -------------------------------------------------------


def test_published_note_without_offline_html_is_skipped_and_reported() -> None:
    data = fixture_data()
    note(data, "DU_B_2025-26")["offline_html_url"] = None
    catalog = Catalog.from_data(data)
    assert "DU_B_2025-26" not in [n.note_code for n in catalog.published()]
    assert "offline_html_url" in catalog.invalid["DU_B_2025-26"]
    with pytest.raises(CatalogError, match="offline_html_url"):
        catalog.get("DU_B_2025-26")


@pytest.mark.parametrize(
    ("field", "value", "reason"),
    [
        ("subjects_json", "[not json", "subjects_json"),
        ("subjects_json", '{"a": 1}', "subjects_json"),
        ("subjects_json", '["Physics", 3]', "subjects_json"),
        ("total_questions", "many", "total_questions"),
        ("total_questions", 0, "total_questions"),
        ("total_questions", True, "total_questions"),
        ("bonus_questions", True, "bonus_questions"),
        ("offline_html_url", "https://other.example/x.html", "offline_html_url"),
        ("offline_html_url", "//other.example/x.html", "offline_html_url"),
        ("offline_html_url", "/files/x.html", "offline_html_url"),
        ("offline_html_url", "files/../../etc/passwd", "offline_html_url"),
        ("offline_html_url", "files\\..\\x.html", "offline_html_url"),
        ("local_pdf_url", "https://other.example/x.pdf", "local_pdf_url"),
        ("university_code", "XU", "XU"),
    ],
)
def test_invalid_published_note_is_skipped_with_a_reason(field: str, value: object, reason: str) -> None:
    data = fixture_data()
    note(data, "DU_B_2025-26")[field] = value
    catalog = Catalog.from_data(data)
    assert "DU_B_2025-26" not in [n.note_code for n in catalog.published()]
    assert reason in catalog.invalid["DU_B_2025-26"]
    assert len(catalog.published()) == len(PUBLISHED) - 1


def test_broken_university_skips_only_its_own_notes() -> None:
    data = fixture_data()
    next(u for u in data["universities"] if u["university_code"] == "JU").pop("negative_marking_default")
    next(u for u in data["universities"] if u["university_code"] == "RU").pop("name_en")  # no notes use RU
    catalog = Catalog.from_data(data)
    assert "JU_A_2022-23_S1" not in [n.note_code for n in catalog.published()]
    assert "negative_marking_default" in catalog.invalid["JU_A_2022-23_S1"]
    assert len(catalog.published()) == len(PUBLISHED) - 1
    with pytest.raises(CatalogError):
        catalog.university("JU")


def test_unknown_extra_fields_are_ignored() -> None:
    data = fixture_data()
    note(data, "DU_B_2025-26")["brand_new_field"] = {"x": 1}
    data["brand_new_top_level"] = []
    assert "DU_B_2025-26" in [n.note_code for n in Catalog.from_data(data).published()]


def test_note_without_a_code_is_reported() -> None:
    data = fixture_data()
    del note(data, "DU_B_2025-26")["note_code"]
    catalog = Catalog.from_data(data)
    assert any("note_code" in reason for reason in catalog.invalid.values())


@pytest.mark.parametrize(
    ("mutate", "problem"),
    [
        (lambda d: d.pop("notes"), '"notes"'),
        (lambda d: d.update(notes={}), '"notes"'),
        (lambda d: d.pop("universities"), '"universities"'),
        (lambda d: d["notes"].append(dict(d["notes"][0])), "DU_A_2025-26"),
        (lambda d: d["universities"].append({**d["universities"][0], "negative_marking_default": 0.5}), "'DU'"),
    ],
    ids=["no-notes", "notes-not-list", "no-universities", "duplicate-note-code", "duplicate-university"],
)
def test_broken_catalogue_fails_with_error_why_fix(mutate: Any, problem: str) -> None:
    data = fixture_data()
    mutate(data)
    with pytest.raises(CatalogError) as excinfo:
        Catalog.from_data(data)
    message = str(excinfo.value)
    assert message.startswith("ERROR  ")
    assert problem in message
    assert "\nWHY    " in message
    assert "\nFIX    " in message


@pytest.mark.parametrize("content", ["{not json", "[]", '"text"'])
def test_unreadable_catalogue_file_fails_with_error_why_fix(tmp_path: Path, content: str) -> None:
    path = tmp_path / "dashboard_data.json"
    path.write_text(content, encoding="utf-8")
    with pytest.raises(CatalogError, match=r"^ERROR  "):
        Catalog.load(path)


def test_missing_catalogue_file_fails_with_error_why_fix(tmp_path: Path) -> None:
    with pytest.raises(CatalogError, match=r"^ERROR  "):
        Catalog.load(tmp_path / "absent.json")


# --- fetching: polite, mocked -------------------------------------------------------------------------------------


class Sleeps:
    def __init__(self) -> None:
        self.calls: list[float] = []

    def __call__(self, seconds: float) -> None:
        self.calls.append(seconds)


@respx.mock
def test_fetch_catalog_gets_the_dashboard_with_the_importer_user_agent() -> None:
    route = respx.get(f"{BASE}{CATALOG_PATH}").mock(return_value=httpx.Response(200, json=fixture_data()))
    with Fetcher(BASE, sleep=Sleeps()) as fetcher:
        catalog = fetch_catalog(fetcher)
    assert [n.note_code for n in catalog.published()] == PUBLISHED
    assert route.call_count == 1
    assert route.calls.last.request.headers["user-agent"] == USER_AGENT


@respx.mock
def test_fetcher_waits_between_requests() -> None:
    respx.get(f"{BASE}/a").mock(return_value=httpx.Response(200, text="a"))
    respx.get(f"{BASE}/b").mock(return_value=httpx.Response(200, text="b"))
    sleeps = Sleeps()
    with Fetcher(BASE, delay_seconds=1.0, sleep=sleeps) as fetcher:
        assert fetcher.get_text("/a") == "a"
        assert sleeps.calls == []
        assert fetcher.get_text("/b") == "b"
    assert sleeps.calls == [1.0]


@respx.mock
def test_fetcher_retries_5xx_with_backoff() -> None:
    route = respx.get(f"{BASE}/a").mock(
        side_effect=[httpx.Response(503), httpx.Response(502), httpx.Response(200, text="ok")]
    )
    sleeps = Sleeps()
    with Fetcher(BASE, delay_seconds=1.0, retries=3, sleep=sleeps) as fetcher:
        assert fetcher.get_text("/a") == "ok"
    assert route.call_count == 3
    assert sleeps.calls == [1.0, 2.0]


@respx.mock
def test_fetcher_gives_up_after_its_retries() -> None:
    route = respx.get(f"{BASE}/a").mock(return_value=httpx.Response(500))
    with Fetcher(BASE, retries=2, sleep=Sleeps()) as fetcher, pytest.raises(FetchError) as excinfo:
        fetcher.get_text("/a")
    assert route.call_count == 3  # first try + 2 retries
    assert "500" in str(excinfo.value)
    assert str(excinfo.value).startswith("ERROR  ")


@respx.mock
def test_fetcher_does_not_retry_4xx() -> None:
    route = respx.get(f"{BASE}/a").mock(return_value=httpx.Response(404))
    with Fetcher(BASE, sleep=Sleeps()) as fetcher, pytest.raises(FetchError, match="404"):
        fetcher.get_text("/a")
    assert route.call_count == 1


@respx.mock
def test_fetcher_does_not_retry_network_errors() -> None:
    route = respx.get(f"{BASE}/a").mock(side_effect=httpx.ConnectError("no route"))
    with Fetcher(BASE, sleep=Sleeps()) as fetcher, pytest.raises(FetchError, match="ConnectError"):
        fetcher.get_text("/a")
    assert route.call_count == 1


@respx.mock
def test_catalogue_that_is_not_json_fails_with_error_why_fix() -> None:
    respx.get(f"{BASE}{CATALOG_PATH}").mock(return_value=httpx.Response(200, text="<html>maintenance</html>"))
    with Fetcher(BASE, sleep=Sleeps()) as fetcher, pytest.raises(CatalogError, match=r"^ERROR  "):
        fetch_catalog(fetcher)


# --- CLI ----------------------------------------------------------------------------------------------------------


def run_cli(*args: str) -> tuple[int, str, str]:
    out, err = io.StringIO(), io.StringIO()
    code = main(list(args), stdout=out, stderr=err)
    return code, out.getvalue(), err.getvalue()


def test_cli_catalog_lists_published_sets_from_a_file() -> None:
    code, out, err = run_cli("catalog", "--file", str(FIXTURE))
    assert code == 0
    for note_code in PUBLISHED:
        assert note_code in out
    assert "DU_B_2026-27" not in out
    assert "5 published of 6 listed" in out
    assert err == ""


def test_cli_catalog_reports_skipped_notes_on_stderr(tmp_path: Path) -> None:
    data = fixture_data()
    note(data, "DU_B_2025-26")["subjects_json"] = "[broken"
    path = tmp_path / "dashboard_data.json"
    path.write_text(json.dumps(data), encoding="utf-8")
    code, out, err = run_cli("catalog", "--file", str(path))
    assert code == 0
    assert "DU_B_2025-26" not in out
    assert "DU_B_2025-26" in err
    assert "subjects_json" in err


@respx.mock
def test_cli_catalog_fetches_from_publications_base(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("PUBLICATIONS_BASE", BASE)
    route = respx.get(f"{BASE}{CATALOG_PATH}").mock(return_value=httpx.Response(200, json=fixture_data()))
    code, out, _ = run_cli("catalog")
    assert code == 0
    assert route.call_count == 1
    assert "JU_A_2022-23_S1" in out


@respx.mock
def test_cli_catalog_network_failure_exits_non_zero(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("PUBLICATIONS_BASE", BASE)
    respx.get(f"{BASE}{CATALOG_PATH}").mock(return_value=httpx.Response(404))
    code, out, err = run_cli("catalog")
    assert code == 2
    assert out == ""
    assert err.startswith("ERROR  ")
