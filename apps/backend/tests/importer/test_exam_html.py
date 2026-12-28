"""F012: parse a set's offline exam HTML into a typed model; ERROR/WHY/FIX on any mismatch. No network."""

import json
from collections.abc import Callable
from decimal import Decimal
from typing import Any

import httpx
import pytest
import respx

from app.importer.catalog import Catalog, CatalogNote
from app.importer.exam_html import EXAM_MARKER, ExamParseError, extract_exam_json, fetch_exam, parse_exam_html
from app.importer.fetch import Fetcher
from app.importer.paths import content_dir

FIXTURES = content_dir() / "fixtures" / "publications"
CATALOG = Catalog.load(FIXTURES / "dashboard_data.sample.json")
BASE = "https://publications.example"


def html_of(name: str) -> str:
    return (FIXTURES / name).read_text(encoding="utf-8")


DU_B_HTML = html_of("DU_B_2025-26.offline.html")
DU_A_EN_HTML = html_of("DU_A_2025-26_EN.offline.html")
DU_B = CATALOG.get("DU_B_2025-26")
DU_A_EN = CATALOG.get("DU_A_2025-26_EN")


def with_exam(mutate: Callable[[dict[str, Any]], object], html: str = DU_B_HTML) -> str:
    """The fixture page with its EXAM object changed by `mutate`, everything else byte-identical."""
    start = html.index(EXAM_MARKER) + len(EXAM_MARKER)
    exam, end = json.JSONDecoder().raw_decode(html, start)
    mutate(exam)
    return html[:start] + json.dumps(exam, ensure_ascii=False) + html[end:]


def question(exam: dict[str, Any], num: int) -> dict[str, Any]:
    found: dict[str, Any] = next(q for q in exam["questions"] if q["num"] == num)
    return found


def first_held(exam: dict[str, Any]) -> dict[str, Any]:
    found: dict[str, Any] = next(q for q in exam["questions"] if q["held"])
    return found


def assert_error_why_fix(exc: ExamParseError, *needles: str) -> None:
    message = str(exc)
    assert message.startswith("ERROR  ")
    assert "\nWHY    " in message
    assert "\nFIX    " in message
    for needle in needles:
        assert needle in message


# --- the recorded fixtures (Content_Pipeline §6 fixture facts) ----------------------------------------------------


def test_du_b_fixture_facts() -> None:
    exam = parse_exam_html(DU_B_HTML, DU_B)
    assert exam.note_code == "DU_B_2025-26"
    assert exam.release_version == "v1 (14 Dec 2026)"
    assert len(exam.questions) == 60
    assert exam.duration_min == 45
    assert exam.negative_marking == Decimal("0.25")
    assert exam.language_primary == "bn"
    assert sum(q.held for q in exam.questions) == 2
    assert [q.num for q in exam.questions] == list(range(1, 61))


def test_du_a_en_fixture_facts() -> None:
    exam = parse_exam_html(DU_A_EN_HTML, DU_A_EN)
    assert exam.release_version == "v2 (13 Dec 2026)"
    assert len(exam.questions) == 90
    assert exam.duration_min == 45  # not 90
    assert exam.language_primary == "en"
    assert sum(q.held for q in exam.questions) == 4
    assert exam.subjects == extract_exam_json(DU_A_EN_HTML)["subjects"]  # free text, mapped later (F014)
    assert len(exam.subjects) == 6
    assert sum("<math" in q.q_html or any("<math" in o for o in q.options.values()) for q in exam.questions) > 0


def test_display_labels_are_read() -> None:
    exam = parse_exam_html(DU_B_HTML, DU_B)
    assert exam.university_en == "University of Dhaka"
    assert exam.university_bn
    assert exam.unit_display_en == "Arts & Humanities Unit (Unit B / Kha)"
    assert exam.academic_year_en == "2025\u201326"  # en dash, as published
    assert exam.source_en
    assert exam.source_bn


def test_question_fields_are_kept_exactly_as_received() -> None:
    raw = extract_exam_json(DU_B_HTML)["questions"][0]
    q = parse_exam_html(DU_B_HTML, DU_B).questions[0]
    assert q.id == raw["id"] == "dub202526_1_01"
    assert q.subject == raw["subject"]
    assert q.q_html == raw["q_html"]  # entities and spacing untouched (Rule A1)
    assert q.options == raw["options"]
    assert list(q.options) == ["A", "B", "C", "D"]
    assert q.answer == raw["answer"] == "B"
    assert q.explanation == raw["explanation"]
    assert q.held is False


def test_empty_optional_strings_become_none() -> None:
    q = parse_exam_html(DU_B_HTML, DU_B).questions[0]
    assert q.svg is None
    assert q.bonus_reason is None


def test_held_questions_may_have_no_answer() -> None:
    exam = parse_exam_html(DU_B_HTML, DU_B)
    held = [q for q in exam.questions if q.held]
    assert held
    assert all(q.answer is None for q in held)  # as published: the answer is under review


def test_bonus_question_without_an_answer_is_accepted() -> None:
    def make_bonus(exam: dict[str, Any]) -> None:
        q = question(exam, 5)
        q["answer"] = None
        q["bonus_reason"] = "no option is correct as printed"

    exam = parse_exam_html(with_exam(make_bonus), DU_B.model_copy(update={"bonus_questions": 1}))
    q5 = next(q for q in exam.questions if q.num == 5)
    assert q5.answer is None
    assert q5.bonus_reason == "no option is correct as printed"


def test_extract_does_not_execute_anything() -> None:
    # A value that would run if the page were evaluated as JavaScript stays inert text.
    payload = '"); alert(1); ("'

    def inject(exam: dict[str, Any]) -> None:
        question(exam, 1)["explanation"] = payload

    assert parse_exam_html(with_exam(inject), DU_B).questions[0].explanation == payload


def test_braces_inside_strings_do_not_confuse_extraction() -> None:
    def braces(exam: dict[str, Any]) -> None:
        question(exam, 1)["explanation"] = 'set {a, b}}} and a quote " and a backslash \\'

    exam = parse_exam_html(with_exam(braces), DU_B)
    assert exam.questions[0].explanation == 'set {a, b}}} and a quote " and a backslash \\'
    assert len(exam.questions) == 60


# --- mismatches fail with ERROR/WHY/FIX ---------------------------------------------------------------------------


def test_page_without_exam_object() -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html("<html><body>Maintenance</body></html>", DU_B)
    assert_error_why_fix(excinfo.value, "DU_B_2025-26", "const EXAM")


def test_page_with_two_exam_objects() -> None:
    start = DU_B_HTML.index(EXAM_MARKER)
    doubled = DU_B_HTML[:start] + EXAM_MARKER + "{};\n" + DU_B_HTML[start:]
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(doubled, DU_B)
    assert_error_why_fix(excinfo.value, "appears 2 times")


def test_exam_object_that_is_not_json() -> None:
    broken = DU_B_HTML.replace(EXAM_MARKER + "{", EXAM_MARKER + "{note_code: 'x', ", 1)
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(broken, DU_B)
    assert_error_why_fix(excinfo.value, "JSON")


def test_wrong_set() -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(DU_A_EN_HTML, DU_B)
    assert_error_why_fix(excinfo.value, "DU_A_2025-26_EN", "DU_B_2025-26")


def test_question_count_differs_from_catalogue() -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(with_exam(lambda e: e["questions"].pop()), DU_B)
    assert_error_why_fix(excinfo.value, "59", "60")


def no_key_bonus(exam: dict[str, Any], num: int = 3) -> None:
    question(exam, num).update(answer=None, bonus_reason="no option is correct as printed")


def test_more_bonus_questions_than_the_catalogue_says() -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(with_exam(no_key_bonus), DU_B)
    assert_error_why_fix(excinfo.value, "1 bonus question(s) on the page, catalogue bonus_questions is 0")


def test_fewer_bonus_questions_than_the_catalogue_says() -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(DU_B_HTML, DU_B.model_copy(update={"bonus_questions": 1}))
    assert_error_why_fix(excinfo.value, "0 bonus question(s) on the page, catalogue bonus_questions is 1")


def test_held_question_with_a_bonus_reason_is_not_counted_as_bonus() -> None:
    def held_bonus(exam: dict[str, Any]) -> None:
        first_held(exam)["bonus_reason"] = "also misprinted"

    exam = parse_exam_html(with_exam(held_bonus), DU_B)  # catalogue says 0 bonus: held wins
    assert sum(q.held and q.bonus_reason is not None for q in exam.questions) == 1


def test_consistency_problems_are_reported_together() -> None:
    def three(exam: dict[str, Any]) -> None:
        exam["questions"].pop()
        no_key_bonus(exam)
        question(exam, 9)["id"] = question(exam, 10)["id"]

    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(with_exam(three), DU_B)
    assert_error_why_fix(excinfo.value, "failed 3 check(s)", "59 questions", "bonus", "duplicate question id")


MUTATIONS: list[tuple[str, Callable[[dict[str, Any]], object], str]] = [
    ("answer-E", lambda e: question(e, 7).update(answer="E"), "Q7"),
    ("answer-lowercase", lambda e: question(e, 7).update(answer="b"), "Q7"),
    ("answer-missing-not-held", lambda e: question(e, 7).update(answer=None), "Q7"),
    ("answer-key-absent", lambda e: question(e, 7).pop("answer"), "Q7"),
    ("option-F-added", lambda e: question(e, 8)["options"].update(E="x", F="y"), "Q8"),  # A-E is fine (F105), A-F not
    ("option-E-without-D", lambda e: question(e, 8)["options"].update(E=question(e, 8)["options"].pop("D")), "Q8"),
    ("option-D-missing", lambda e: question(e, 8)["options"].pop("D"), "Q8"),
    ("option-not-text", lambda e: question(e, 8)["options"].update(A=None), "Q8"),
    (
        "options-reordered",
        lambda e: question(e, 8).update(options=dict(reversed(question(e, 8)["options"].items()))),
        "Q8",
    ),
    ("duplicate-id", lambda e: question(e, 9).update(id=question(e, 10)["id"]), "id"),
    ("duplicate-num", lambda e: question(e, 9).update(num=10), "num"),
    ("num-gap", lambda e: question(e, 9).update(num=61), "num"),  # 1..60 with 9 missing: still refused (F102)
    ("num-last-past-the-end", lambda e: question(e, 60).update(num=61), "num"),  # 1..59, 61: a gap at the end
    ("empty-id", lambda e: question(e, 9).update(id=""), "Q9"),
    ("empty-subject", lambda e: question(e, 9).update(subject=" "), "Q9"),
    ("held-not-bool", lambda e: first_held(e).update(held="yes"), "held"),
    ("held-key-absent", lambda e: question(e, 7).pop("held"), "Q7 held"),
    ("bonus-reason-with-an-answer", lambda e: question(e, 3).update(bonus_reason="misprint"), "Q3"),
    ("unknown-question-key", lambda e: question(e, 4).update(answers=["A", "C"]), "Q4 answers"),
    ("num-as-text", lambda e: question(e, 9).update(num="9"), "questions[8] num"),  # no usable num to label it
    ("num-as-float", lambda e: question(e, 9).update(num=9.0), "num"),
    ("duration-as-text-number", lambda e: e.update(duration_min="45"), "duration_min"),
    ("duration-as-float", lambda e: e.update(duration_min=45.0), "duration_min"),
    ("duration-over-600", lambda e: e.update(duration_min=601), "duration_min"),
    ("negative-marking-negative", lambda e: e.update(negative_marking=-0.25), "negative_marking"),
    ("negative-marking-bool", lambda e: e.update(negative_marking=True), "negative_marking"),
    ("negative-marking-text", lambda e: e.update(negative_marking="0.25"), "negative_marking"),
    ("release-empty", lambda e: e.update(release_version=""), "release_version"),
    ("source-en-missing", lambda e: e.pop("source_en"), "source_en"),
    ("source-bn-empty", lambda e: e.update(source_bn=""), "source_bn"),
    ("duration-zero", lambda e: e.update(duration_min=0), "duration_min"),
    ("duration-text", lambda e: e.update(duration_min="45 min"), "duration_min"),
    ("negative-marking-missing", lambda e: e.pop("negative_marking"), "negative_marking"),
    ("negative-marking-over-1", lambda e: e.update(negative_marking=2), "negative_marking"),
    ("language-unknown", lambda e: e.update(language_primary="fr"), "language_primary"),
    ("release-missing", lambda e: e.pop("release_version"), "release_version"),
    ("questions-not-list", lambda e: e.update(questions={}), "questions"),
]


@pytest.mark.parametrize(("mutate", "needle"), [(m, n) for _, m, n in MUTATIONS], ids=[i for i, _, _ in MUTATIONS])
def test_invalid_exam_fails_with_error_why_fix(mutate: Callable[[dict[str, Any]], object], needle: str) -> None:
    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(with_exam(mutate), DU_B)
    assert_error_why_fix(excinfo.value, "DU_B_2025-26", needle)


def test_all_problems_are_reported_together() -> None:
    def two_problems(exam: dict[str, Any]) -> None:
        question(exam, 7)["answer"] = "E"
        question(exam, 8)["options"].pop("D")

    with pytest.raises(ExamParseError) as excinfo:
        parse_exam_html(with_exam(two_problems), DU_B)
    assert_error_why_fix(excinfo.value, "Q7", "Q8")


def test_unknown_top_level_fields_are_ignored() -> None:
    assert len(parse_exam_html(with_exam(lambda e: e.update(new_top_level=1)), DU_B).questions) == 60


def test_corrections_url_is_kept() -> None:
    assert parse_exam_html(DU_B_HTML, DU_B).corrections_url == extract_exam_json(DU_B_HTML)["corrections_url"]


def test_explanation_spacing_is_kept() -> None:
    def spaced(exam: dict[str, Any]) -> None:
        question(exam, 1)["explanation"] = "  kept as published  "

    assert parse_exam_html(with_exam(spaced), DU_B).questions[0].explanation == "  kept as published  "


# --- fetching the page --------------------------------------------------------------------------------------------


class NoSleep:
    def __call__(self, seconds: float) -> None:
        pass


@respx.mock
def test_fetch_exam_url_encodes_the_relative_path() -> None:
    # `#` and `?` would cut the path short if sent unencoded; `/` must stay a separator.
    note = DU_B.model_copy(update={"offline_html_url": "files/Dhaka Uni/বাং #1?v=2.html"})
    route = respx.get(url__startswith=BASE).mock(return_value=httpx.Response(200, text=DU_B_HTML))
    with Fetcher(BASE, sleep=NoSleep()) as fetcher:
        exam = fetch_exam(fetcher, note)
    assert route.call_count == 1
    assert route.calls[0].request.url.raw_path == b"/files/Dhaka%20Uni/%E0%A6%AC%E0%A6%BE%E0%A6%82%20%231%3Fv%3D2.html"
    assert len(exam.questions) == 60


@respx.mock
def test_fetch_exam_for_the_fixture_note() -> None:
    assert DU_B.offline_html_url is not None
    route = respx.get(f"{BASE}/{DU_B.offline_html_url}").mock(return_value=httpx.Response(200, text=DU_B_HTML))
    with Fetcher(BASE, sleep=NoSleep()) as fetcher:
        assert fetch_exam(fetcher, DU_B).note_code == "DU_B_2025-26"
    assert route.call_count == 1


@respx.mock
def test_fetch_exam_refuses_an_unpublished_note_even_with_a_url() -> None:
    upcoming: CatalogNote = CATALOG.get("DU_B_2026-27").model_copy(update={"offline_html_url": "files/x.html"})
    route = respx.get(url__startswith=BASE).mock(return_value=httpx.Response(200, text=DU_B_HTML))
    with Fetcher(BASE, sleep=NoSleep()) as fetcher, pytest.raises(ExamParseError) as excinfo:
        fetch_exam(fetcher, upcoming)
    assert_error_why_fix(excinfo.value, "DU_B_2026-27", "UPCOMING")
    assert route.call_count == 0


# --- F102: numbers 1..n complete but listed out of order are imported in number order (D-083) -----------------------


def test_a_page_listing_its_questions_out_of_order_is_read_in_number_order() -> None:
    page = with_exam(lambda e: e["questions"].reverse())
    exam = parse_exam_html(page, DU_B)
    assert [q.num for q in exam.questions] == list(range(1, 61))
    source = {q.id: q for q in parse_exam_html(DU_B_HTML, DU_B).questions}
    assert all(q == source[q.id] for q in exam.questions)  # every question unchanged, only the order


def test_a_swap_of_two_questions_is_put_back_in_order() -> None:
    def swap(e: dict[str, Any]) -> None:
        qs = e["questions"]
        qs[4], qs[40] = qs[40], qs[4]

    exam = parse_exam_html(with_exam(swap), DU_B)
    assert [q.num for q in exam.questions] == list(range(1, 61))
    assert exam.questions[4].id == parse_exam_html(DU_B_HTML, DU_B).questions[4].id


@pytest.mark.parametrize("fixture", ["JU_C_2016-17_S1.offline.html", "JU_B_2016-17_S1.offline.html"])
def test_recorded_out_of_order_pages_keep_each_question_with_its_number(fixture: str) -> None:
    from app.importer.exam_html import ExamSet

    raw = extract_exam_json(html_of(fixture))
    listed = [(q["num"], q["id"], q["answer"]) for q in raw["questions"]]
    assert [n for n, _, _ in listed] != sorted(n for n, _, _ in listed)  # the recorded page is out of order
    exam = ExamSet.model_validate(raw)
    assert [q.num for q in exam.questions] == list(range(1, len(listed) + 1))
    assert sorted(listed) == [(q.num, q.id, q.answer) for q in exam.questions]


def test_duplicate_numbers_are_still_refused_even_when_a_sort_would_hide_them() -> None:
    def dup(e: dict[str, Any]) -> None:
        e["questions"].reverse()
        question(e, 9).update(num=10)

    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(dup), DU_B)
    assert_error_why_fix(caught.value, "num")


# --- F103: an older-format page (no held flags, no release_version) is read with safe defaults (D-083) -------------

OLD_HTML = html_of("DU_A_2016-17.offline.html")
OLD_NOTE = CatalogNote.model_validate(
    {  # DU_A_2016-17 as the live catalogue listed it on 2026-12-28
        "note_code": "DU_A_2016-17",
        "university_code": "DU",
        "unit_code": "Unit_A",
        "unit_label": "Unit-A",
        "academic_year": "2016-17",
        "edition_version": "English-Version",
        "total_questions": 172,
        "bonus_questions": 4,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_A/2016-17/"
        "Campus365_DU_Unit-A_Admission-2016-17_English-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-12 07:49:15",
    }
)
OLD_BONUS = json.loads((content_dir() / "catalog" / "old_format.json").read_text(encoding="utf-8"))["bonus_reason"]


def test_the_recorded_old_page_really_has_neither_field() -> None:
    raw = extract_exam_json(OLD_HTML)
    assert "release_version" not in raw
    assert all("held" not in q for q in raw["questions"])


def test_an_old_page_is_read_as_not_held_with_its_unanswered_questions_as_bonus() -> None:
    raw = extract_exam_json(OLD_HTML)
    exam = parse_exam_html(OLD_HTML, OLD_NOTE)
    assert len(exam.questions) == 172
    assert not any(q.held for q in exam.questions)
    unanswered = {q["num"] for q in raw["questions"] if q["answer"] is None}
    assert len(unanswered) == 4  # the catalogue's bonus_questions
    assert {q.num for q in exam.questions if q.bonus_reason is not None} == unanswered
    assert all(q.bonus_reason == OLD_BONUS for q in exam.questions if q.num in unanswered)
    by_num = {q["num"]: q for q in raw["questions"]}
    for q in exam.questions:  # nothing else is touched: answers, text and options as on the page
        assert (q.answer, q.q_html, q.options) == (
            by_num[q.num]["answer"],
            by_num[q.num]["q_html"],
            by_num[q.num]["options"],
        )


def test_an_old_page_gets_its_release_from_the_catalogues_update_date() -> None:
    assert parse_exam_html(OLD_HTML, OLD_NOTE).release_version == "v1 (12 Dec 2026)"


def test_an_old_page_without_an_update_date_in_the_catalogue_is_refused() -> None:
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(OLD_HTML, OLD_NOTE.model_copy(update={"updated_at": None}))
    assert_error_why_fix(caught.value, "release_version")


def test_a_bonus_reason_on_an_old_page_is_kept() -> None:
    def own_reason(e: dict[str, Any]) -> None:
        next(q for q in e["questions"] if q["answer"] is None)["bonus_reason"] = "misprint in the source"

    exam = parse_exam_html(with_exam(own_reason, OLD_HTML), OLD_NOTE)
    assert "misprint in the source" in {q.bonus_reason for q in exam.questions}


@pytest.mark.parametrize(
    ("mutate", "needle"),
    [
        (lambda e: e.update(release_version="v1 (12 Dec 2026)"), "held"),  # a release but no held flags: refused
        (lambda e: e["questions"][0].update(held=False), "release_version"),  # one held flag: not the old format
    ],
    ids=["release-without-held", "a-held-flag-without-release"],
)
def test_a_page_missing_only_one_of_the_two_is_still_refused(
    mutate: Callable[[dict[str, Any]], object], needle: str
) -> None:
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(mutate, OLD_HTML), OLD_NOTE)
    assert_error_why_fix(caught.value, needle)


def test_a_new_format_page_is_never_given_defaults() -> None:
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(lambda e: question(e, 7).pop("held")), DU_B)
    assert_error_why_fix(caught.value, "Q7 held")


def test_the_catalogues_bonus_count_still_guards_an_old_page() -> None:
    def one_more_unanswered(e: dict[str, Any]) -> None:
        next(q for q in e["questions"] if q["answer"] is not None)["answer"] = None

    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(one_more_unanswered, OLD_HTML), OLD_NOTE)
    assert_error_why_fix(caught.value, "5 bonus question(s) on the page, catalogue bonus_questions is 4")


def test_an_unreadable_defaults_file_refuses_that_set_only(monkeypatch: pytest.MonkeyPatch, tmp_path: Any) -> None:
    from app.importer import exam_html

    broken = tmp_path / "old_format.json"
    broken.write_text("{}", encoding="utf-8")
    monkeypatch.setattr(exam_html, "old_format_file", lambda: broken)
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(OLD_HTML, OLD_NOTE)
    assert_error_why_fix(caught.value, "older-format defaults could not be read")
    assert parse_exam_html(DU_B_HTML, DU_B).note_code == "DU_B_2025-26"  # a current page never reads the file


# --- F104: a key naming several options ("A,B,D") ------------------------------------------------------------------


@pytest.mark.parametrize(("source", "answer", "accepted"), [("A,B,D", "A", ("A", "B", "D")), ("D, A", "D", ("D", "A"))])
def test_a_key_naming_several_options_keeps_them_all(source: str, answer: str, accepted: tuple[str, ...]) -> None:
    exam = parse_exam_html(with_exam(lambda e: question(e, 7).update(answer=source)), DU_B)
    q7 = next(q for q in exam.questions if q.num == 7)
    assert (q7.answer, q7.accepted) == (answer, accepted)
    assert all(q.accepted == () for q in exam.questions if q.num != 7)


@pytest.mark.parametrize("source", ["A,A", "A,E", "A,", ",A", "A;B", "AB", "a,b"])
def test_a_malformed_several_options_key_is_refused(source: str) -> None:
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(lambda e: question(e, 7).update(answer=source)), DU_B)
    assert_error_why_fix(caught.value, "Q7")


def test_the_page_can_not_send_accepted_itself() -> None:
    with pytest.raises(ExamParseError) as caught:
        parse_exam_html(with_exam(lambda e: question(e, 7).update(accepted=["A", "B"])), DU_B)
    assert_error_why_fix(caught.value, "Q7", "accepted")


# --- F105: five options ---------------------------------------------------------------------------------------------

FIVE_NOTE = CatalogNote.model_validate(
    {  # DU_IBA_2019-20 as the live catalogue listed it on 2026-12-28: every question A-E
        "note_code": "DU_IBA_2019-20",
        "university_code": "DU",
        "unit_code": "Unit_IBA",
        "unit_label": "Unit-IBA",
        "academic_year": "2019-20",
        "edition_version": "English-Version",
        "total_questions": 70,
        "bonus_questions": 0,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/University_of_Dhaka/Unit_IBA/2019-20/"
        "Campus365_DU_Unit-IBA_Admission-2019-20_English-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-18 12:03:32",
    }
)
MIXED_NOTE = CatalogNote.model_validate(
    {  # JU_A_2021-22_S1: 78 questions A-D and 2 A-E in one paper
        "note_code": "JU_A_2021-22_S1",
        "university_code": "JU",
        "unit_code": "Unit_A",
        "unit_label": "Unit-A",
        "academic_year": "2021-22",
        "set_label": "Set-F",
        "edition_version": "Bangla-Version",
        "total_questions": 80,
        "bonus_questions": 0,
        "status": "PUBLISHED",
        "offline_html_url": "files/publications/Jahangirnagar_University/Unit_A/2021-22/"
        "Campus365_JU_Unit-A_Admission-2021-22_Set-F_Bangla-Version_Offline-Interactive-Exam.html",
        "updated_at": "2026-12-19 14:17:34",
    }
)


def test_a_five_option_paper_keeps_every_option_and_its_e_answers() -> None:
    raw = extract_exam_json(html_of("DU_IBA_2019-20.offline.html"))
    exam = parse_exam_html(html_of("DU_IBA_2019-20.offline.html"), FIVE_NOTE)
    assert all(tuple(q.options) == ("A", "B", "C", "D", "E") for q in exam.questions)
    by_num = {q["num"]: q for q in raw["questions"]}
    assert all((q.answer, q.options) == (by_num[q.num]["answer"], by_num[q.num]["options"]) for q in exam.questions)
    assert sum(q.answer == "E" for q in exam.questions) == 9


def test_a_paper_mixing_four_and_five_options_keeps_each_questions_own() -> None:
    def one_five(e: dict[str, Any]) -> None:
        question(e, 7)["options"]["E"] = "a fifth option"

    exam = parse_exam_html(with_exam(one_five), DU_B)
    assert [len(q.options) for q in exam.questions].count(5) == 1
    assert next(q for q in exam.questions if q.num == 7).options["E"] == "a fifth option"


def test_an_option_e_reading_only_blank_is_read_as_the_page_has_it() -> None:
    # D-083: the JU 2021-22 pages' "Blank" E is a form artefact; it is kept, and the bundle marks the question not
    # scored (F106, tests/importer/test_bundle.py)
    raw = extract_exam_json(html_of("JU_A_2021-22_S1.offline.html"))
    assert [q["options"]["E"] for q in raw["questions"] if "E" in q["options"]] == ["Blank", "Blank"]
    exam = parse_exam_html(html_of("JU_A_2021-22_S1.offline.html"), MIXED_NOTE)
    assert [q.options.get("E") for q in exam.questions if q.num in (71, 75)] == ["Blank", "Blank"]


@pytest.mark.parametrize(
    ("text", "artefact"),
    [("blank", True), (" Blank ", True), ("<b>BLANK</b>", True), ("&nbsp;Blank", True), ("Blank space", False),
     ("", False), (None, False)],
)  # fmt: skip
def test_a_lone_blank_is_recognised_in_any_spelling(text: str | None, artefact: bool) -> None:
    from app.importer.exam_html import is_blank_artefact

    assert is_blank_artefact(text) is artefact


def test_an_option_that_only_mentions_blank_is_a_real_option() -> None:
    page = with_exam(lambda e: question(e, 7)["options"].update(E="Blank space between the plates"))
    assert len(next(q for q in parse_exam_html(page, DU_B).questions if q.num == 7).options) == 5


def test_e_is_a_valid_key_only_on_a_five_option_question() -> None:
    def five_with_e(e: dict[str, Any]) -> None:
        question(e, 7)["options"]["E"] = "fifth"
        question(e, 7)["answer"] = "E"

    q7 = next(q for q in parse_exam_html(with_exam(five_with_e), DU_B).questions if q.num == 7)
    assert (q7.answer, list(q7.options)) == ("E", ["A", "B", "C", "D", "E"])
    with pytest.raises(ExamParseError) as caught:  # several keys naming E on a four-option question
        parse_exam_html(with_exam(lambda e: question(e, 7).update(answer="A,E")), DU_B)
    assert_error_why_fix(caught.value, "Q7")
