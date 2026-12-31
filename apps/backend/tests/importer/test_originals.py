"""F113: the bank's keys, options and maths come back from Campus365's own original papers, never by guessing. The ZIP
here is a small synthetic one in the originals' shape."""

import json
import zipfile
from pathlib import Path
from typing import Any

import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.importer.bank import BankFileError, read, stem_key, store
from app.importer.bank_content import from_html, from_text, misprinted
from app.importer.originals import read_originals
from app.modules.bank.models import BankQuestion
from tests.importer.test_bank import master

PAPER = "zip:RU/Unit_B/2018-19/RU_B_Set-1/questions.json"
PAGE = "DU/Unit_A/Campus365_DU_Unit-A_Offline-Interactive-Exam.html"
OPTIONS = {"A": "Mass", "B": "Force", "C": "Time", "D": "Work"}


def question(no: int = 1, *, subject: str = "Physics", **changes: Any) -> dict[str, Any]:
    q = {
        "subject": subject, "no": no, "stem": "Which of these is a vector quantity?", "options": OPTIONS,
        "passage": None, "figure": None, "has_figure_or_formula_image": False, "key": "B", "status": "verified",
    }  # fmt: skip
    return {**q, **changes}


def originals(path: Path, questions: list[dict[str, Any]], *, passages: Any = None, page: Any = None) -> Path:
    rows = [
        {"subject": q["subject"], "question_number": q["no"], "question": q.get("row", q["stem"])[:40],
         "key": q["key"], "status": q["status"], "accepted_keys": q.get("accepted_keys"),
         "proof_or_reason": q.get("proof", "It has a direction.")}
        for q in questions
    ]  # fmt: skip
    file = path / "originals.zip"
    folder = "_extracted_zips/" + PAPER.removeprefix("zip:").removesuffix("questions.json")
    with zipfile.ZipFile(file, "w") as archive:
        archive.writestr(folder + "questions.json", json.dumps({"questions": questions, "passages": passages}))
        archive.writestr(folder + "keys.json", json.dumps({"questions": rows}))
        if page is not None:
            archive.writestr(PAGE, f"<script>const EXAM = {json.dumps({'questions': page})};</script>")
    return file


def restored(tmp_path: Path, original: list[dict[str, Any]], *, ref: str = PAPER, **options: Any) -> dict[str, Any]:
    """The bank's question whose file row is `changes`, read with these originals."""
    changes = options.pop("changes", {})
    sql = master(tmp_path, {"Q1": {"ref": ref, **changes}})
    return read(sql, {}, originals(tmp_path, original, **options)).questions[0]


def test_a_wrong_key_is_corrected_from_its_own_paper(tmp_path: Path) -> None:
    q = restored(tmp_path, [question()], changes={"key": "D"})
    assert (q["answer"], q["key_raw"], q["problems"], q["verified"]) == ("B", "D", [], True)
    assert q["restored_from"] == PAPER
    assert q["raw"]["correct_key"] == "D"  # what the file said stays


def test_two_sections_with_the_same_number_keep_their_own_keys(tmp_path: Path) -> None:
    other = question(subject="English", stem="Choose the right word.", key="D")
    assert restored(tmp_path, [question(), other], changes={"key": "D"})["answer"] == "B"


def test_lost_maths_comes_back(tmp_path: Path) -> None:
    lost = {"stem": "What is a third of it?", "a": "1 3", "b": "2 3", "c": "1 2", "d": "3 4"}
    options = {"A": r"$\frac{1}{3}$", "B": r"$\frac{2}{3}$", "C": r"$\frac{1}{2}$", "D": r"$\frac{3}{4}$"}
    q = restored(tmp_path, [question(stem="What is a third of it?", options=options, key="A")], changes=lost)
    assert q["problems"] == []
    assert q["content"]["options"]["A"] == {"html": r"<tex>\frac{1}{3}</tex>", "latex_ok": True}


def test_a_key_they_solved_is_ready_but_not_verified(tmp_path: Path) -> None:
    q = restored(tmp_path, [question(status="solved")])
    assert (q["problems"], q["verified"]) == ([], False)


def test_a_key_they_corrected_with_a_proof_is_verified(tmp_path: Path) -> None:
    assert restored(tmp_path, [question(status="changed")])["verified"] is True


@pytest.mark.parametrize(
    ("original", "problem"),
    [
        ([question(status="held")], "held"),
        ([question(status="something new")], "held"),
        ([question(key=None)], "held"),
        ([question(key="F")], "held"),
        ([question(), question(2, status="held")], "held"),  # one of its papers holds it: not settled
        ([question(accepted_keys=["A", "B", "C", "D"])], "no_answer"),
        ([question(proof="Bonus: no option is right as printed")], "no_answer"),
        ([question(options={**OPTIONS, "D": r"$10^{-} 5$"})], "maths_flattened"),
        ([question(options={**OPTIONS, "D": r"$thesumofbothsides = 2$"})], "maths_flattened"),
        ([question(figure="figures/1.png")], "figure_missing"),
        ([question(has_figure_or_formula_image=True)], "figure_missing"),
        ([question(options={**OPTIONS, "D": "Mass"})], "options_equal"),
        ([question(options={**OPTIONS, "D": ""})], "option_missing"),
        ([question(options={**OPTIONS, "D": "[?]"})], "unreadable"),
        ([question(options={**OPTIONS, "D": r"$\unknowncommand{x}$"})], "not_drawable"),
        ([question(), question(2, key="C")], "originals_disagree"),
        ([question(passage="EN-P9")], "context_missing"),
    ],
)
def test_what_the_original_does_not_settle_stays_kept_back(
    tmp_path: Path, original: list[dict[str, Any]], problem: str
) -> None:
    assert problem in restored(tmp_path, original)["problems"]


def test_a_key_of_another_question_is_never_taken(tmp_path: Path) -> None:
    other = question(2, stem="Something else is asked?")
    q = restored(tmp_path, [question(key="D", row="Another question's words entirely"), other])
    assert (q["answer"], q["restored_from"]) == ("B", None)


def test_the_key_row_may_leave_out_the_signs_of_the_stem(tmp_path: Path) -> None:
    stem = "Which of $x$ and $y$ is a vector quantity?"
    q = restored(tmp_path, [question(stem=stem, row="Which of x and y is a vector quantity?")], changes={"stem": stem})
    assert (q["restored_from"], q["problems"]) == (PAPER, [])


def test_every_right_option_is_kept_when_the_paper_accepts_several(tmp_path: Path) -> None:
    q = restored(tmp_path, [question(accepted_keys=["C", "B"])])
    assert (q["answer"], q["accepted"], q["problems"]) == ("B", ["B", "C"], [])
    assert restored(tmp_path, [question(accepted_keys=["B"])])["accepted"] is None


def test_a_page_whose_notes_say_no_key_was_printed_is_not_verified(tmp_path: Path) -> None:
    page = {"q_html": "Which of these is a vector quantity?", "answer": "B", "held": False, "options": OPTIONS}
    for note, verified in (
        ("Force has a direction.", True),
        ("Paper had no printed key.", False),
        ("Printed key (none); corrected to B.", False),
    ):
        q = restored(tmp_path, [question()], ref=PAGE, page=[{**page, "explanation": note}])
        assert (q["problems"], q["verified"]) == ([], verified)


def test_the_same_stem_over_other_options_is_another_question(tmp_path: Path) -> None:
    other = question(2, options={"A": "Red", "B": "Blue", "C": "Green", "D": "White"}, key="D")
    q = restored(tmp_path, [other, question()])
    assert (q["answer"], q["options"]["B"], q["problems"]) == ("B", "Force", [])


def test_a_passage_comes_with_the_question(tmp_path: Path) -> None:
    stem = "What does the author say in the passage?"
    words = [{"id": "EN-P1", "text": "The Wright brothers built kites."}]
    q = restored(tmp_path, [question(stem=stem, passage="EN-P1")], passages=words, changes={"stem": stem})
    assert q["problems"] == []
    assert q["content"]["passage"]["html"] == "The Wright brothers built kites."


def test_an_exam_page_is_an_original_too(tmp_path: Path) -> None:
    page = [
        {"num": 1, "q_html": "Solve <math><msup><mi>x</mi><mn>2</mn></msup></math> now", "answer": "C", "held": False,
         "options": {"A": "1", "B": "<math><msqrt><mn>58</mn></msqrt></math>", "C": "3", "D": "4"}},
    ]  # fmt: skip
    lost = {"stem": "Solve x 2 now", "a": "1", "b": "58", "c": "3", "d": "4", "key": "A"}
    q = restored(tmp_path, [question()], ref=PAGE, page=page, changes=lost)
    assert (q["answer"], q["problems"], q["restored_from"]) == ("C", [], PAGE)
    assert q["content"]["options"]["B"]["html"] == r"<tex>\sqrt{58}</tex>"


def test_a_question_of_another_paper_is_not_touched(tmp_path: Path) -> None:
    q = restored(tmp_path, [question(key="D")], ref="zip:RU/another/questions.json")
    assert (q["answer"], q["restored_from"]) == ("B", None)


def test_two_keys_for_one_place_stop_the_load(tmp_path: Path) -> None:
    with pytest.raises(BankFileError, match="two keys for"):
        restored(tmp_path, [question(), question(key="C")])


def test_another_zip_is_refused(tmp_path: Path) -> None:
    file = tmp_path / "other.zip"
    with zipfile.ZipFile(file, "w") as archive:
        archive.writestr("readme.txt", "hello")
    with pytest.raises(ValueError, match="no paper found"):
        read_originals(file, stem_key)


def test_a_fifth_option_can_be_the_answer(tmp_path: Path) -> None:
    q = restored(tmp_path, [question(options={**OPTIONS, "E": "Velocity"}, key="E")])
    assert (q["answer"], q["options"]["E"], q["problems"]) == ("E", "Velocity", [])


async def test_restored_questions_are_stored(tmp_path: Path, db_session: AsyncSession) -> None:
    sql = master(tmp_path, {"Q1": {"ref": PAPER, "key": "D"}, "Q2": {"stem": "Something else is asked here?"}})
    zipped = originals(tmp_path, [question(options={**OPTIONS, "E": "Velocity"}, key="E")])
    await store(db_session, read(sql, {}, zipped))
    stored = {q.id: q for q in await db_session.scalars(select(BankQuestion))}
    assert (stored["Q1"].answer, stored["Q1"].restored_from) == ("E", PAPER)
    assert stored["Q2"].restored_from is None
    assert stored["Q2"].content is not None
    assert stored["Q2"].content["stem"]["html"] == "Something else is asked here?"


# --- what the app draws


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("a < b & c", "a &lt; b &amp; c"),
        ("$x^2$ now", "<tex>x^2</tex> now"),
        ("10^{-5} T and m^2", "10<sup>-5</sup> T and m<sup>2</sup>"),
        ("H_2O and K_w", "H<sub>2</sub>O and K<sub>w</sub>"),
        ("^{23}_{11}Na", "<sup>23</sup><sub>11</sub>Na"),
        ("S_N2", "S<sub>N</sub>2"),
        ("K_IP, K_sp", "K<sub>IP</sub>, K<sub>sp</sub>"),
        ("^nC_r and ^1_1H", "<sup>n</sup>C<sub>r</sub> and <sup>1</sup><sub>1</sub>H"),
        ("They **call off** it", "They <b>call off</b> it"),
        ("The cat ____ a rat", "The cat ____ a rat"),
        ("the __mild__ rain", "the <u>mild</u> rain"),
        ("<script>alert(1)</script>", "&lt;script&gt;alert(1)&lt;/script&gt;"),
    ],
)  # fmt: skip
def test_plain_text_becomes_what_a_student_reads(text: str, expected: str) -> None:
    assert from_text(text) == {"html": expected, "latex_ok": True}


def test_latex_without_dollar_signs_is_drawn_among_bangla_words_only() -> None:
    bangla = "\u0995\u09a4"
    assert from_text(rf"\frac{{1}}{{2}} {bangla}") == {
        "html": rf"<tex>\frac{{1}}{{2}}</tex> {bangla}",
        "latex_ok": True,
    }
    assert from_text(r"Find \frac{1}{2} of the whole") is None


@pytest.mark.parametrize("text", ["$x", r"$\frac{1}{2$", r"$\unknown{x}$", r"$\begin{tikz}x\end{tikz}$", r"$\left( x$"])
def test_a_formula_that_cannot_be_drawn_gives_nothing(text: str) -> None:
    assert from_text(text) is None


@pytest.mark.parametrize(
    ("latex", "broken"),
    [(r"10^{-} 5", True), (r"\log_{1} 0", True), (r"x^{-5}", False), (r"\text{the sum of both sides}", False),
     (r"\sin x \cos y", False), (r"x_{10}", False)],
)  # fmt: skip
def test_a_formula_the_source_broke_is_seen(latex: str, broken: bool) -> None:
    assert misprinted({"html": f"<tex>{latex}</tex>", "latex_ok": True}) is broken


def test_an_exam_pages_html_is_cleaned() -> None:
    assert from_html('Area <b>5</b> m^2<script>x()</script>') == {
        "html": "Area <b>5</b> m<sup>2</sup>", "latex_ok": True,
    }  # fmt: skip
    assert from_html('<a href="https://example.com">text</a>') is None
