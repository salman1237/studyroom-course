"""F115: past papers from our own file: built exactly as the file says, refused when a doubt is on no reviewed list,
stored by every import beside the site's papers and never withdrawn for not being in the catalogue. Made-up content."""

import copy
import json
from decimal import Decimal
from pathlib import Path
from typing import Any

import pytest
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.grading import GradedQuestion, grade, load_rules
from app.importer import file_papers
from app.importer.bundle import Bundle
from app.importer.catalog import Catalog, CatalogNote
from app.importer.demo import DemoSets
from app.importer.file_papers import FilePaperError, FilePapers, build_paper, stored_papers
from app.importer.paths import content_dir, file_papers_dir
from app.importer.plan import plan_all
from app.importer.run import RunResult, run_import
from app.importer.subjects import SubjectMap
from app.importer.withdraw import withdraw_sets
from app.modules.content.models import QuestionSet
from app.modules.courses.models import Course
from app.modules.courses.models import University as UniversityRow
from app.modules.courses.repo import get_course, sets_for_course
from tests.importer.test_import_all import DEMO, PageFetcher, make_catalog

RULES = load_rules(content_dir() / "grading" / "rules.json")
SUBJECTS = SubjectMap.load()
CODE = "RU_A_2099-00_G1"


def papers(**changes: Any) -> FilePapers:
    spec = {
        "university": "RU",
        "folder": "x",
        "release": "v1",
        "unit": {"code": "A", "en": "Unit A", "bn": "A"},
        "academic_year": "2099-00",
        "year_label": {"en": "2099-00", "bn": "2099-00"},
        "set_label": "Group 1",
        "duration_min": 60,
        "negative_marking": "0.25",
        "mark_per_correct": "1.25",
        "questions": 3,
        "rules_source": {"en": "From a newspaper", "bn": "From a newspaper"},
        "rules_url": "https://example.com",
        "read_and_accepted": [],
        "course_title": {"en": "RU Unit-A (Humanities)", "bn": "RU A"},
        **changes,
    }
    name = {"en": "University of Rajshahi", "bn": "RU"}
    line = {"en": "{university} {year}, {unit}", "bn": "{university} {year}, {unit}"}
    return FilePapers.model_validate({"universities": {"RU": name}, "source": line, "papers": {CODE: spec}})


def question(no: int, stem: str, **changes: Any) -> dict[str, Any]:
    options = {"A": "one", "B": "two", "C": "three", "D": "four"}
    return {"subject": "English", "no": no, "stem": stem, "options": options, "passage": None, "figure": None,
            "has_figure_or_formula_image": False, "uncertain": [], **changes}  # fmt: skip


def key(no: int, stem: str, **changes: Any) -> dict[str, Any]:
    return {"subject": "English", "question_number": no, "question": stem, "key": "B", "status": "verified",
            "proof_or_reason": "Printed key and own solve agree: because.", **changes}  # fmt: skip


STEMS = ["The first question of them all", "The second question, with more words", "The third question ends the paper"]
PAPER: dict[str, Any] = {
    "passages": [{"id": "P1", "text": "A <b> passage."}],
    "questions": [question(i + 1, s) for i, s in enumerate(STEMS)],
}
KEYS: dict[str, Any] = {"questions": [key(i + 1, s) for i, s in enumerate(STEMS)]}


def build(paper: dict[str, Any] = PAPER, keys: dict[str, Any] = KEYS, **changes: Any) -> Bundle:
    listed = papers(**changes)
    return build_paper(CODE, listed.papers[CODE], listed, paper, keys, SUBJECTS).bundle


def with_question(no: int, **changes: Any) -> dict[str, Any]:
    paper = copy.deepcopy(PAPER)
    paper["questions"][no - 1].update(changes)
    return paper


def with_key(no: int, **changes: Any) -> dict[str, Any]:
    keys = copy.deepcopy(KEYS)
    keys["questions"][no - 1].update(changes)
    return keys


def test_words_order_and_keys_are_the_files() -> None:
    bundle = build(with_question(2, passage="P1"))
    first, second, _ = bundle.questions
    assert (first.num, first.stem.html, first.answer, first.held) == (1, STEMS[0], "B", False)
    assert [first.options.A.html, first.options.D.html] == ["one", "four"]
    assert second.stem.html == f"<p>A &lt;b&gt; passage.</p><p>{STEMS[1]}</p>"
    assert first.explanation is not None and first.explanation.html == "because."
    assert (bundle.duration_min, bundle.negative_marking, bundle.mark_per_correct) == (60, 0.25, 1.25)
    data = json.loads(bundle.to_json())
    assert data["rules_source"]["en"] == "From a newspaper"
    assert build().to_json() == build().to_json(), "the same file builds the same bundle"


def test_a_paper_with_the_usual_mark_carries_neither_field() -> None:
    data = json.loads(build(mark_per_correct=None, rules_source=None).to_json())
    assert "mark_per_correct" not in data and "rules_source" not in data


def test_a_held_key_is_not_given_away_and_several_right_options_stay() -> None:
    held = build(keys=with_key(1, key=None, status="held", proof_or_reason="Not provable.")).questions[0]
    assert (held.held, held.answer, held.explanation) == (True, None, None)
    several = build(keys=with_key(1, accepted_keys=["D", "B"])).questions[0]
    assert (several.answer, several.accepted) == ("B", ["B", "D"])


def test_a_question_we_hold_back_gives_nothing_away_and_a_wrong_proof_is_not_shown() -> None:
    bundle = build(under_review={1: "two options fit"}, no_explanation=[2])
    first, second, third = bundle.questions
    assert (first.held, first.answer, first.explanation) == (True, None, None)
    assert (second.held, second.answer, second.explanation) == (False, "B", None)
    assert third.explanation is not None


@pytest.mark.parametrize("lists", [{"under_review": {9: "x"}}, {"no_explanation": [9]}, {"read_and_accepted": [0]}])
def test_a_listed_number_the_paper_does_not_have_refuses_it(lists: dict[str, Any]) -> None:
    with pytest.raises(FilePaperError, match="lists name"):
        build(**lists)


def test_a_paper_with_its_own_source_line_says_that() -> None:
    line = {"en": "Typed from a sheet, {year}", "bn": "x {year}"}
    assert build(source=line).source.en == "Typed from a sheet, 2099-00"


@pytest.mark.parametrize(
    "note", ["Book B. D is right too.", "S1 marks A.", "S1, S2 and own solve agree: see the book."]
)
def test_a_working_note_is_no_explanation(note: str) -> None:
    assert build(keys=with_key(1, proof_or_reason=note)).questions[0].explanation is None


@pytest.mark.parametrize(
    ("note", "word"),
    [("Underlined word: dress.", "dress"), ("Underlined expression: dress well.", "dress well")],
)
def test_a_blank_to_fill_is_not_taken_for_the_underline(note: str, word: str) -> None:
    stem = "You should dress well. The underlined word is a ____"
    bundle = build(with_question(1, stem=stem, uncertain=[note]), with_key(1, question=stem))
    assert bundle.questions[0].stem.html == f"You should <u>{word}</u>" + stem.split(word, 1)[1]
    with pytest.raises(FilePaperError, match="underline is missing"):
        build(with_question(1, stem=stem), with_key(1, question=stem))


def test_the_word_a_question_calls_underlined_is_marked_from_the_makers_note() -> None:
    stem = "You should dress well. The underlined word is a-"
    paper = with_question(1, stem=stem, uncertain=["Underlined in print: 'dress'."])
    assert "<u>dress</u>" in build(paper, with_key(1, question=stem)).questions[0].stem.html


@pytest.mark.parametrize(
    ("changes", "reason"),
    [
        ({"options": {"A": "one", "B": "two", "C": "[?]", "D": "four"}}, "Q1"),
        ({"uncertain": ["Option A unreadable in scan."]}, "Q1"),
        ({"has_figure_or_formula_image": True}, "Q1"),
        ({"stem": STEMS[0] + ": the underlined word is"}, "Q1"),
        ({"stem": STEMS[0] + " \u09b0\u09c7\u0996\u09be\u09af\u09c1\u0995\u09cd\u09a4"}, "Q1"),  # the same in Bangla
        ({"uncertain": ["Option C read as 'three' from a faint scan."]}, "Q1"),
    ],
)
def test_a_doubt_on_no_list_refuses_the_paper(changes: dict[str, Any], reason: str) -> None:
    with pytest.raises(FilePaperError, match=reason):
        build(with_question(1, **changes))
    assert build(with_question(1, **changes), read_and_accepted=[1]).questions[0].not_scored is None


def test_a_doubtful_question_on_the_list_is_shown_and_not_scored(monkeypatch: pytest.MonkeyPatch) -> None:
    listed = ({f"{CODE}-Q001": "display_broken"}, frozenset[str]())
    monkeypatch.setattr(file_papers, "load_not_scored", lambda _: listed)
    q = build(with_question(1, uncertain=["Option A unreadable in scan."])).questions[0]
    assert (q.not_scored, q.answer) == ("display_broken", "B")


@pytest.mark.parametrize(
    ("paper", "keys"),
    [
        ({**PAPER, "questions": PAPER["questions"][:2]}, KEYS),
        ({**PAPER, "questions": [*PAPER["questions"][:2], question(2, STEMS[1])]}, KEYS),
        (PAPER, with_key(1, question="Some other question altogether")),
        (PAPER, with_key(1, status="solved")),
        (PAPER, with_key(1, key=None)),
        (PAPER, {"questions": KEYS["questions"][1:]}),
    ],
    ids=["a question missing", "a number twice", "another's key", "no printed key", "no key", "no key row"],
)
def test_an_incomplete_paper_is_refused(paper: dict[str, Any], keys: dict[str, Any]) -> None:
    with pytest.raises(FilePaperError):
        build(paper, keys)


# --- the committed papers -------------------------------------------------------------------------------------------


def catalogue(**status: str) -> Catalog:
    """A catalogue that lists these codes ("-" written as "__") with a status."""
    notes = {}
    for name, value in status.items():
        code = name.replace("__", "-")
        notes[code] = CatalogNote(
            note_code=code, university_code="RU", unit_code="Unit_B", academic_year="2023-24", total_questions=80,
            status=value, offline_html_url="x.html", subjects_json=None,
        )  # fmt: skip
    return Catalog(notes, {}, {}, None)


def test_every_listed_paper_has_its_file_and_marks_what_its_exam_gave() -> None:
    listed = FilePapers.load()
    stored = stored_papers(catalogue())
    assert set(stored) == set(listed.papers) and len(stored) == 12
    assert {p.name for p in file_papers_dir().glob("*.json")} == {f"{code}@v1.json" for code in listed.papers}
    for code, paper in stored.items():
        assert not isinstance(paper, str), paper
        b, spec = paper.bundle, listed.papers[code]
        assert len(b.questions) * Decimal(str(b.mark_per_correct or 1)) == 100
        # RU took off 0.20 per wrong answer in 2020-21 (Prothom Alo, 2021-09-21), 0.25 in 2023-24 and 2025-26
        wrong = 0.20 if code.startswith("RU_") and spec.academic_year == "2020-21" else 0.25
        assert (b.duration_min, b.negative_marking) == (60, wrong), code
        assert (b.rules_source is None) == (spec.rules_url is None)
        for q in b.questions:
            shown = json.dumps([q.stem.html, q.options.model_dump()], ensure_ascii=False)
            assert q.held or q.not_scored or "[?]" not in shown, (code, q.num)


def test_a_full_right_paper_is_every_scored_mark() -> None:
    paper = stored_papers(catalogue())["RU_A_2025-26_G1"]
    assert not isinstance(paper, str)
    rows = [
        GradedQuestion(
            id=q.id, subject=q.subject, answer=q.answer, held=q.held or q.not_scored is not None, bonus=False
        )
        for q in paper.bundle.questions
    ]
    right = {q.id: q.answer for q in rows if not q.held}
    result = grade(rows, right, Decimal("0.25"), RULES, Decimal("1.25"))
    assert (result.scored_total, result.mark_text, result.full_marks_text, result.percent_text) == (
        73,
        "91.25",
        "91.25",
        "100.0",
    )


def test_a_wrong_answer_of_2020_21_costs_a_fifth_of_a_mark() -> None:
    paper = stored_papers(catalogue())["RU_B_2020-21_G2"]
    assert not isinstance(paper, str)
    bundle = paper.bundle
    rows = [
        GradedQuestion(id=q.id, subject=q.subject, answer=q.answer, held=q.held, bonus=False) for q in bundle.questions
    ]
    marks = [q for q in rows if not q.held][:20]
    answers = {q.id: q.answer if i < 15 else next(k for k in "ABCD" if k != q.answer) for i, q in enumerate(marks)}
    result = grade(rows, answers, Decimal(str(bundle.negative_marking)), RULES, Decimal(str(bundle.mark_per_correct)))
    assert result.mark_text == "17.75", "15 right at 1.25, 5 wrong at 0.20"


def test_the_sites_own_copy_wins_and_a_broken_file_says_so(tmp_path: Path) -> None:
    assert "RU_B_2023-24" not in stored_papers(catalogue(RU_B_2023__24="PUBLISHED"))
    announced = stored_papers(catalogue(RU_B_2023__24="UPCOMING"))["RU_B_2023-24"]
    assert not isinstance(announced, str), "only announced there: ours stays"
    missing = stored_papers(catalogue(), folder=tmp_path)["RU_B_2023-24"]
    assert isinstance(missing, str) and "python -m app.importer papers" in missing


# --- storing them ---------------------------------------------------------------------------------------------------


async def test_an_import_stores_them_beside_the_sites_and_the_sync_keeps_them(db_session: AsyncSession) -> None:
    catalog = make_catalog()
    fetcher = PageFetcher(catalog)

    async def run() -> RunResult:
        sets = plan_all(fetcher, catalog, DemoSets.model_validate(DEMO), None, stored_papers(catalog))
        if db_session.in_transaction():
            await db_session.commit()
        return await run_import(
            fetcher=fetcher, catalog=catalog, subjects=SUBJECTS, sets=sets, mode="all", session=db_session,
            bundles_dir=None,
        )  # fmt: skip

    first = {s.note_code: s for s in (await run()).sets}
    assert first["RU_A_2025-26_G1"].outcome == "imported" and first["RU_A_2025-26_G1"].course_id == "RU-A-bn"
    assert first["GST_C_2020-21"].course_id == "GST-C-bn"
    course = await get_course(db_session, "RU-A-bn")
    assert course is not None and course.title_en == "RU Unit-A (Humanities), Bangla version"
    second = await run()
    assert {s.outcome for s in second.sets if s.note_code in FilePapers.load().papers} == {"unchanged"}
    assert second.withdrawn == []
    listed = {s.note_code: s for s in await sets_for_course(db_session, "RU-A-bn")}
    assert set(listed) == {c for c in FilePapers.load().papers if c.startswith("RU_A_")}
    assert listed["RU_A_2025-26_G1"].mark_per_correct == Decimal("1.25")
    assert listed["RU_A_2025-26_G1"].held_count == 7  # three under review, four not scored
    assert [s.mark_per_correct for s in await sets_for_course(db_session, "GST-C-bn")] == [None]


async def test_a_paper_taken_off_the_list_is_withdrawn(db_session: AsyncSession) -> None:
    catalog = make_catalog()
    fetcher = PageFetcher(catalog)
    for papers_now in (stored_papers(catalog), {}):
        sets = plan_all(fetcher, catalog, DemoSets.model_validate(DEMO), None, papers_now)
        if db_session.in_transaction():
            await db_session.commit()
        result = await run_import(
            fetcher=fetcher, catalog=catalog, subjects=SUBJECTS, sets=sets, mode="all", session=db_session,
            bundles_dir=None, allow_mass_withdrawal=True,
        )  # fmt: skip
    assert {w["note_code"] for w in result.withdrawn} == set(FilePapers.load().papers)


async def test_ours_do_not_loosen_the_limit_on_how_many_may_be_hidden(db_session: AsyncSession) -> None:
    site = [f"DU_X_2000-{i:02d}" for i in range(12)]
    ours = [f"RU_X_2000-{i:02d}" for i in range(8)]
    db_session.add(UniversityRow(code="DU", name_en="DU", name_bn="DU", negative_marking_default=Decimal("0.25")))
    await db_session.flush()
    db_session.add(
        Course(
            id="DU-X-bn", university_code="DU", unit_code="X", language="bn", title_en="x", title_bn="x", is_demo=False
        )
    )
    await db_session.flush()
    for code in site + ours:
        db_session.add(QuestionSet(note_code=code, course_id="DU-X-bn", academic_year="2000-01", status="PUBLISHED"))
    await db_session.commit()
    a_note = make_catalog().published()[0]
    listed = Catalog({c: a_note.model_copy(update={"note_code": c}) for c in site[:5]}, {}, {}, None)
    withdrawal = await withdraw_sets(db_session, listed, keep=frozenset(ours))
    assert withdrawal.refused is not None and "7 of 12" in withdrawal.refused
    assert withdrawal.withdrawn == []
