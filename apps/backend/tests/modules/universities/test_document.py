"""F074: the guide's document rules (app/modules/universities/document.py) and reading content/universities/.

Fixtures are fictional universities (tests/modules/universities/fixtures/), so no invented fact about a real one is
committed."""

import copy
import io
import json
from pathlib import Path
from typing import Any

import pytest
from pydantic import ValidationError

from app.importer.__main__ import main
from app.importer.paths import universities_dir
from app.modules.universities.document import University
from app.modules.universities.files import GuideFilesError, content_hash, entry, read_guide

FIXTURES = Path(__file__).parent / "fixtures"


def doc(name: str = "TU") -> dict[str, Any]:
    return json.loads((FIXTURES / f"{name}.json").read_text(encoding="utf-8"))


def invalid(change: Any) -> str:
    d = doc()
    change(d)
    with pytest.raises(ValidationError) as exc:
        University.model_validate(d)
    return str(exc.value)


def test_a_full_and_a_minimal_university_are_valid() -> None:
    full = University.model_validate(doc("TU"))
    assert full.units[0].seats == 1200
    assert full.location is not None and full.location.division == "Khulna"
    minimal = University.model_validate(doc("QZ"))
    assert minimal.location is None and minimal.units == [] and minimal.halls is None


def test_short_name_and_admission_test_may_be_unknown() -> None:
    d = doc("QZ")
    del d["short_name"], d["profile"]["admission_test"]
    u = University.model_validate(d)
    assert u.short_name is None and u.profile.admission_test is None
    assert "short_name" not in entry(u).doc and "admission_test" not in entry(u).doc["profile"], "absent, never null"


def test_every_cited_source_exists_and_every_source_is_cited() -> None:
    assert "unknown source ids: nope" in invalid(lambda d: d["halls"].update(sources=["nope"]))
    assert "sources nobody cites: rank" in invalid(lambda d: d.update(rankings=[]))
    assert "source ids used twice: site" in invalid(lambda d: d["sources"].append(copy.deepcopy(d["sources"][0])))


@pytest.mark.parametrize(
    "section",
    [
        lambda d: d["profile"],
        lambda d: d["location"],
        lambda d: d["units"][1],
        lambda d: d["halls"],
        lambda d: d["departments"],
        lambda d: d["rankings"][0],
        lambda d: d["transport"][0],
        lambda d: d["living"],
    ],
    ids=["profile", "location", "unit", "halls", "departments", "ranking", "route", "living"],
)
def test_a_citation_to_no_source_is_refused_in_every_kind_of_section(section: Any) -> None:
    assert "unknown source ids: nope" in invalid(lambda d: section(d)["sources"].append("nope"))


def test_a_source_says_when_it_was_checked_and_not_in_the_future() -> None:
    assert "checked" in invalid(lambda d: d["sources"][0].pop("checked"))
    assert "is in the future" in invalid(lambda d: d["sources"][0].update(checked="2999-01-01"))


def test_empty_or_unreachable_facts_are_refused() -> None:
    assert "bn" in invalid(lambda d: d["name"].update(bn="   "))
    assert "a helpline needs a phone or an email" in invalid(
        lambda d: d["profile"]["helplines"][0].pop("phone") and d["profile"]["helplines"][0].pop("email")
    )
    assert "halls needs a count, a capacity or a note" in invalid(lambda d: d.update(halls={"sources": ["site"]}))
    assert "exam_date is before application_closes" in invalid(lambda d: d["units"][0].update(exam_date="2027-01-10"))


def test_the_campus_section_needs_a_fact_and_a_known_source() -> None:
    intro = {"en": "Founded in 1990.", "bn": "১৯৯০ সালে প্রতিষ্ঠিত।"}
    d = doc()
    d["campus"] = {"intro": intro, "sources": ["site"]}
    u = University.model_validate(d)
    assert u.campus is not None and u.campus.facilities is None
    assert "facilities" not in entry(u).doc["campus"], "absent, never null"
    assert "campus needs an intro" in invalid(lambda d: d.update(campus={"sources": ["site"]}))
    assert "unknown source ids: nope" in invalid(lambda d: d.update(campus={"intro": intro, "sources": ["nope"]}))


def test_every_section_names_a_source() -> None:
    assert "sources" in invalid(lambda d: d["location"].update(sources=[]))
    assert "sources" in invalid(lambda d: d["units"][0].pop("sources"))


def test_text_a_student_reads_is_in_both_languages() -> None:
    assert "bn" in invalid(lambda d: d["name"].pop("bn"))
    assert "en" in invalid(lambda d: d["transport"][0]["description"].update(en=""))


def test_impossible_values_are_refused() -> None:
    assert "application_opens is after application_closes" in invalid(
        lambda d: d["units"][0].update(application_opens="2027-02-01")
    )
    assert "cost_bdt_min is above cost_bdt_max" in invalid(lambda d: d["transport"][0].update(cost_bdt_min=5000))
    assert "monthly_bdt_min is above monthly_bdt_max" in invalid(lambda d: d["living"].update(monthly_bdt_max=10))
    for where in ({"lat": 40.0}, {"lat": 10.0}, {"lng": 80.0}, {"lng": 100.0}):  # outside Bangladesh
        invalid(lambda d, w=where: d["location"].update(w))
    invalid(lambda d: d["units"][0].update(seats=0))
    assert "unit ids must be unique" in invalid(lambda d: d["units"][1].update(id="A"))
    invalid(lambda d: d["profile"].update(ownership="semi-public"))
    invalid(lambda d: d["profile"].update(website="not a url"))
    invalid(lambda d: d.update(id="tu"))


def test_unknown_fields_are_refused() -> None:
    assert "extra" in invalid(lambda d: d.update(motto="x")).lower()


def test_the_stored_json_and_its_hash_ignore_key_order() -> None:
    a = entry(University.model_validate(doc()))
    shuffled = dict(reversed(list(doc().items())))
    b = entry(University.model_validate(shuffled))
    assert a.content_hash == b.content_hash == content_hash(a.doc)
    assert content_hash({"a": 1, "b": {"c": 2, "d": 3}}) == content_hash({"b": {"d": 3, "c": 2}, "a": 1})
    assert a.doc["units"][0]["exam_date"] == "2027-02-14"
    assert "exam_note" not in a.doc["units"][0], "absent facts stay absent, never null placeholders"


def test_reading_a_directory_lists_every_problem_and_loads_nothing(tmp_path: Path) -> None:
    (tmp_path / "TU.json").write_text(json.dumps(doc()), encoding="utf-8")
    bad = doc()
    bad["halls"]["sources"] = ["nope"]
    (tmp_path / "AB.json").write_text(json.dumps(bad), encoding="utf-8")
    (tmp_path / "CD.json").write_text("{not json", encoding="utf-8")
    (tmp_path / "ZZ.json").write_text(json.dumps(doc("QZ")), encoding="utf-8")  # id QZ in ZZ.json
    with pytest.raises(GuideFilesError) as exc:
        read_guide(tmp_path)
    problems = "\n".join(exc.value.problems)
    assert "AB.json" in problems and "unknown source ids: nope" in problems
    assert "CD.json: not readable JSON" in problems
    assert "ZZ.json: id 'QZ' differs from the file name" in problems
    assert "TU.json" not in problems


def test_an_explicit_null_is_refused_unknown_facts_are_absent_keys(tmp_path: Path) -> None:
    d = doc()
    d["units"][0]["seats"] = None
    (tmp_path / "TU.json").write_text(json.dumps(d), encoding="utf-8")
    with pytest.raises(GuideFilesError) as exc:
        read_guide(tmp_path)
    assert exc.value.problems == ["TU.json: units.0.seats: null (leave the key out when a fact is unknown)"]


def test_a_valid_directory_is_read_sorted_by_id() -> None:
    assert [e.university.id for e in read_guide(FIXTURES)] == ["QZ", "TU"]


def test_the_cli_checks_files_without_a_database(tmp_path: Path) -> None:
    out, err = io.StringIO(), io.StringIO()
    assert main(["guide", "--check", "--dir", str(FIXTURES)], stdout=out, stderr=err) == 0
    assert "2 universities (1 public, 1 private) valid" in out.getvalue()
    (tmp_path / "TU.json").write_text("[]", encoding="utf-8")
    out, err = io.StringIO(), io.StringIO()
    assert main(["guide", "--check", "--dir", str(tmp_path)], stdout=out, stderr=err) == 1
    assert "TU.json" in err.getvalue() and "FIX" in err.getvalue()


def test_the_committed_guide_is_valid() -> None:
    """content/universities/ itself (F075 fills it): every file passes, so a load never fails halfway."""
    read_guide(universities_dir())
