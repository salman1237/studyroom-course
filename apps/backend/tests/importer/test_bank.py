"""F110: the client's master SQL into the question bank. Every row is stored as given; whether it can be shown is
decided by rule, never by what the file claims; loading again replaces the bank; our papers stay as they are. The files
here are small synthetic ones in the master SQL's shape; the shapes of the mistakes are those found in the real one."""

import io
from pathlib import Path
from typing import Any

import pytest
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

import app.importer.__main__ as cli
from app.domain.stem_key import stem_key
from app.importer.bank import (
    PUBLICATION,
    BankFileError,
    OurQuestion,
    flattened,
    our_questions,
    read,
    store,
)
from app.modules.bank.models import BankAppearance, BankExam, BankQuestion, BankWritten
from app.modules.content.models import QuestionSet, QuestionSetRelease
from app.modules.courses.models import Course, University

SCHEMA = """
CREATE TABLE subjects (subject_id INTEGER PRIMARY KEY, code TEXT);
CREATE TABLE exams (exam_id TEXT PRIMARY KEY, university TEXT, unit TEXT, session TEXT, exam_year INTEGER,
  exam_type TEXT, shift_or_group TEXT, version_lang TEXT, duration_min INTEGER, question_count INTEGER, qa_status TEXT,
  source_file TEXT, negative_marking REAL);
CREATE TABLE canonical_questions (canonical_id TEXT PRIMARY KEY, subject_id INTEGER, chapter TEXT, language TEXT,
  stem TEXT, stem_rich TEXT, option_a TEXT, option_b TEXT, option_c TEXT, option_d TEXT, correct_key TEXT,
  verification_status TEXT, conflict_details TEXT, explanation_short TEXT, explanation_quality TEXT);
CREATE TABLE question_appearances (appearance_id INTEGER PRIMARY KEY, canonical_id TEXT, exam_id TEXT,
  question_no INTEGER, version_lang TEXT, source_ref TEXT);
CREATE TABLE written_questions (written_id INTEGER PRIMARY KEY, exam_id TEXT, question_no INTEGER, subject TEXT,
  question_text TEXT, solution_or_answer TEXT);
CREATE TABLE question_media (media_id INTEGER PRIMARY KEY, canonical_id TEXT);
CREATE TABLE question_cross_checks (check_id INTEGER PRIMARY KEY, canonical_id TEXT, source_name TEXT,
  agreed_with_final INTEGER);
INSERT INTO subjects VALUES (1, 'PHY'), (2, 'HIST');
INSERT INTO exams VALUES
  ('RU_B', 'RU', 'B', '2018-19', 2018, 'MCQ', 'set1', 'BN', 60, 80, 'gold', 'zip:RU/questions.json', 0.25),
  ('CU_A', 'CU', 'A', '2020-21', 2020, 'MCQ', 'Main', 'BN', NULL, 181, 'silver', 'https://example.com/cu-a', 0.25);
"""

BASE: dict[str, Any] = {
    "subject": 1, "chapter": "Vector", "stem": "Which of these is a vector quantity?", "rich": None,
    "a": "Mass", "b": "Force", "c": "Time", "d": "Work", "key": "B", "status": "verified_gold", "conflict": None,
    "explanation": "Force has a direction.", "quality": "rich_author", "exams": ["RU_B"], "media": False,
    "no": None, "ref": None, "checks": [(PUBLICATION, 1)],
}  # fmt: skip


def _sql(value: object) -> str:
    if value is None:
        return "NULL"
    return str(value) if isinstance(value, int) else "'" + str(value).replace("'", "''") + "'"


def _insert(table: str, *values: object) -> str:
    return f"INSERT INTO {table} VALUES ({', '.join(map(_sql, values))});"  # noqa: S608 (a test file)


def master(path: Path, questions: dict[str, dict[str, Any]], *, extra: str = "") -> Path:
    lines = [SCHEMA]
    appearance = check = 0
    for number, (qid, changes) in enumerate(questions.items(), start=1):
        q = {**BASE, **changes}
        lines.append(
            _insert("canonical_questions", qid, q["subject"], q["chapter"], "BN", q["stem"], q["rich"], q["a"], q["b"],
                    q["c"], q["d"], q["key"], q["status"], q["conflict"], q["explanation"], q["quality"])
        )  # fmt: skip
        for exam in q["exams"]:
            appearance += 1
            lines.append(_insert("question_appearances", appearance, qid, exam, q["no"] or number, "BN", q["ref"]))
        for name, agreed in q["checks"]:
            check += 1
            lines.append(_insert("question_cross_checks", check, qid, name, agreed))
        if q["media"]:
            lines.append(_insert("question_media", number, qid))
    file = path / "master.sql"
    file.write_text("\n".join([*lines, extra]), encoding="utf-8")
    return file


def one(tmp_path: Path, **changes: Any) -> dict[str, Any]:
    return read(master(tmp_path, {"Q1": changes}), {}).questions[0]


# --- one question


def test_a_question_is_stored_as_given_and_ready(tmp_path: Path) -> None:
    q = one(tmp_path)
    assert q["problems"] == []
    assert (q["stem"], q["answer"], q["key_raw"]) == (BASE["stem"], "B", "B")
    assert q["options"] == {"A": "Mass", "B": "Force", "C": "Time", "D": "Work"}
    assert (q["subject_id"], q["chapter"], q["source"], q["language"]) == ("physics", "Vector", "campus365", "bn")
    assert q["explanation"] == "Force has a direction."


@pytest.mark.parametrize(
    ("changes", "problem"),
    [
        ({"key": None}, "no_answer"),
        ({"key": "E"}, "no_answer"),
        ({"key": "A,D"}, "no_answer"),
        ({"explanation": "J2 held review: Checkbox item; printed key C,D"}, "no_answer"),
        ({"explanation": "Bonus: both of them have 48 chromosomes."}, "no_answer"),
        ({"explanation": "Bonus*: the right answer is not among the options."}, "no_answer"),
        ({"explanation": "Printed key B; option A is also correct."}, "no_answer"),
        ({"explanation": "A (1:2) and B (15:30) are both correct."}, "no_answer"),
        ({"explanation": "Printed 'Ans: B & D'."}, "no_answer"),
        ({"stem": "What does the word mean in line 20?"}, "context_missing"),
        ({"status": "held"}, "held"),
        ({"status": "needs_key"}, "held"),
        ({"c": ""}, "option_missing"),
        ({"c": None}, "option_missing"),
        ({"c": "Mass "}, "options_equal"),
        ({"d": "[?]"}, "unreadable"),
        ({"d": "?"}, "unreadable"),
        ({"stem": "[?] means what?"}, "unreadable"),
        ({"a": "[graph]", "b": "[graph] 2"}, "figure_missing"),
        ({"media": True}, "figure_missing"),
        ({"stem": "How many rectangles are there in the diagram?"}, "figure_missing"),
        ({"stem": "In the figure below what is the value of b?"}, "figure_missing"),
        ({"stem": "The block slides as shown in the diagram."}, "figure_missing"),
        ({"stem": "Fill blank (52) in the passage."}, "context_missing"),
        ({"stem": "The book is an interesting read. The underlined word is a/an"}, "context_missing"),
        ({"stem": "What does the author suggest in this extract?"}, "context_missing"),
        ({"stem": "Choose the meaning of the italicized word: a mild rain"}, "context_missing"),
        ({"b": "1 3"}, "maths_flattened"),
        ({"b": "4.13\u00d71016 rad"}, "maths_flattened"),
        ({"b": "1.4\u00d710-7 N"}, "maths_flattened"),
        ({"b": "20 ms-1"}, "maths_flattened"),
        ({"stem": "The way gone is x = 3t3 + 5t2 + 4t. How fast is it?"}, "maths_flattened"),
        ({"stem": "What is 2(p2 - q)?"}, "maths_flattened"),
        ({"stem": "x 2 - 4 = 0"}, "maths_flattened"),
        ({"a": "10 \u2212 9", "b": "10 \u2212 6"}, "maths_flattened"),
        ({"stem": "x = 4", "rich": "<p>\\frac{1}{2 = 4</p>"}, "maths_flattened"),
        ({"conflict": "A (1x) vs B (1x)"}, "answers_disagree"),
        ({"checks": [(PUBLICATION, 0)]}, "answers_disagree"),
        ({"checks": [(PUBLICATION, 1), ("another site", 0)]}, "answers_disagree"),
    ],
)
def test_what_cannot_be_shown_is_stored_with_the_reason(tmp_path: Path, changes: dict[str, Any], problem: str) -> None:
    q = one(tmp_path, **changes)
    assert problem in q["problems"]
    assert q["key_raw"] == changes.get("key", "B")


def test_nothing_the_file_says_is_lost(tmp_path: Path) -> None:
    rows = read(master(tmp_path, {"Q1": {"conflict": "A vs B", "chapter": "Physics General", "media": True}}), {})
    raw = rows.questions[0]["raw"]
    assert (raw["conflict_details"], raw["chapter"]) == ("A vs B", "Physics General")
    assert raw["cross_checks"][0]["source_name"] == PUBLICATION
    assert raw["media"] == [{"media_id": 1, "canonical_id": "Q1"}]
    assert rows.exams[0]["raw"]["negative_marking"] == 0.25


def test_a_stem_with_its_maths_as_html_reads_as_printed(tmp_path: Path) -> None:
    q = one(tmp_path, stem="x 2 = 4", rich="<math><msup><mi>x</mi><mn>2</mn></msup></math> = 4", a="No such value")
    assert q["problems"] == []
    assert q["stem_html"].startswith("<math>")


def test_a_formula_that_came_through_mathml_is_kept_back_as_a_lost_root_cannot_be_seen(tmp_path: Path) -> None:
    formula = {"stem": "What is r?", "a": "59", "b": "58", "c": "57", "d": "56"}
    maths = {"stem": "Solve it", "rich": "<math><mi>x</mi></math>"}
    questions = read(master(tmp_path, {"Q1": formula, "Q2": maths}), {}).questions
    assert questions[0]["problems"] == ["maths_flattened"]
    assert one(tmp_path, **formula)["problems"] == []


def test_a_question_read_by_hand_stays_in_view_but_every_other_rule_still_holds(tmp_path: Path) -> None:
    formula = {"stem": "What is r?", "a": "59", "b": "58", "c": "57", "d": "56"}
    maths = {"stem": "Solve it", "rich": "<math><mi>x</mi></math>"}
    read_whole = read(master(tmp_path, {"C365-ADM-035091": formula, "Q2": maths}), {}).questions
    assert read_whole[0]["problems"] == []
    lost = read(master(tmp_path, {"C365-ADM-035091": {**formula, "a": "x 2"}, "Q2": maths}), {}).questions
    assert lost[0]["problems"] == ["maths_flattened"]


@pytest.mark.parametrize("option", ["CO2", "Ca(OH)2", "C6H12O6", "3p orbital", "p53", "2n + 1", "10 m", "5\u00d720 cm"])
def test_formulas_and_products_read_as_printed(tmp_path: Path, option: str) -> None:
    assert one(tmp_path, b=option)["problems"] == []


@pytest.mark.parametrize("stem", ["Which bonus share is issued?", "Under which article (অনুচ্ছেদ) is it?"])
def test_a_bonus_share_and_an_article_of_the_constitution_are_plain_questions(tmp_path: Path, stem: str) -> None:
    assert one(tmp_path, stem=stem, explanation="A bonus share is free.")["problems"] == []


@pytest.mark.parametrize(
    "text",
    ["1 3", "x 2", "C O 2", "( \u2212 1 2 )", "0 . 3", r"\frac{1}{3}", "x^2", "NO_2", "$x^2", "11.2 k m s \u2212 1",
     "a b x - 3", "1 x", "m s -1"],
)  # fmt: skip
def test_flattened_maths_is_found(text: str) -> None:
    assert flattened(text)


@pytest.mark.parametrize(
    "text",
    ["2√2", "x + 1/x", "3 rad/s", "4 Ω, 12 Ω", "0.02", "$x^2 + 1$", "imprisonment in 1964.", "A 5 kg box", "5 A",
     "252 m", "v/√2", "CO₂", "between 25 and 1000", "20 m/s"],
)  # fmt: skip
def test_plain_words_and_numbers_are_not_flattened_maths(text: str) -> None:
    assert not flattened(text)


def test_the_makers_notes_templates_and_another_questions_words_are_no_explanation(tmp_path: Path) -> None:
    shared = {"explanation": "Paralympics are for athletes with disabilities."}
    file = master(tmp_path, {
        "NOTE": {"explanation": "Printed key and own solve agree: it has a direction."},
        "S1": shared, "S2": {**shared, "a": "disabled"},
        "CARD": {"explanation": "The answer is Force.", "quality": "structured_guide"},
        "HOLD": {"explanation": "Under review.", "quality": "qa_hold"},
    })  # fmt: skip
    assert [q["explanation"] for q in read(file, {}).questions] == [None] * 5


def test_words_about_both_groups_are_not_two_right_answers(tmp_path: Path) -> None:
    assert one(tmp_path, explanation="Group AB blood has both A and B antigens.")["problems"] == []


def test_a_question_the_review_found_wrong_is_kept_back(tmp_path: Path) -> None:
    assert read(master(tmp_path, {"C365-ADM-014927": {}}), {}).questions[0]["problems"] == ["reviewed"]


def test_a_catch_all_chapter_is_no_chapter(tmp_path: Path) -> None:
    assert one(tmp_path, chapter="Physics General")["chapter"] is None


def test_a_subject_we_do_not_have_is_other_and_keeps_its_code(tmp_path: Path) -> None:
    q = one(tmp_path, subject=2)
    assert (q["subject_id"], q["subject_code"]) == ("other", "HIST")


# --- where its answer comes from


def test_an_answer_is_verified_only_by_campus365s_own_publication(tmp_path: Path) -> None:
    file = master(tmp_path, {
        "OURS": {}, "WEB": {"exams": ["CU_A"]}, "BOTH": {"exams": ["CU_A", "RU_B"]}, "NONE": {"exams": []},
        "SOLVER": {"checks": [("blind_solver", 1)]},
        "MATCHED": {"explanation": "Structured source key (B) from Avijatra structured archive"},
    })  # fmt: skip
    assert {q["id"]: (q["source"], q["verified"]) for q in read(file, {}).questions} == {
        "OURS": ("campus365", True), "WEB": ("web", False), "BOTH": ("campus365", True), "NONE": ("web", False),
        "SOLVER": ("campus365", False), "MATCHED": ("campus365", False),
    }  # fmt: skip


def _sections(first: list[str]) -> dict[str, dict[str, Any]]:
    """Two sections of one paper, each numbered from 1; the second one's keys are B, C, D, A, B, C."""
    questions = {}
    for section, keys in (("one", first), ("two", ["B", "C", "D", "A", "B", "C"])):
        for n, (key, word) in enumerate(zip(keys, ("fox", "hen", "owl", "cat", "dog", "bee"), strict=True), start=1):
            questions[f"{section}-{n}"] = {
                "stem": f"Section {section} asks about the {word}?", "no": n, "key": key,
                "explanation": f"The {word} of section {section}.",
            }  # fmt: skip
    return questions


def test_a_paper_whose_sections_share_the_last_ones_keys_is_never_shown(tmp_path: Path) -> None:
    rows = read(master(tmp_path, {**_sections(["B", "C", "D", "A", "B", "C"]), "WEB": {"exams": ["CU_A"]}}), {})
    assert rows.misjoined == ["RU_B"]
    assert {q["id"] for q in rows.questions if "key_misjoined" not in q["problems"]} == {"WEB"}


def test_sections_with_keys_of_their_own_are_fine(tmp_path: Path) -> None:
    rows = read(master(tmp_path, _sections(["A", "C", "A", "B", "D", "A"])), {})
    assert rows.misjoined == []
    assert all(q["problems"] == [] for q in rows.questions)


OPTIONS = frozenset({"mass", "force", "time", "work"})


@pytest.mark.parametrize(
    ("ours", "in_papers", "problems"),
    [
        (OurQuestion(OPTIONS, "force", held=False), True, []),
        (OurQuestion(OPTIONS, "work", held=False), True, ["differs_from_our_key"]),
        (OurQuestion(OPTIONS, "force", held=True), True, ["held"]),
        (OurQuestion(frozenset({"other", "options"}), "other", held=False), False, []),  # another question
    ],
)
def test_a_question_of_our_papers_is_marked_and_our_key_is_the_one_that_counts(
    tmp_path: Path, ours: OurQuestion, in_papers: bool, problems: list[str]
) -> None:
    known = {stem_key("<p>Which of these is a <b>vector</b> quantity</p>"): [ours]}
    q = read(master(tmp_path, {"Q1": {}}), known).questions[0]
    assert (q["in_papers"], q["problems"]) == (in_papers, problems)


# --- the file


def test_an_unknown_subject_stops_the_load(tmp_path: Path) -> None:
    file = master(tmp_path, {"Q1": {"subject": 9}}, extra="INSERT INTO subjects VALUES (9, 'XYZ');")
    with pytest.raises(BankFileError, match="unknown subject code 'XYZ'"):
        read(file, {})


@pytest.mark.parametrize(
    "extra", ["ATTACH DATABASE '/tmp/other.db' AS other;", "PRAGMA writable_schema = 1;", "not sql"]
)
def test_a_file_that_does_anything_else_is_refused(tmp_path: Path, extra: str) -> None:
    with pytest.raises(BankFileError, match="is not the master SQL"):
        read(master(tmp_path, {"Q1": {}}, extra=extra), {})


def test_a_row_of_a_paper_the_file_does_not_have_is_said_plainly(tmp_path: Path) -> None:
    with pytest.raises(BankFileError, match="is not the master SQL"):
        read(master(tmp_path, {"Q1": {"exams": ["NO_SUCH"]}}), {})


# --- the database


async def _counts(session: AsyncSession) -> tuple[int, ...]:
    models = (BankExam, BankQuestion, BankAppearance, BankWritten)
    return tuple([await session.scalar(select(func.count()).select_from(m)) or 0 for m in models])


async def test_a_load_says_where_each_question_really_came_and_how_often(
    tmp_path: Path, db_session: AsyncSession
) -> None:
    """BASE's stem has words of its own; "Choose the correct one" in two tests proves nothing without their papers."""
    both = [e["id"] for e in read(master(tmp_path, {"Q1": {}}), {}).exams]
    rows = read(
        master(tmp_path, {"Q1": {"exams": both}, "Q2": {"exams": both, "stem": "Choose the correct one"}, "Q3": {}}), {}
    )
    await store(db_session, rows)
    found = await db_session.execute(select(BankQuestion.id, BankQuestion.times_asked))
    assert dict(found.tuples().all()) == {"Q1": 2, "Q2": 0, "Q3": 1}
    shown = await db_session.scalars(select(BankAppearance.question_id).where(BankAppearance.same_question))
    assert sorted(shown) == ["Q1", "Q1", "Q3"]
    assert "repeated 1, once 1, not known 1" in rows.summary()
    assert (await _counts(db_session))[2] == 5  # the file's own appearances all stay


def test_one_test_listed_under_two_names_is_counted_and_tagged_once(tmp_path: Path) -> None:
    """Six questions in both papers: the second paper is the first under another name, whatever it is called."""
    both = [e["id"] for e in read(master(tmp_path, {"Q1": {}}), {}).exams]
    questions = {f"Q{i}": {"exams": both, "stem": f"What is force number {i}?"} for i in range(1, 7)}
    far = read(master(tmp_path, questions), {})
    assert {q["times_asked"] for q in far.questions} == {2}  # years apart: really asked again
    one_season = "UPDATE exams SET session = '2019-20';"
    rows = read(master(tmp_path, questions, extra=one_season), {})
    assert {q["times_asked"] for q in rows.questions} == {1}
    assert sum(a["tagged"] for a in rows.appearances) == 6
    assert all(a["same_question"] for a in rows.appearances)  # still practised under both universities
    assert "listings taken as one test by the questions they share (1;" in rows.summary()


def test_a_question_from_another_papers_page_has_no_tag_and_no_university(tmp_path: Path) -> None:
    other = "https://site.test/medical/all/mcq-questions"
    rows = read(master(tmp_path, {"Q1": {"ref": other}, "Q2": {}}), {})
    flags = {a["question_id"]: (a["same_question"], a["tagged"]) for a in rows.appearances}
    assert flags == {"Q1": (False, False), "Q2": (True, True)}
    assert {q["id"]: q["times_asked"] for q in rows.questions} == {"Q1": 0, "Q2": 1}


async def test_loading_again_replaces_the_bank(tmp_path: Path, db_session: AsyncSession) -> None:
    written = _insert("written_questions", 1, "RU_B", 1, "Physics", "Prove it.", "")
    await store(db_session, read(master(tmp_path, {"Q1": {}, "Q2": {"key": None}}, extra=written), {}))
    assert await _counts(db_session) == (2, 2, 2, 1)
    await store(db_session, read(master(tmp_path, {"Q1": {"b": "Velocity"}}), {}))
    assert await _counts(db_session) == (2, 1, 1, 0)
    q = await db_session.scalar(select(BankQuestion).execution_options(populate_existing=True))
    assert q is not None
    assert q.options["B"] == "Velocity"


async def test_a_failure_in_the_middle_leaves_the_bank_as_it_was(tmp_path: Path, db_session: AsyncSession) -> None:
    await store(db_session, read(master(tmp_path, {"Q1": {}}), {}))
    rows = read(master(tmp_path, {"Q1": {}, "Q2": {"stem": "Another question altogether?"}}), {})
    rows.appearances[1]["question_id"] = "NO_SUCH"
    with pytest.raises(IntegrityError):
        await store(db_session, rows)
    await db_session.rollback()
    assert await _counts(db_session) == (2, 1, 1, 0)


async def test_a_cut_off_file_does_not_empty_the_bank(tmp_path: Path, db_session: AsyncSession) -> None:
    three = {f"Q{n}": {"stem": f"What is said about the {w}?"} for n, w in enumerate(("fox", "hen", "owl"))}
    await store(db_session, read(master(tmp_path, three), {}))
    cut: list[dict[str, dict[str, Any]]] = [{}, {"Q1": {}}]
    for questions in cut:
        with pytest.raises(BankFileError, match="nothing was written"):
            await store(db_session, read(master(tmp_path, questions), {}))
    assert (await _counts(db_session))[1] == 3
    await store(db_session, read(master(tmp_path, {"Q1": {}}), {}), allow_shrink=True)
    assert (await _counts(db_session))[1] == 1


async def test_our_papers_questions_come_from_their_current_releases(db_session: AsyncSession) -> None:
    db_session.add(University(code="DU", name_en="DU", name_bn="DU", negative_marking_default=0))
    await db_session.flush()
    db_session.add(Course(id="DU-A-bn", university_code="DU", unit_code="A", language="bn", title_en="A", title_bn="A"))
    await db_session.flush()
    db_session.add(
        QuestionSet(note_code="N1", course_id="DU-A-bn", academic_year="2025-26", current_release="v2", status="ok")
    )
    await db_session.flush()
    for release, stem in (("v1", "The old wording of it"), ("v2", "The <i>new</i> wording")):
        question = {
            "stem": {"html": stem}, "answer": "A", "held": False,
            "options": {"A": {"html": "<b>One</b>"}, "B": {"html": "Two"}},
        }  # fmt: skip
        db_session.add(
            QuestionSetRelease(
                note_code="N1",
                release=release,
                source_hash=release,
                duration_min=1,
                negative_marking=0,
                total_questions=1,
                bundle={"questions": [question]},
            )
        )
    await db_session.flush()
    assert await our_questions(db_session) == {
        "thenewwording": [OurQuestion(frozenset({"one", "two"}), "one", held=False)]
    }


# --- the command


def test_dry_run_says_what_would_be_stored(tmp_path: Path) -> None:
    file = master(tmp_path, {"Q1": {}, "Q2": {"exams": ["CU_A"]}, "Q3": {"key": None}})
    out, err = io.StringIO(), io.StringIO()
    assert cli.main(["bank", str(file), "--dry-run"], stdout=out, stderr=err) == 0
    assert "papers 2, questions 3, appearances 3, written 0" in out.getvalue()
    assert "ready: 1 with Campus365's own answer, 1 whose answer is not verified" in out.getvalue()
    assert "no_answer 1" in out.getvalue()


def test_a_missing_or_wrong_file_is_said_plainly(tmp_path: Path) -> None:
    err = io.StringIO()
    assert cli.main(["bank", str(tmp_path / "none.sql")], stdout=io.StringIO(), stderr=err) == 2
    assert "no file" in err.getvalue()
    wrong = tmp_path / "wrong.sql"
    wrong.write_text("CREATE TABLE x (y TEXT);", encoding="utf-8")
    assert cli.main(["bank", str(wrong), "--dry-run"], stdout=io.StringIO(), stderr=err) == 2
    assert "is not the master SQL" in err.getvalue()
