"""F014: build the bundle (cleaned HTML, subject ids, twin, release slug, source_hash); it validates against
content/catalog/bundle.schema.json and scripts/check_bundles.py. Content is never changed (Rule A1). No network."""

import copy
import html as html_lib
import importlib.util
import json
import re
from pathlib import Path
from types import ModuleType
from typing import Any

import jsonschema
import pytest

from app.importer.bundle import (
    BuiltBundle,
    Bundle,
    BundleError,
    build_bundle,
    release_slug,
    source_hash,
    unit_code,
)
from app.importer.catalog import Catalog, CatalogNote
from app.importer.exam_html import ExamSet, extract_exam_json, parse_exam_html, with_old_format_defaults
from app.importer.paths import content_dir
from app.importer.subjects import SubjectMap, UnknownSubjectError

ROOT = content_dir().parent
FIXTURES = content_dir() / "fixtures" / "publications"
CATALOG = Catalog.load(FIXTURES / "dashboard_data.sample.json")
SUBJECTS = SubjectMap.load()
SCHEMA = json.loads((content_dir() / "catalog" / "bundle.schema.json").read_text(encoding="utf-8"))
GOLDEN_BANGLA_WORD = (
    (content_dir() / "fixtures" / "mathml" / "13_bangla_text_in_formula.xml").read_text("utf-8").strip()
)


def _check_bundles_module() -> ModuleType:
    spec = importlib.util.spec_from_file_location("check_bundles", ROOT / "scripts" / "check_bundles.py")
    assert spec and spec.loader
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


CHECK_BUNDLES = _check_bundles_module()
TEX = re.compile(r"<tex(?: display)?>")  # not <text> (SVG)


def visible_text(markup: str, maths: str) -> str:
    """Text a reader sees, by a regex tag strip independent of the cleaner's parser; `maths` regions removed."""
    markup = re.sub(maths, "", markup, flags=re.S | re.I)
    markup = re.sub(r"<!--.*?-->", "", markup, flags=re.S)
    return html_lib.unescape(re.sub(r"<[^<>]*>", "", markup))


SOURCE_MATHS = r"<math\b.*?</math\s*>"
BUNDLE_MATHS = r"<tex\b[^>]*>.*?</tex>|<mathml>.*?</mathml>"


def page(name: str) -> str:
    return (FIXTURES / name).read_text(encoding="utf-8")


def build(
    note_code: str, *, twin: str | None = None, mutate: Any = None
) -> tuple[BuiltBundle, dict[str, Any], ExamSet]:
    """Build a fixture set's bundle; `mutate(raw_exam)` changes the EXAM JSON first (re-checked by the F012 parser)."""
    raw = extract_exam_json(page(f"{note_code}.offline.html"))
    if mutate:
        mutate(raw)
    note = CATALOG.get(note_code)
    exam = ExamSet.model_validate(raw)
    return build_bundle(exam, raw, note, SUBJECTS, twin_note_code=twin), raw, exam


def written(bundle: Bundle) -> dict[str, Any]:
    data: dict[str, Any] = json.loads(bundle.to_json())
    return data


def assert_valid(bundle: Bundle, tmp_path: Path) -> None:
    data = written(bundle)
    jsonschema.Draft202012Validator(SCHEMA).validate(data)
    path = tmp_path / bundle.file_name
    path.write_text(bundle.to_json(), encoding="utf-8")
    assert CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)) == []


DU_B, DU_B_RAW, DU_B_EXAM = build("DU_B_2025-26")
DU_A_EN, DU_A_EN_RAW, DU_A_EN_EXAM = build("DU_A_2025-26_EN", twin="DU_A_2025-26")


# --- release slug, source hash, unit code -------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("version", "slug"),
    [("v2 (13 Dec 2026)", "v2-2026-12-13"), ("v1 (14 Dec 2026)", "v1-2026-12-14"), ("v3", "v3"),
     (" v10 (1 Jan 2027) ", "v10-2027-01-01")],
)  # fmt: skip
def test_release_slug(version: str, slug: str) -> None:
    assert release_slug(version) == slug


@pytest.mark.parametrize(
    "version",
    ["2 (13 Dec 2026)", "v2 (13 Dek 2026)", "v2 13 Dec 2026", "", "v2 (2026-12-13)", "v২ (১৩ Dec ২০২৬)",
     "v2 (31 Feb 2026)", "v2 (0 Dec 2026)"],
)  # fmt: skip
def test_unknown_release_format_is_rejected(version: str) -> None:
    with pytest.raises(ValueError, match="release_version"):
        release_slug(version)


def test_source_hash_ignores_formatting_but_not_content() -> None:
    reordered = json.loads(json.dumps(DU_B_RAW, indent=4, sort_keys=True))
    assert source_hash(reordered) == source_hash(DU_B_RAW)
    assert re.fullmatch(r"sha256:[0-9a-f]{64}", source_hash(DU_B_RAW))
    changed = copy.deepcopy(DU_B_RAW)
    first = next(q for q in changed["questions"] if q["answer"])
    first["answer"] = "A" if first["answer"] != "A" else "B"
    assert source_hash(changed) != source_hash(DU_B_RAW)


def test_unit_code_comes_from_the_catalogue_and_must_match_the_note_code() -> None:
    assert unit_code(CATALOG.get("DU_A_2025-26")) == "A"
    assert unit_code(CATALOG.get("DU_B_2025-26")) == "B"
    wrong = CatalogNote.model_validate({**CATALOG.get("DU_B_2025-26").model_dump(by_alias=True), "unit_code": "Unit_A"})
    with pytest.raises(ValueError, match="does not match"):
        unit_code(wrong)


# --- the recorded fixtures ----------------------------------------------------------------------------------------


def test_fixture_bundles_validate_against_the_schema_and_check_bundles(tmp_path: Path) -> None:
    assert_valid(DU_B.bundle, tmp_path)
    assert_valid(DU_A_EN.bundle, tmp_path)


def test_fixture_facts() -> None:
    b, a = DU_B.bundle, DU_A_EN.bundle
    assert (len(b.questions), b.duration_min, sum(q.held for q in b.questions)) == (60, 45, 2)
    assert (len(a.questions), a.duration_min, sum(q.held for q in a.questions)) == (90, 45, 4)
    assert a.release == "v2-2026-12-13"
    assert a.file_name == "DU_A_2025-26_EN@v2-2026-12-13.json"
    assert (a.twin_note_code, b.twin_note_code) == ("DU_A_2025-26", None)
    assert (a.university.code, a.unit.code, b.unit.code) == ("DU", "A", "B")
    assert a.language == "en" and b.language == "bn"
    assert a.negative_marking == float(DU_A_EN_EXAM.negative_marking)  # from the set (Rule A3)
    assert a.source.en == DU_A_EN_EXAM.source_en and a.source.bn == DU_A_EN_EXAM.source_bn
    assert DU_B.report.held == 2 and DU_A_EN.report.held == 4


def test_subjects_are_known_ids_in_first_seen_order() -> None:
    for built, exam in ((DU_B, DU_B_EXAM), (DU_A_EN, DU_A_EN_EXAM)):
        expected: list[str] = []
        for q in exam.questions:
            subject_id = SUBJECTS.subject_id(q.subject)
            expected += [] if subject_id in expected else [subject_id]
        assert built.bundle.subjects == expected
        assert set(built.bundle.subjects) <= SUBJECTS.ids
        assert [q.subject for q in built.bundle.questions] == [SUBJECTS.subject_id(q.subject) for q in exam.questions]


def test_answers_flags_and_order_are_carried_over_exactly() -> None:
    for built, exam in ((DU_B, DU_B_EXAM), (DU_A_EN, DU_A_EN_EXAM)):
        assert [(q.id, q.num, q.answer, q.held, q.bonus_reason) for q in built.bundle.questions] == [
            (q.id, q.num, q.answer, q.held, q.bonus_reason) for q in exam.questions
        ]


def fields_of(q_source: Any) -> dict[str, str | None]:
    return {"stem": q_source.q_html, "explanation": q_source.explanation,
            **{f"option {k}": v for k, v in q_source.options.items()}}  # fmt: skip


def test_text_is_unchanged_apart_from_maths() -> None:
    for built, exam in ((DU_B, DU_B_EXAM), (DU_A_EN, DU_A_EN_EXAM)):
        for out, src in zip(built.bundle.questions, exam.questions, strict=True):
            rich = {"stem": out.stem, "explanation": out.explanation,
                    **{f"option {k}": getattr(out.options, k) for k in "ABCD"}}  # fmt: skip
            for name, source in fields_of(src).items():
                if source is None:
                    assert rich[name] is None
                    continue
                got = rich[name]
                assert got is not None
                assert visible_text(got.html, BUNDLE_MATHS) == visible_text(source, SOURCE_MATHS), (out.id, name)
                assert len(TEX.findall(got.html)) == len(re.findall(r"<math\b", source)), (out.id, name)


def test_every_formula_of_the_english_fixture_is_latex() -> None:
    questions = DU_A_EN.bundle.questions
    fields = [f for q in questions for f in (q.stem, q.explanation, q.options.A, q.options.B, q.options.C, q.options.D)]
    assert all(f.latex_ok for f in fields if f is not None)
    assert DU_A_EN.report.latex_fallbacks == []
    assert sum(len(TEX.findall(f.html)) for f in fields if f is not None) == 295  # Content_Pipeline §5


def test_inline_svg_diagrams_are_kept() -> None:
    q10 = next(q for q in DU_A_EN.bundle.questions if q.id == "du25a_10")
    assert "<svg" in q10.stem.html and 'viewBox="0 0 160 72"' in q10.stem.html
    q22 = next(q for q in DU_A_EN.bundle.questions if q.id == "du25a_22")
    assert all("<svg" in getattr(q22.options, k).html for k in "ABCD")
    assert all("style=" not in q.stem.html for q in DU_A_EN.bundle.questions)


def test_json_is_sorted_pretty_and_deterministic() -> None:
    text = DU_A_EN.bundle.to_json()
    assert text.endswith("}\n") and text.startswith('{\n  "academic_year"')
    again, _, _ = build("DU_A_2025-26_EN", twin="DU_A_2025-26")
    assert again.bundle.to_json() == text
    assert written(DU_A_EN.bundle)["schema"] == "studyroom.bundle/1"


def test_schema_is_valid_and_agrees_with_the_model() -> None:
    jsonschema.Draft202012Validator.check_schema(SCHEMA)
    model_fields = {f.alias or name for name, f in Bundle.model_fields.items()}
    # optional: F115 a paper's own mark per right answer, and where its exam rules were found
    optional = {"set_label", "twin_note_code", "mark_per_correct", "rules_source"}
    assert model_fields == set(SCHEMA["properties"]) == set(SCHEMA["required"]) | optional
    defs = SCHEMA["$defs"]
    question = written(DU_B.bundle)["questions"][0]
    # optional: F104 several keys, F106 not scored (absent on an ordinary question)
    assert set(question) == set(defs["question"]["properties"]) - {"accepted", "not_scored"}
    assert set(question["stem"]) == set(defs["rich"]["required"]) == {"html", "latex_ok"}
    assert all(defs[name]["additionalProperties"] is False for name in ("rich", "label", "coded_label", "question"))


@pytest.mark.parametrize(
    ("change", "message"),
    [
        (lambda b: b.update(twin_note_code="du_a"), "twin_note_code"),
        (lambda b: b.update(release="v২"), "release"),
        (lambda b: b["questions"][0]["stem"].pop("latex_ok"), "latex_ok"),
        (lambda b: b["university"].update(extra="x"), "university"),
        (lambda b: b["questions"][0].update(accepted=[b["questions"][0]["answer"]]), "accepted"),  # F104: one only
        (lambda b: b["questions"][0].update(accepted=["A", "A"]), "accepted"),
    ],
)
def test_schema_and_check_bundles_reject_what_the_model_rejects(change: Any, message: str, tmp_path: Path) -> None:
    data = written(DU_B.bundle)
    change(data)
    with pytest.raises(jsonschema.ValidationError):
        jsonschema.Draft202012Validator(SCHEMA).validate(data)
    with pytest.raises(ValueError):
        Bundle.model_validate(data)
    if message != "university":  # check_bundles mirrors the content rules, not every key
        path = tmp_path / DU_B.bundle.file_name
        path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        assert any(message in e for e in CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)))


def test_check_bundles_does_not_take_plain_text_for_an_event_attribute(tmp_path: Path) -> None:
    def text(raw: dict[str, Any]) -> None:
        raw["questions"][0]["q_html"] = "If one = 1 and some onion = 2, find x."

    built, _, _ = build("DU_B_2025-26", mutate=text)
    assert_valid(built.bundle, tmp_path)


# --- null answers, blank explanations, fallbacks, removed HTML ----------------------------------------------------


def _held_null_answer_and_blank_explanation(raw: dict[str, Any]) -> None:
    held = next(q for q in raw["questions"] if q["held"])
    held["answer"] = None
    held["explanation"] = ""


def test_held_question_with_null_answer_and_no_explanation(tmp_path: Path) -> None:
    built, _, _ = build("DU_B_2025-26", mutate=_held_null_answer_and_blank_explanation)
    held = next(q for q in built.bundle.questions if q.held)
    assert held.answer is None and held.explanation is None
    assert_valid(built.bundle, tmp_path)


def test_a_null_answer_on_a_scored_question_is_rejected_everywhere(tmp_path: Path) -> None:
    data = written(DU_B.bundle)
    scored = next(q for q in data["questions"] if not q["held"])
    scored["answer"] = None
    path = tmp_path / DU_B.bundle.file_name
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    assert any("neither held nor bonus" in e for e in CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)))
    with pytest.raises(jsonschema.ValidationError):
        jsonschema.Draft202012Validator(SCHEMA).validate(data)
    with pytest.raises(ValueError, match="neither held nor bonus"):
        Bundle.model_validate(data)


def test_a_bonus_question_with_no_answer_is_kept_and_counted(tmp_path: Path) -> None:
    def bonus(raw: dict[str, Any]) -> None:
        q = next(q for q in raw["questions"] if not q["held"])
        q["answer"], q["bonus_reason"] = None, "No option is correct"

    built, _, _ = build("DU_B_2025-26", mutate=bonus)
    q = next(q for q in built.bundle.questions if q.bonus_reason)
    assert (q.answer, q.held, q.bonus_reason) == (None, False, "No option is correct")
    assert (built.report.bonus, built.report.held) == (1, 2)
    assert_valid(built.bundle, tmp_path)


def test_the_svg_field_is_cleaned_too(tmp_path: Path) -> None:
    def svg(raw: dict[str, Any]) -> None:
        raw["questions"][0]["svg"] = '<svg viewBox="0 0 9 9" onload="x()"><circle r="1"/></svg>'

    built, _, _ = build("DU_B_2025-26", mutate=svg)
    assert built.bundle.questions[0].svg == '<svg viewBox="0 0 9 9"><circle r="1"/></svg>'
    assert [(i.field, i.detail) for i in built.report.html_removed] == [("svg", "<svg onload>")]
    assert_valid(built.bundle, tmp_path)


def test_a_formula_that_cannot_convert_is_reported_and_kept(tmp_path: Path) -> None:
    def add_formula(raw: dict[str, Any]) -> None:
        raw["questions"][0]["explanation"] = "see " + GOLDEN_BANGLA_WORD

    built, _, _ = build("DU_B_2025-26", mutate=add_formula)
    q = built.bundle.questions[0]
    assert q.explanation is not None and not q.explanation.latex_ok
    assert q.explanation.html.startswith("see <mathml><math")
    assert [(i.question_id, i.field) for i in built.report.latex_fallbacks] == [(q.id, "explanation")]
    assert_valid(built.bundle, tmp_path)


def test_harmless_html_is_removed_and_reported(tmp_path: Path) -> None:
    def add_markup(raw: dict[str, Any]) -> None:
        raw["questions"][0]["q_html"] += (
            '<div style="margin:0">tail</div><script>alert(1)</script><b onclick="x()">b</b>'
        )

    built, _, _ = build("DU_B_2025-26", mutate=add_markup)
    stem = built.bundle.questions[0].stem.html
    assert stem.endswith("<p>tail</p><b>b</b>")
    issue = built.report.html_removed[0]
    assert issue.field == "stem" and "<script> and its content" in issue.detail and "<b onclick>" in issue.detail
    assert_valid(built.bundle, tmp_path)


@pytest.mark.parametrize(
    ("markup", "problem"),
    [
        ('<span style="text-decoration:underline">go</span>', "<span style>"),  # meaning would change
        ("<x-word>y</x-word>", "unknown element <x-word>"),
        ("if a<b and b>c then", "<b and>"),  # text would be lost
        ("<tex>\\href{javascript:x}{y}</tex>", "only our maths converter may write"),  # forged maths markup
        ("<mathml>raw</mathml>", "only our maths converter may write"),
        ("text<o:p></o:p>", "malformed or prefixed tag"),  # MS Word leftovers would show as text
        ('<img src="data:image/png;base64,AAAA"alt="graph">', "malformed or prefixed tag"),
        ("<m:math><m:mi>x</m:mi></m:math>", "malformed or prefixed tag"),
        (" x <! y and more words", "malformed or prefixed tag"),  # an unfinished <! would eat the rest
        (" a <!-- open comment and more words", "malformed or prefixed tag"),
    ],
)
def test_a_lossy_or_forged_field_refuses_the_whole_set(markup: str, problem: str) -> None:
    def add(raw: dict[str, Any]) -> None:
        raw["questions"][3]["options"]["B"] += markup

    with pytest.raises(BundleError, match="bundle not built") as info:
        build("DU_B_2025-26", mutate=add)
    message = str(info.value)
    assert problem in message and "option B" in message
    assert "\nWHY    " in message and "\nFIX    " in message


def test_the_visible_text_backstop_catches_a_cleaner_bug(monkeypatch: pytest.MonkeyPatch) -> None:
    """Even if the cleaner silently dropped text, the independent check refuses the set."""
    import app.importer.bundle as bundle_module
    from app.importer.html_clean import CleanResult

    monkeypatch.setattr(bundle_module, "clean_html", lambda markup: CleanResult(html=markup[:-3]))
    with pytest.raises(BundleError, match="the visible text would change"):
        build("DU_B_2025-26")


def test_a_stray_less_than_in_text_is_kept(tmp_path: Path) -> None:
    def add(raw: dict[str, Any]) -> None:
        raw["questions"][0]["q_html"] = "If 0<x<1 then find y"

    built, _, _ = build("DU_B_2025-26", mutate=add)
    assert built.bundle.questions[0].stem.html == "If 0&lt;x&lt;1 then find y"
    assert_valid(built.bundle, tmp_path)


@pytest.mark.parametrize(
    ("stem", "kept"),
    [
        ("if a < b and c > d", "if a &lt; b and c &gt; d"),  # the backstop must not refuse a correct inequality
        ('<img src="data:image/png;base64,AAAA" alt="a<b">', '<img src="data:image/png;base64,AAAA" alt="a&lt;b">'),
        ("\u0995<\u0996 \u0996>\u0997", "\u0995&lt;\u0996 \u0996&gt;\u0997"),  # Bangla letters around < and >
    ],
)
def test_correct_less_than_and_greater_than_signs_build(stem: str, kept: str) -> None:
    def add(raw: dict[str, Any]) -> None:
        raw["questions"][0]["q_html"] = stem

    built, _, _ = build("DU_B_2025-26", mutate=add)
    assert built.bundle.questions[0].stem.html == kept


def test_the_svg_field_gets_the_same_checks() -> None:
    def add(raw: dict[str, Any]) -> None:
        raw["questions"][0]["svg"] = "<tex>x</tex>"

    with pytest.raises(BundleError, match="only our maths converter may write"):
        build("DU_B_2025-26", mutate=add)


# --- errors -------------------------------------------------------------------------------------------------------


def test_unknown_subject_fails_with_a_fix() -> None:
    def rename(raw: dict[str, Any]) -> None:
        raw["questions"][0]["subject"] = "Astrology"

    with pytest.raises(UnknownSubjectError, match="Astrology"):
        build("DU_B_2025-26", mutate=rename)


def test_page_and_note_must_be_the_same_set() -> None:
    raw = extract_exam_json(page("DU_B_2025-26.offline.html"))
    exam = ExamSet.model_validate(raw)
    with pytest.raises(BundleError, match="different sets") as info:
        build_bundle(exam, raw, CATALOG.get("DU_A_2025-26"), SUBJECTS, twin_note_code=None)
    assert "\nWHY    " in str(info.value) and "\nFIX    " in str(info.value)


def test_a_set_cannot_be_its_own_twin() -> None:
    with pytest.raises(BundleError, match="own twin"):
        build("DU_B_2025-26", twin="DU_B_2025-26")


def test_bad_release_version_is_an_error() -> None:
    def bad(raw: dict[str, Any]) -> None:
        raw["release_version"] = "second edition"

    with pytest.raises(BundleError, match="release_version"):
        build("DU_B_2025-26", mutate=bad)


def test_source_hash_is_of_the_raw_exam_and_a_stale_raw_is_refused() -> None:
    assert DU_B.bundle.source_hash == source_hash(DU_B_RAW)
    stale = copy.deepcopy(DU_B_RAW)
    q = next(q for q in stale["questions"] if q["answer"])
    q["answer"] = "A" if q["answer"] != "A" else "B"
    with pytest.raises(BundleError, match="not the one the checked set was parsed from"):
        build_bundle(DU_B_EXAM, stale, CATALOG.get("DU_B_2025-26"), SUBJECTS, twin_note_code=None)


def test_parse_then_build_matches_the_f012_parser() -> None:
    exam = parse_exam_html(page("DU_B_2025-26.offline.html"), CATALOG.get("DU_B_2025-26"))
    assert exam == DU_B_EXAM


# --- F101: line breaks in the recorded formulas, through the builder's own field path -----------------------------


def _rich_field(source: str) -> tuple[str, bool, list[str]]:
    from app.importer.bundle import BundleReport, _Problems, _rich  # internal: the builder's own field path

    report, problems = BundleReport(), _Problems()
    rich = _rich(source, "q1", "option A", report, problems)
    return rich.html, rich.latex_ok, problems.items + problems.forged


def _golden(name: str) -> str:
    return (content_dir() / "fixtures" / "mathml" / f"{name}.xml").read_text("utf-8").strip()


def test_a_break_at_the_end_of_a_formula_passes_the_builder() -> None:
    html, latex_ok, problems = _rich_field(f"(i) {_golden('19_trailing_line_break')}")
    assert problems == [] and latex_ok
    assert html.startswith("(i) <tex>") and html.endswith(r"\Delta H=-111kj/mol</tex>")


def test_a_break_between_parts_still_refuses_the_set() -> None:
    # unlisted, a break between parts refuses the set; JU_A_2017-18_S1 Q15 comes in only via the reviewed list (F106)
    html, latex_ok, problems = _rich_field(_golden("20_line_break_between_fractions"))
    assert not latex_ok
    assert html.startswith("<mathml>")
    assert problems


# --- F102: a page listed out of order is built in number order, and the report says so ----------------------------


def test_out_of_order_page_builds_the_same_bundle_and_notes_the_sort() -> None:
    in_order, _, _ = build("DU_B_2025-26")
    reversed_page, _, _ = build("DU_B_2025-26", mutate=lambda raw: raw["questions"].reverse())
    assert in_order.report.notes == []
    assert reversed_page.report.notes == ["questions sorted by number: the page lists them out of order"]
    same = written(reversed_page.bundle)
    expected = written(in_order.bundle)
    assert same.pop("source_hash") != expected.pop("source_hash")  # the page differs, so does its hash
    assert same == expected  # every question, answer and option exactly as in the ordered page


# --- F103: an older-format page is built with the defaults and the report says so ----------------------------------

OLD_BUILDS = CatalogNote.model_validate(
    {  # DU_A_2015-16 as the live catalogue listed it on 2026-12-28
        "note_code": "DU_A_2015-16",
        "university_code": "DU",
        "unit_code": "Unit_A",
        "unit_label": "Unit-A",
        "academic_year": "2015-16",
        "edition_version": "English-Version",
        "total_questions": 169,
        "bonus_questions": 2,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_A/2015-16/"
        "Campus365_DU_Unit-A_Admission-2015-16_English-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-12 07:54:34",
    }
)


def test_the_recorded_old_format_page_builds_with_its_defaults_noted() -> None:
    from tests.importer.test_exam_html import OLD_BONUS

    html = page("DU_A_2015-16.offline.html")
    raw = extract_exam_json(html)
    built = build_bundle(parse_exam_html(html, OLD_BUILDS), raw, OLD_BUILDS, SUBJECTS, twin_note_code=None)
    data = written(built.bundle)
    assert data["release"] == "v1-2026-12-12"
    assert built.report.held == 0 and built.report.bonus == 2
    assert (
        "older page format (no held flags, no release_version): read as not held, 2 unanswered question(s) as bonus, "
        "release v1 (12 Dec 2026) from the catalogue's update date"
    ) in built.report.notes
    bonus = [q for q in data["questions"] if q["bonus_reason"] is not None]
    assert len(bonus) == 2 and all(q["answer"] is None and q["bonus_reason"] == OLD_BONUS for q in bonus)
    by_id = {q["id"]: q for q in raw["questions"]}
    assert all(q["answer"] == by_id[q["id"]]["answer"] for q in data["questions"])  # every key as on the page
    published = extract_exam_json(html)
    assert raw == published  # the defaults are applied to a copy: the caller's page is untouched
    assert built.bundle.source_hash == source_hash(published)  # the hash is of the page as published


CLOSED_MATHS = OLD_BUILDS.model_copy(
    update={  # DU_A_2018-19 as the live catalogue listed it on 2026-12-28 (its formulas leave elements open)
        "note_code": "DU_A_2018-19",
        "academic_year": "2018-19",
        "total_questions": 165,
        "bonus_questions": 4,
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_A/2018-19/"
        "Campus365_DU_Unit-A_Admission-2018-19_English-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-12 07:31:12",
    }
)


def test_formulas_closed_like_a_browser_are_listed_in_one_note() -> None:
    html = page("DU_A_2018-19.offline.html")
    raw = extract_exam_json(html)
    built = build_bundle(parse_exam_html(html, CLOSED_MATHS), raw, CLOSED_MATHS, SUBJECTS, twin_note_code=None)
    (note,) = [n for n in built.report.notes if "left open before </math>" in n]
    assert note.startswith("95 formula(s) had elements left open before </math>, closed there as browsers do: ")
    assert note.endswith(" more")  # the first 10 fields are named, the rest counted
    q81 = next(q for q in written(built.bundle)["questions"] if q["num"] == 81)
    assert q81["explanation"]["latex_ok"] and q81["explanation"]["html"].count("<tex>") >= 1
    assert r"=15\times16=240</tex>" in q81["explanation"]["html"]  # the recorded golden 22 formula, closed


def test_an_old_format_page_with_other_broken_markup_is_still_refused() -> None:
    from tests.importer.test_exam_html import OLD_HTML, OLD_NOTE

    with pytest.raises(BundleError, match="unknown element <frac>"):  # DU_A_2016-17 Q68: a typo the source must fix
        build_bundle(
            parse_exam_html(OLD_HTML, OLD_NOTE), extract_exam_json(OLD_HTML), OLD_NOTE, SUBJECTS, twin_note_code=None
        )


# --- F104: several listed options reach the bundle, and nothing else changes ---------------------------------------


def test_several_listed_options_reach_the_bundle(tmp_path: Path) -> None:
    built, _, _ = build("DU_B_2025-26", mutate=lambda raw: raw["questions"][6].update(answer="A,B,D"))
    data = written(built.bundle)
    q7 = data["questions"][6]
    assert (q7["answer"], q7["accepted"]) == ("A", ["A", "B", "D"])
    assert all("accepted" not in q for i, q in enumerate(data["questions"]) if i != 6)
    jsonschema.validate(data, SCHEMA)
    path = tmp_path / built.bundle.file_name
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    assert CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)) == []


def test_a_one_key_question_is_written_exactly_as_before() -> None:
    # stored releases are immutable: a question without several keys must not gain an "accepted" key (F104)
    data = written(build("DU_B_2025-26")[0].bundle)
    assert all("accepted" not in q for q in data["questions"])


def test_an_accepted_list_without_the_answer_is_refused_by_the_model_and_check_bundles(tmp_path: Path) -> None:
    # JSON Schema can't compare two fields; the model and scripts/check_bundles.py do (F104)
    data = written(DU_B.bundle)
    first = data["questions"][0]
    first["accepted"] = [c for c in "ABCD" if c != first["answer"]][:2]
    with pytest.raises(ValueError, match="accepted"):
        Bundle.model_validate(data)
    path = tmp_path / DU_B.bundle.file_name
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    assert any("accepted" in e for e in CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)))


# --- F105: five options reach the bundle; a four-option question is written as before ------------------------------


def _build_fixture(name: str, note: CatalogNote) -> BuiltBundle:
    html = page(f"{name}.offline.html")
    return build_bundle(parse_exam_html(html, note), extract_exam_json(html), note, SUBJECTS, twin_note_code=None)


FIVE_BUILDS = CatalogNote.model_validate(
    {  # DU_C_2016-17 as the live catalogue listed it on 2026-12-28: 119 questions, every one A-E
        "note_code": "DU_C_2016-17",
        "university_code": "DU",
        "unit_code": "Unit_C",
        "unit_label": "Unit-C",
        "academic_year": "2016-17",
        "edition_version": "Bangla-Version",
        "total_questions": 119,
        "bonus_questions": 0,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_C/2016-17/"
        "Campus365_DU_Unit-C_Admission-2016-17_Bangla-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-13 23:14:41",
    }
)


def test_a_five_option_paper_builds_with_option_e(tmp_path: Path) -> None:
    built = _build_fixture("DU_C_2016-17", FIVE_BUILDS)
    data = written(built.bundle)
    assert all(sorted(q["options"]) == ["A", "B", "C", "D", "E"] for q in data["questions"])
    assert sum(q["answer"] == "E" for q in data["questions"]) == 15
    jsonschema.validate(data, SCHEMA)
    path = tmp_path / built.bundle.file_name
    path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    assert CHECK_BUNDLES.check_bundle(path, set(SUBJECTS.ids)) == []


def test_a_mixed_paper_writes_e_only_where_the_question_has_it() -> None:
    def one_five(raw: dict[str, Any]) -> None:
        raw["questions"][6]["options"]["E"] = "a fifth option"

    data = written(build("DU_B_2025-26", mutate=one_five)[0].bundle)
    sizes = [len(q["options"]) for q in data["questions"]]
    assert (sizes.count(4), sizes.count(5)) == (59, 1)
    assert all("E" not in q["options"] for q in data["questions"] if len(q["options"]) == 4)


def test_a_four_option_bundle_has_no_option_e_key() -> None:
    assert all("E" not in q["options"] for q in written(DU_B.bundle)["questions"])


# --- F106: questions shown but never scored (D-083) ----------------------------------------------------------------

FIGURE_NOTE = "<small>[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]</small>"


FIGURE_PAPER = CatalogNote.model_validate(
    {  # DU_A_2015-16_BN as the live catalogue listed it on 2026-12-28: Q7, Q13, Q59 need their figure
        "note_code": "DU_A_2015-16_BN",
        "university_code": "DU",
        "unit_code": "Unit_A",
        "unit_label": "Unit-A",
        "academic_year": "2015-16",
        "edition_version": "Bangla-Version",
        "total_questions": 180,
        "bonus_questions": 0,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_A/2015-16/"
        "Campus365_DU_Unit-A_Admission-2015-16_Bangla-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-18 10:47:09",
    }
)
PNG = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6360000002000154a24f5d"
    "0000000049454e44ae426082"
)


def _figures(tmp_path: Path, entries: dict[str, dict[str, str]], code: str = "DU_A_2015-16_BN") -> Path:
    (tmp_path / code).mkdir(exist_ok=True)
    for qid in entries:
        (tmp_path / code / f"{qid}.png").write_bytes(PNG)
    manifest = {code: {qid: {"file": f"{code}/{qid}.png", "source": "https://example.org/scan", "checked": "test",
                             **extra} for qid, extra in entries.items()}}  # fmt: skip
    (tmp_path / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    return tmp_path


def test_a_figure_only_in_the_original_paper_is_not_scored(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    (tmp_path / "manifest.json").write_text("{}", encoding="utf-8")
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: tmp_path)  # none of ours: the bank's page as it is
    built = _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)
    data = written(built.bundle)
    marked = {q["num"]: q.get("not_scored") for q in data["questions"] if "not_scored" in q}
    assert marked == {7: "figure_missing", 13: "figure_missing", 59: "figure_missing"}
    q7 = next(q for q in data["questions"] if q["num"] == 7)
    assert "[চিত্রটি মূল প্রশ্নপত্রে আছে / figure in the original paper]" in q7["stem"]["html"]  # text kept
    assert q7["held"] is False  # the source's flag and key are untouched (Rule A1)
    assert any("3 question(s) not scored" in n for n in built.report.notes)


def test_a_figure_note_question_on_the_answerable_list_is_scored() -> None:
    # the human's answer (D-083): DU_IBA_2019-20 Q39, Q44, Q47 are answerable from their text
    from tests.importer.test_exam_html import FIVE_NOTE

    built = _build_fixture("DU_IBA_2019-20", FIVE_NOTE)
    data = written(built.bundle)
    assert all("not_scored" not in q for q in data["questions"])
    q39 = next(q for q in data["questions"] if q["num"] == 39)
    assert "figure in the original paper" in q39["stem"]["html"]  # the bank's note is still shown
    assert any("3 question(s) with the figure note scored" in n for n in built.report.notes)


def test_the_banks_own_figure_replaces_ours(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    monkeypatch.setattr(bundle_module, "figures_dir", lambda: _figures(tmp_path, {"dua201516_1_07": {}}))
    html = page("DU_A_2015-16_BN.offline.html")
    raw = extract_exam_json(html)
    q7 = next(q for q in raw["questions"] if q["num"] == 7)
    q7["svg"] = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><line x1="0" y1="0" x2="9" y2="9"/></svg>'
    exam = ExamSet.model_validate(with_old_format_defaults(raw, FIGURE_PAPER)[0])
    built = build_bundle(exam, raw, FIGURE_PAPER, SUBJECTS, twin_note_code=None)
    shown = next(q for q in written(built.bundle)["questions"] if q["num"] == 7)
    assert "not_scored" not in shown and "<img" not in shown["stem"]["html"]  # theirs is shown, ours not added
    assert re.fullmatch(r"v[0-9]+(-[0-9]{4}-[0-9]{2}-[0-9]{2})?", built.bundle.release)  # no figure of ours: no -f
    assert any("not used" in n and "dua201516_1_07" in n for n in built.report.notes)


def test_a_figure_for_a_question_not_in_the_set_is_reported(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    monkeypatch.setattr(bundle_module, "figures_dir", lambda: _figures(tmp_path, {"no_such_question": {}}))
    built = _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)
    assert any("not in this set: no_such_question" in n for n in built.report.notes)


@pytest.mark.parametrize(
    ("extra", "problem"),
    [({"checked": ""}, "needs `checked`"), ({"source": "http://example.org"}, "https source")],
)
def test_a_figure_entry_must_say_where_it_came_from_and_how_it_was_checked(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, extra: dict[str, str], problem: str
) -> None:
    from app.importer import bundle as bundle_module

    monkeypatch.setattr(bundle_module, "figures_dir", lambda: _figures(tmp_path, {"dua201516_1_07": extra}))
    with pytest.raises(BundleError, match=problem):
        _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)


def test_a_figure_file_must_be_what_its_name_says(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    root = _figures(tmp_path, {"dua201516_1_07": {}})
    (root / "DU_A_2015-16_BN" / "dua201516_1_07.png").write_bytes(b"GIF89a not a png")
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: root)
    with pytest.raises(BundleError, match="not a image/png file"):
        _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)


def test_a_question_the_source_shows_broken_comes_in_only_when_listed(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    # JU_A_2017-18_S1 Q15 (broken LaTeX) is on content/catalog/not_scored.json: built, shown as it comes, not scored
    from app.importer import bundle as bundle_module

    note = CatalogNote.model_validate(
        {"note_code": "JU_A_2017-18_S1", "university_code": "JU", "unit_code": "Unit_A", "unit_label": "Unit-A",
         "academic_year": "2017-18", "set_label": "Set-7", "edition_version": "Bangla-Version", "total_questions": 80,
         "bonus_questions": 0, "status": "PUBLISHED",
         "offline_html_url": "files/publications/Jahangirnagar_University/Unit_A/2017-18/"
         "Campus365_JU_Unit-A_Admission-2017-18_Set-7_Bangla-Version_Offline-Interactive-Exam.html",
         "updated_at": "2026-12-19 10:28:08"}
    )  # fmt: skip
    data = written(_build_fixture("JU_A_2017-18_S1", note).bundle)
    q15 = next(q for q in data["questions"] if q["num"] == 15)
    assert (q15["not_scored"], q15["answer"]) == ("display_broken", "A")
    assert [q.get("not_scored") for q in data["questions"]].count("display_broken") == 1
    unlisted = tmp_path / "not_scored.json"
    real = json.loads((content_dir() / "catalog" / "not_scored.json").read_text(encoding="utf-8"))
    unlisted.write_text(json.dumps({**real, "questions": {}}), encoding="utf-8")
    monkeypatch.setattr(bundle_module, "not_scored_file", lambda: unlisted)
    with pytest.raises(BundleError, match="linebreak"):  # off the list, its broken maths refuses the set
        _build_fixture("JU_A_2017-18_S1", note)


def test_small_text_other_than_the_figure_note_is_still_refused() -> None:
    def other_small(raw: dict[str, Any]) -> None:
        raw["questions"][6]["q_html"] += " <small>(see the table)</small>"

    with pytest.raises(BundleError, match="<small>"):
        build("DU_B_2025-26", mutate=other_small)


def test_a_lone_blank_option_e_is_shown_and_not_scored() -> None:
    from tests.importer.test_exam_html import MIXED_NOTE

    data = written(_build_fixture("JU_A_2021-22_S1", MIXED_NOTE).bundle)
    q75 = next(q for q in data["questions"] if q["num"] == 75)
    assert (q75["not_scored"], q75["answer"], q75["options"]["E"]["html"]) == ("blank_option", "C", "Blank")
    q71 = next(q for q in data["questions"] if q["num"] == 71)
    assert (q71["held"], q71.get("not_scored")) == (True, "blank_option")


def test_a_question_on_the_reviewed_list_is_not_scored(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    listed = tmp_path / "not_scored.json"
    first = extract_exam_json(page("DU_B_2025-26.offline.html"))["questions"][0]["id"]
    note = json.loads((content_dir() / "catalog" / "not_scored.json").read_text(encoding="utf-8"))["figure_note"]
    listed.write_text(
        json.dumps({"figure_note": note, "questions": {"DU_B_2025-26": {first: "display_broken"}}}), encoding="utf-8"
    )
    monkeypatch.setattr(bundle_module, "not_scored_file", lambda: listed)
    data = written(build("DU_B_2025-26")[0].bundle)
    assert [q.get("not_scored") for q in data["questions"]].count("display_broken") == 1
    assert data["questions"][0]["not_scored"] == "display_broken"


def test_a_scored_question_is_written_exactly_as_before() -> None:
    assert all("not_scored" not in q for q in written(DU_B.bundle)["questions"])  # stored releases are immutable


def test_a_checked_figure_is_attached_and_the_question_is_scored(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    from app.importer import bundle as bundle_module

    empty = tmp_path / "empty"
    empty.mkdir()
    (empty / "manifest.json").write_text("{}", encoding="utf-8")
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: empty)
    plain = written(_build_fixture("DU_A_2015-16_BN", FIGURE_PAPER).bundle)  # no figure of ours
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: _figures(tmp_path, {"dua201516_1_07": {}}))
    built = _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)
    data = written(built.bundle)
    q7 = next(q for q in data["questions"] if q["num"] == 7)
    assert "not_scored" not in q7
    assert '<img src="data:image/png;base64,' in q7["stem"]["html"]
    assert [q.get("not_scored") for q in data["questions"]].count("figure_missing") == 2
    assert re.fullmatch(re.escape(plain["release"]) + r"-f[0-9a-f]{8}", data["release"])  # a release of their own
    assert any("figure(s) attached from content/figures" in n for n in built.report.notes)


# --- F107: an SVG figure from the bank's twin paper, cleaned like the bank's own --------------------------------------

SVG_FIGURE = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10"><line x1="0" y1="5" x2="20" y2="5"/></svg>'


def test_an_svg_figure_is_inlined_after_cleaning(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    from app.importer import bundle as bundle_module

    root = _figures(tmp_path, {"dua201516_1_07": {}})
    (root / "DU_A_2015-16_BN" / "dua201516_1_07.png").unlink()
    (root / "DU_A_2015-16_BN" / "dua201516_1_07.svg").write_text(SVG_FIGURE, encoding="utf-8")
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    manifest["DU_A_2015-16_BN"]["dua201516_1_07"]["file"] = "DU_A_2015-16_BN/dua201516_1_07.svg"
    (root / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: root)
    data = written(_build_fixture("DU_A_2015-16_BN", FIGURE_PAPER).bundle)
    q7 = next(q for q in data["questions"] if q["num"] == 7)
    assert re.fullmatch(r"v[0-9]+-[0-9]{4}-[0-9]{2}-[0-9]{2}-f[0-9a-f]{8}", data["release"])
    assert "not_scored" not in q7
    assert q7["stem"]["html"].endswith(f"<p>{SVG_FIGURE}</p>")  # exactly the file, after the bank's own note


@pytest.mark.parametrize(
    ("svg", "problem"),
    [
        ('<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>', "would change when cleaned"),
        ('<svg xmlns="http://www.w3.org/2000/svg"><a href="https://x.example"><line/></a></svg>', "would change"),
        ('<svg xmlns="http://www.w3.org/2000/svg"><line onclick="x()" x1="0"/></svg>', "would change when cleaned"),
        ('<svg xmlns="http://www.w3.org/2000/svg" style="fill:url(https://x.example)"><line/></svg>', "would change"),
        ('<svg xmlns="http://www.w3.org/2000/svg"><linearGradient/></svg>', "would change when cleaned"),
        ('<svg xmlns="http://www.w3.org/2000/svg"><!-- c --><line/></svg>', "would change when cleaned"),
        ('<svg xmlns="http://www.w3.org/2000/svg"><text>&#937;</text></svg>', "would change when cleaned"),
        ('<svg xmlns="http://www.w3.org/2000/svg"></svg><p>Answer is C</p><svg></svg>', "must be one <svg>"),
        ("<p>not an svg</p>", "must be one <svg>"),
    ],
)
def test_an_svg_figure_the_cleaner_would_change_is_refused(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path, svg: str, problem: str
) -> None:
    from app.importer import bundle as bundle_module

    root = _figures(tmp_path, {"dua201516_1_07": {}})
    (root / "DU_A_2015-16_BN" / "dua201516_1_07.svg").write_text(svg, encoding="utf-8")
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    manifest["DU_A_2015-16_BN"]["dua201516_1_07"]["file"] = "DU_A_2015-16_BN/dua201516_1_07.svg"
    (root / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    monkeypatch.setattr(bundle_module, "figures_dir", lambda: root)
    with pytest.raises(BundleError, match=re.escape(problem)):
        _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)


def test_the_repository_figures_attach_to_their_questions() -> None:
    # F107: content/figures/ as committed (the bank's own twin figures) scores DU_A_2015-16_BN Q59
    data = written(_build_fixture("DU_A_2015-16_BN", FIGURE_PAPER).bundle)
    q59 = next(q for q in data["questions"] if q["num"] == 59)
    assert "not_scored" not in q59 and "<svg" in q59["stem"]["html"]
    assert re.fullmatch(r"v[0-9]+-[0-9]{4}-[0-9]{2}-[0-9]{2}-f[0-9a-f]{8}", data["release"])


def test_every_committed_figure_passes_the_importers_checks() -> None:
    # check_figures.py checks the manifest's shape; this proves the importer would attach every committed figure
    from app.importer.bundle import _load_figures

    manifest = json.loads((content_dir() / "figures" / "manifest.json").read_text(encoding="utf-8"))
    for code, entries in manifest.items():
        assert set(_load_figures(code)) == set(entries), code


def test_a_missing_figure_manifest_refuses_the_set(monkeypatch: pytest.MonkeyPatch, tmp_path: Path) -> None:
    # F108: the deploy image once lacked content/figures, and every figure was silently dropped
    from app.importer import bundle as bundle_module

    monkeypatch.setattr(bundle_module, "figures_dir", lambda: tmp_path)
    with pytest.raises(BundleError, match=re.escape("manifest.json is missing")):
        _build_fixture("DU_A_2015-16_BN", FIGURE_PAPER)
