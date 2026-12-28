"""F052: a new release of a set re-grades the stored attempts that depend on a corrected question (FR-16, D-047), and
GET/POST /api/v1/me/corrections tell the student's app. Releases come from the real importer: the recorded DU_B_2025-26
page as v1, and the same page with a new release_version and one change as v2 (built in memory, like the importer's
own new-release tests). Expected marks come from the grading engine, never typed by hand."""

import uuid
from decimal import Decimal
from typing import Any

import httpx
import pytest
import respx
from sqlalchemy import delete, func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.domain.corrections import ReleaseQuestion, compare_releases
from app.domain.grading import GradedQuestion, GradeResult, grade
from app.importer.catalog import Catalog
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.attempts.results import result_values
from app.modules.content.models import QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from tests.importer.test_import_cli import page, run
from tests.modules.attempts.test_attempts import (
    AUTH,
    BN,
    OTHER,
    RELEASE,
    RULES,
    bundle,
    committed,
    expected,
    key,
    post,
    sheet,
)

Q1 = "dub202526_1_01"  # key B in v1
Q2 = "dub202526_1_02"  # held in v1 (answer null)
V1, V2 = RELEASE, "v2-2026-12-20"
NEW_RELEASE = ('"release_version": "v1 (14 Dec 2026)"', '"release_version": "v2 (20 Dec 2026)"')
Q1_KEY = (
    '"options": {"A": "জুগুপ্সা", "B": "জিগমিষা", "C": "জঙ্গম", "D": "গমনেচ্ছা"}, "answer": "B"',
    '"options": {"A": "জুগুপ্সা", "B": "জিগমিষা", "C": "জঙ্গম", "D": "গমনেচ্ছা"}, "answer": "C"',
)


def v2_page(*changes: tuple[str, str]) -> str:
    text = page(BN, *NEW_RELEASE)
    for old, new in changes:
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    return text


async def import_v2(session: AsyncSession, catalog: Catalog, *changes: tuple[str, str]) -> Any:
    await committed(session)
    result = await run(session, catalog, pages={BN: v2_page(*changes)})
    item = next(s for s in result.sets if s.note_code == BN)
    assert item.ok, item.error
    await committed(session)
    return item


def v2_key(**changes: str | None) -> list[dict[str, Any]]:
    out = []
    for q in bundle()["questions"]:
        q = dict(q)
        if q["id"] in changes:
            q["answer"] = changes[q["id"]]
        out.append(q)
    return out


def graded(answers: dict[str, str | None], questions: list[dict[str, Any]]) -> GradeResult:
    """The engine's result on a v2 paper (expected() grades v1, the committed bundle)."""
    marked = [
        GradedQuestion(id=q["id"], subject=q["subject"], answer=q["answer"], held=q["held"],
                       bonus=q["bonus_reason"] is not None)
        for q in questions
    ]  # fmt: skip
    return grade(marked, answers, Decimal(str(bundle()["negative_marking"])), RULES)


async def attempt(session: AsyncSession, attempt_id: uuid.UUID) -> Attempt:
    row = await session.get(Attempt, attempt_id, populate_existing=True)
    assert row is not None
    return row


async def release_id(session: AsyncSession, release: str) -> uuid.UUID:
    rid = await session.scalar(
        select(QuestionSetRelease.id).where(QuestionSetRelease.note_code == BN, QuestionSetRelease.release == release)
    )
    assert rid is not None
    return rid


async def corrections(session: AsyncSession) -> list[AttemptCorrection]:
    return list(await session.scalars(select(AttemptCorrection)))


# --- comparing two releases (pure) ---------------------------------------------------------------------------------


def q(
    qid: str,
    answer: str | None = "A",
    held: bool = False,
    stem: str = "s",
    options: str = "abcd",
    svg: str | None = None,
    bonus: bool = False,
) -> ReleaseQuestion:
    return ReleaseQuestion(id=qid, stem=stem, options=tuple(options), answer=answer, held=held, bonus=bonus, svg=svg)


def test_a_changed_key_held_flag_or_bonus_is_a_correction() -> None:
    old = [q("1"), q("2", answer=None, held=True), q("3"), q("4")]
    new = [q("1", answer="B"), q("2", answer="C", held=False), q("3"), q("4")]

    comparison = compare_releases(old, new)

    assert comparison.comparable and comparison.corrected == {"1", "2"}


def test_a_changed_list_of_right_options_is_a_correction() -> None:
    # F104: "A" → "A,B" (or back) changes who is right, so the attempts are re-graded
    old = [ReleaseQuestion(id="1", stem="s", options=tuple("abcd"), answer="A", held=False, bonus=False), q("2")]
    new = [
        ReleaseQuestion(
            id="1", stem="s", options=tuple("abcd"), answer="A", held=False, bonus=False, accepted=("A", "B")
        ),
        q("2"),
    ]
    assert compare_releases(old, new).corrected == {"1"}
    assert compare_releases(new, old).corrected == {"1"}


def test_the_stored_bundles_accepted_list_is_read_for_the_comparison() -> None:
    from app.domain.corrections import questions_from_bundle

    rich = {"html": "x", "latex_ok": True}
    item = {"id": "1", "stem": rich, "options": dict.fromkeys("ABCD", rich), "answer": "A", "held": False}
    (one,) = questions_from_bundle({"questions": [item]})
    (several,) = questions_from_bundle({"questions": [{**item, "accepted": ["A", "D"]}]})
    assert (one.accepted, several.accepted) == ((), ("A", "D"))


def test_a_question_not_scored_is_compared_as_held() -> None:
    # F106: a later release that scores a question (its figure attached) is a marking change for it
    from app.domain.corrections import questions_from_bundle

    rich = {"html": "x", "latex_ok": True}
    item = {"id": "1", "stem": rich, "options": dict.fromkeys("ABCD", rich), "answer": "A", "held": False}
    (unscored,) = questions_from_bundle({"questions": [{**item, "not_scored": "figure_missing"}]})
    (scored,) = questions_from_bundle({"questions": [item]})
    assert (unscored.held, scored.held) == (True, False)
    assert compare_releases([unscored], [scored]).corrected == {"1"}


def test_releases_with_other_questions_are_not_comparable() -> None:
    comparison = compare_releases([q("1"), q("2")], [q("1"), q("3")])

    assert not comparison.comparable
    assert comparison.reason == "questions differ (1 added, 1 removed)"


@pytest.mark.parametrize("change", [{"stem": "reworded"}, {"options": "abdc"}, {"svg": "<svg>new figure</svg>"}])
def test_a_corrected_question_that_was_also_reworded_is_not_comparable(change: dict[str, Any]) -> None:
    comparison = compare_releases([q("1"), q("2")], [q("1", answer="B", **change), q("2")])

    assert not comparison.comparable
    assert comparison.reason is not None and "also reworded: 1" in comparison.reason


def test_text_changes_alone_are_not_corrections_but_are_listed() -> None:
    comparison = compare_releases([q("1"), q("2"), q("3")], [q("1", stem="typo fixed"), q("2", svg="<svg/>"), q("3")])

    assert comparison.comparable and comparison.corrected == frozenset()
    assert comparison.reworded == {"1", "2"}


def test_a_bonus_now_given_is_a_correction() -> None:
    comparison = compare_releases([q("1")], [q("1", bonus=True)])

    assert comparison.comparable and comparison.corrected == {"1"}


def test_a_changed_negative_marking_is_not_comparable() -> None:
    old, new = [q("1"), q("2")], [q("1", answer="B"), q("2")]

    changed = compare_releases(old, new, negative_marking=(Decimal("0.25"), Decimal("0.20")))
    same = compare_releases(old, new, negative_marking=(Decimal("0.25"), Decimal("0.25")))

    assert not changed.comparable and changed.reason == "negative marking changed (0.25 → 0.20)"
    assert same.comparable and same.corrected == {"1"}


# --- re-grading on import ------------------------------------------------------------------------------------------


async def test_a_corrected_key_re_grades_a_stored_mock_and_records_the_change(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = {**sheet(), Q1: "C"}  # wrong in v1, right in v2
    assert (await post(http, answers=answers)).status_code == 200
    before = expected(answers)

    item = await import_v2(db_session, catalog, Q1_KEY)

    assert (item.outcome, item.regraded, item.regrade_not_comparable) == ("new_release", 1, 0)
    stored = await attempt(db_session, uuid.UUID(int=1))
    after = graded(answers, v2_key(**{Q1: "C"}))
    assert stored.release_id == await release_id(db_session, V2)
    assert (format(stored.mark, "f"), format(stored.percent, "f")) == (after.mark_text, after.percent_text)
    assert stored.mark != before.mark  # the correction changed this student's mark
    assert stored.counts == after.counts.as_dict()
    outcome = await db_session.scalar(
        select(AttemptAnswer.outcome).where(
            AttemptAnswer.attempt_id == stored.attempt_id, AttemptAnswer.question_id == Q1
        )
    )
    assert outcome == "right"
    [row] = await corrections(db_session)
    assert (format(row.old_mark, "f"), format(row.new_mark, "f")) == (before.mark_text, after.mark_text)
    assert row.corrected_question_ids == [Q1]


async def test_a_re_grade_also_rewrites_an_outcome_a_later_rule_names_differently(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    """F078: an attempt stored before a rule change (a bonus question without a key kept `wrong`) gets every outcome
    the new grading changed, not only the corrected question's, so its rows agree with its counts."""
    answers = {**sheet(), Q1: "C"}
    await post(http, answers=answers)
    after = graded(answers, v2_key(**{Q1: "C"}))
    other = next(qid for qid, o in after.outcomes.items() if qid != Q1 and o in ("right", "wrong"))
    stale = "blank"  # a label the engine no longer gives this question, as an older rule would have stored
    await db_session.execute(
        update(AttemptAnswer)
        .where(AttemptAnswer.attempt_id == uuid.UUID(int=1), AttemptAnswer.question_id == other)
        .values(outcome=stale)
    )
    await db_session.commit()

    await import_v2(db_session, catalog, Q1_KEY)

    rows = dict(
        (await db_session.execute(
            select(AttemptAnswer.question_id, AttemptAnswer.outcome).where(AttemptAnswer.attempt_id == uuid.UUID(int=1))
        )).tuples().all()
    )  # fmt: skip
    assert rows[other] == after.outcomes[other] != stale
    assert rows == {qid: str(o) for qid, o in after.outcomes.items()}


async def test_the_student_is_told_once_and_only_about_their_own_attempts(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = {**sheet(), Q1: "C"}
    await post(http, answers=answers)
    await import_v2(db_session, catalog, Q1_KEY)
    before, after = expected(answers), graded(answers, v2_key(**{Q1: "C"}))

    listed = await http.get("/api/v1/me/corrections", headers=AUTH)

    assert listed.status_code == 200
    [item] = listed.json()["items"]
    assert {k: item[k] for k in ("attempt_id", "note_code", "course_id", "mode", "from_release", "to_release")} == {
        "attempt_id": str(uuid.UUID(int=1)), "note_code": BN, "course_id": "DU-B-bn", "mode": "mock",
        "from_release": V1, "to_release": V2,
    }  # fmt: skip
    assert (item["old_mark"], item["new_mark"]) == (before.mark_text, after.mark_text)
    assert (item["old_percent"], item["new_percent"]) == (before.percent_text, after.percent_text)
    assert item["corrected_question_ids"] == [Q1]
    assert (await http.get("/api/v1/me/corrections", headers=OTHER)).json() == {"items": []}
    assert (await http.get("/api/v1/me/corrections?course_id=DU-A-en", headers=AUTH)).json() == {"items": []}

    seen = f"/api/v1/me/corrections/{item['correction_id']}/seen"
    assert (await http.post(seen, headers=OTHER)).status_code == 404  # someone else's is "not found"
    assert (await http.post(seen, headers=AUTH)).status_code == 204
    assert (await http.post(seen, headers=AUTH)).status_code == 204  # a retry is fine
    assert (await http.get("/api/v1/me/corrections", headers=AUTH)).json() == {"items": []}
    missing = await http.post(f"/api/v1/me/corrections/{uuid.UUID(int=9)}/seen", headers=AUTH)
    assert (missing.status_code, missing.json()["error"]["code"]) == (404, "correction_not_found")


async def test_the_attempt_reads_back_on_the_new_release(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = {**sheet(), Q1: "C"}
    await post(http, answers=answers, client_result={"mark": expected(answers).mark_text})
    await import_v2(db_session, catalog, Q1_KEY)

    detail = (await http.get(f"/api/v1/attempts/{uuid.UUID(int=1)}", headers=AUTH)).json()

    assert detail["release"] == V2
    assert detail["mark"] == graded(answers, v2_key(**{Q1: "C"})).mark_text
    assert next(a for a in detail["answers"] if a["question_id"] == Q1)["outcome"] == "right"
    assert detail["grade_matches_client"] is None  # the app's mark was for the old key
    listed = (await http.get("/api/v1/attempts", headers=AUTH)).json()["items"]
    assert [(i["release"], i["grade_matches_client"]) for i in listed] == [(V2, None)]


async def test_an_unheld_question_now_counts(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = {**sheet(), Q2: "B"}
    await post(http, answers=answers)
    unhold = [
        ('"answer": null, "explanation": "Review Dec 14: The textbook gives',
         '"answer": "B", "explanation": "Review Dec 14: The textbook gives'),
        ('Index = নির্দেশক, নির্ঘণ্ট)", "held": true', 'Index = নির্দেশক, নির্ঘণ্ট)", "held": false'),
    ]  # fmt: skip

    item = await import_v2(db_session, catalog, *unhold)

    assert item.regraded == 1
    v2 = [{**q, "held": False} if q["id"] == Q2 else q for q in v2_key(**{Q2: "B"})]
    after = graded(answers, v2)
    stored = await attempt(db_session, uuid.UUID(int=1))
    assert (stored.scored_total, format(stored.mark, "f")) == (after.scored_total, after.mark_text)
    assert stored.scored_total == expected(answers).scored_total + 1


async def test_a_practice_without_the_corrected_question_is_left_alone(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    others = {qid: a for qid, a in list(key().items())[2:6]}
    with_q1 = {Q1: "C", **others}
    await post(http, mode="practice", answers=others)
    await post(http, mode="practice", answers=with_q1, attempt_id=str(uuid.UUID(int=2)))

    item = await import_v2(db_session, catalog, Q1_KEY)

    assert item.regraded == 1
    untouched, regraded = await attempt(db_session, uuid.UUID(int=1)), await attempt(db_session, uuid.UUID(int=2))
    assert untouched.release_id == await release_id(db_session, V1)
    assert regraded.release_id == await release_id(db_session, V2)
    assert regraded.mark is None and regraded.counts["right"] == 5  # accuracy only; Q1 is right now
    [row] = await corrections(db_session)
    assert (row.attempt_id, row.old_mark, row.new_mark) == (uuid.UUID(int=2), None, None)


async def test_a_corrected_question_that_was_reworded_is_not_re_graded(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await post(http, answers={**sheet(), Q1: "C"})
    reordered = (Q1_KEY[0], Q1_KEY[1].replace('"C": "জঙ্গম", "D": "গমনেচ্ছা"', '"C": "গমনেচ্ছা", "D": "জঙ্গম"'))

    item = await import_v2(db_session, catalog, reordered)

    assert (item.regraded, item.regrade_not_comparable) == (0, 1)
    assert item.regrade_reasons == [f"{V1} → {V2}: corrected question(s) also reworded: {Q1}"]
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V1)
    assert await corrections(db_session) == []


async def test_a_new_release_without_corrections_changes_no_attempt(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await post(http)

    item = await import_v2(db_session, catalog)  # only the release name changed

    assert item.regraded == 0
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V1)
    again = await run(db_session, catalog, pages={BN: v2_page()})
    assert next(s for s in again.sets if s.note_code == BN).outcome == "unchanged"
    assert await corrections(db_session) == []


async def test_an_attempt_arriving_late_on_the_old_release_is_re_graded_at_submit(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await import_v2(db_session, catalog, Q1_KEY)
    answers = {**sheet(), Q1: "C"}

    response = await post(http, answers=answers, client_result={"mark": expected(answers).mark_text})

    assert response.status_code == 200
    data = response.json()
    after = graded(answers, v2_key(**{Q1: "C"}))
    assert (data["release"], data["mark"], data["grade_matches_client"]) == (V2, after.mark_text, None)
    [row] = await corrections(db_session)
    assert format(row.old_mark, "f") == expected(answers).mark_text
    replay = await post(http, answers=answers, client_result={"mark": expected(answers).mark_text})
    assert (replay.status_code, replay.json()["mark"]) == (200, after.mark_text)
    assert int(await db_session.scalar(select(func.count()).select_from(AttemptCorrection)) or 0) == 1


Q1_HELD = (
    '"explanation": "গমনের ইচ্ছা = জিগমিষা (গম্ + সন্)", "held": false',
    '"explanation": "গমনের ইচ্ছা = জিগমিষা (গম্ + সন্)", "held": true',
)
Q3_TYPO = ("দারুণ ঝড়, বুক পেতেছি গুলি কর।", "দারুণ ঝড়, বুক পেতেছি গুলি করো।")
Q3 = "dub202526_1_03"


async def import_release(session: AsyncSession, catalog: Catalog, name: str, *changes: tuple[str, str]) -> Any:
    """Import the recorded page as release [name] ("v3 (21 Dec 2026)") with [changes]."""
    text = page(BN, NEW_RELEASE[0], f'"release_version": "{name}"')
    for old, new in changes:
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    await committed(session)
    result = await run(session, catalog, pages={BN: text})
    item = next(s for s in result.sets if s.note_code == BN)
    await committed(session)
    return item


async def test_a_question_newly_held_stops_counting(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = sheet()  # Q1 right in v1
    await post(http, answers=answers)

    item = await import_v2(db_session, catalog, Q1_HELD)

    assert item.regraded == 1
    v2 = [{**q, "held": True} if q["id"] == Q1 else q for q in v2_key()]
    after = graded(answers, v2)
    stored = await attempt(db_session, uuid.UUID(int=1))
    assert (stored.scored_total, format(stored.mark, "f")) == (after.scored_total, after.mark_text)
    assert stored.scored_total == expected(answers).scored_total - 1
    assert stored.by_subject == result_values("mock", after)["by_subject"]
    assert stored.by_subject != result_values("mock", expected(answers))["by_subject"]
    outcome = await db_session.scalar(
        select(AttemptAnswer.outcome).where(
            AttemptAnswer.attempt_id == stored.attempt_id, AttemptAnswer.question_id == Q1
        )
    )
    assert outcome == "held"


async def test_a_changed_negative_marking_re_grades_nothing(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await post(http, answers={**sheet(), Q1: "C"})

    item = await import_v2(db_session, catalog, Q1_KEY, ('"negative_marking": 0.25', '"negative_marking": 0.2'))

    assert (item.regraded, item.regrade_not_comparable) == (0, 1)
    assert item.regrade_reasons == [f"{V1} → {V2}: negative marking changed (0.25 → 0.20)"]
    assert await corrections(db_session) == []


async def test_an_attempt_that_answered_a_reworded_question_is_not_moved(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await post(http, answers={**sheet(), Q1: "C", Q3: "C"})  # answers Q3
    assert sheet()[Q3] is None
    await post(http, answers={**sheet(), Q1: "C"}, attempt_id=str(uuid.UUID(int=2)))  # leaves Q3 blank

    item = await import_v2(db_session, catalog, Q1_KEY, Q3_TYPO)

    assert (item.regraded, item.regrade_not_comparable) == (1, 1)
    assert item.regrade_reasons == [f"{V1} → {V2}: an answered question was reworded"]
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V1)
    assert (await attempt(db_session, uuid.UUID(int=2))).release_id == await release_id(db_session, V2)


async def test_a_later_release_that_corrects_nothing_leaves_the_attempt_and_its_paper_is_still_served(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    answers = {**sheet(), Q1: "C"}  # Q3 blank
    await post(http, answers=answers)
    await import_v2(db_session, catalog, Q1_KEY)
    await post(http, answers=answers, attempt_id=str(uuid.UUID(int=2)))  # on v1, re-graded to v2 at submit

    v3 = await import_release(db_session, catalog, "v3 (21 Dec 2026)", Q1_KEY, Q3_TYPO)  # a typo fix only

    assert (v3.outcome, v3.regraded) == ("new_release", 0)
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V2)
    v2_id = await release_id(db_session, V2)
    rows = await corrections(db_session)
    assert sorted((r.attempt_id.int, r.to_release_id == v2_id) for r in rows) == [(1, True), (2, True)]
    # The phone takes a re-graded attempt's own paper, even when it is no longer the current one.
    served = await http.get(f"/api/v1/sets/{BN}/bundle?release={V2}", headers=AUTH)
    assert served.status_code == 200
    assert served.json()["release"] == V2
    assert served.headers["etag"].startswith(f'"{V2}:')
    current = (await http.get(f"/api/v1/sets/{BN}/bundle", headers=AUTH)).json()
    assert current["release"] == "v3-2026-12-21"


async def test_a_release_that_is_not_stored_or_not_a_name_is_not_served(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    unknown = await http.get(f"/api/v1/sets/{BN}/bundle?release=v9-2030-01-01", headers=AUTH)
    assert (unknown.status_code, unknown.json()["error"]["code"]) == (404, "set_not_found")
    other_set = await http.get(f"/api/v1/sets/NOPE/bundle?release={V1}", headers=AUTH)
    assert other_set.status_code == 404
    assert (await http.get(f"/api/v1/sets/{BN}/bundle?release=../x", headers=AUTH)).status_code == 422
    assert (await http.get(f"/api/v1/sets/{BN}/bundle?release={V1}")).status_code == 401
    assert (await http.get(f"/api/v1/sets/{BN}/bundle?release={V1}", headers=AUTH)).json()["release"] == V1


async def test_the_corrections_routes_need_a_token(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None
) -> None:
    assert (await http.get("/api/v1/me/corrections")).status_code == 401
    assert (await http.post(f"/api/v1/me/corrections/{uuid.UUID(int=9)}/seen")).status_code == 401


async def test_an_unexpected_re_grade_error_fails_that_set_alone_and_stores_nothing_of_it(
    http: httpx.AsyncClient,
    c365: respx.MockRouter,
    imported: None,
    db_session: AsyncSession,
    catalog: Catalog,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import app.importer.run as run_module

    await post(http, answers={**sheet(), Q1: "C"})

    async def broken(*_: Any, **__: Any) -> Any:
        raise KeyError("questions")

    monkeypatch.setattr(run_module, "regrade_set", broken)
    item = await import_release(db_session, catalog, "v2 (20 Dec 2026)", Q1_KEY)

    assert item.outcome == "failed"
    assert item.error == f"{BN}: re-grading stored attempts failed (KeyError); the set was left as it was"
    assert item.error_kind == "store"  # a storage failure, not a content refusal (the console tells them apart)
    stored = await db_session.scalar(
        select(func.count()).select_from(QuestionSetRelease).where(QuestionSetRelease.release == V2)
    )
    assert stored == 0  # rolled back with the set
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V1)


async def test_an_attempt_left_on_an_old_release_is_taken_by_the_next_run(
    http: httpx.AsyncClient, c365: respx.MockRouter, imported: None, db_session: AsyncSession, catalog: Catalog
) -> None:
    await import_v2(db_session, catalog, Q1_KEY)
    await post(http, answers={**sheet(), Q1: "C"})  # re-graded at submit
    # as if it had committed on v1 while v2 was being stored (or a re-grade had failed): back on v1, no correction
    await db_session.execute(
        update(Attempt)
        .where(Attempt.attempt_id == uuid.UUID(int=1))
        .values(release_id=await release_id(db_session, V1))
    )
    await db_session.execute(delete(AttemptCorrection))
    await db_session.commit()
    await committed(db_session)
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V1)

    again = await import_release(db_session, catalog, "v2 (20 Dec 2026)", Q1_KEY)

    assert (again.outcome, again.regraded, again.regrade_not_comparable, again.regrade_failed) == ("unchanged", 1, 0, 0)
    assert (await attempt(db_session, uuid.UUID(int=1))).release_id == await release_id(db_session, V2)
    assert len(await corrections(db_session)) == 1
