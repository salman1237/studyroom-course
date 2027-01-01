"""The question bank (F110, D-084): the client's master SQL, stored as given beside our own papers.

Nothing here is a paper a student takes for marks: those are `question_set` releases, imported from the publications
site. A row says where it came from and whether it can be shown (`problems` empty); it is written only by the importer
(Rule A1)."""

from datetime import datetime
from typing import Any

from sqlalchemy import CHAR, Boolean, CheckConstraint, ForeignKey, Index, Integer, Text, func, text
from sqlalchemy.dialects.postgresql import ARRAY, JSONB
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base
from app.core.model_types import CHOICE_SQL

SOURCE_SQL = "('campus365', 'web')"


class BankExam(Base):
    """One paper as the file lists it: often only some of its questions, its time and marking unknown or unreliable."""

    __tablename__ = "bank_exam"
    __table_args__ = (
        CheckConstraint(f"source IN {SOURCE_SQL}", name="source_known"),
        Index(None, "university", "unit"),
    )

    id: Mapped[str] = mapped_column(Text, primary_key=True)
    university: Mapped[str] = mapped_column(Text)
    unit: Mapped[str] = mapped_column(Text)
    session: Mapped[str] = mapped_column(Text)
    year: Mapped[int | None] = mapped_column(Integer)
    exam_type: Mapped[str] = mapped_column(Text)
    set_label: Mapped[str | None] = mapped_column(Text)
    language: Mapped[str | None] = mapped_column(Text)
    question_count: Mapped[int | None] = mapped_column(Integer)
    duration_min: Mapped[int | None] = mapped_column(Integer)
    qa_status: Mapped[str | None] = mapped_column(Text)
    source: Mapped[str] = mapped_column(Text)
    source_ref: Mapped[str | None] = mapped_column(Text)
    # the file's whole row, so nothing it says is lost
    raw: Mapped[dict[str, Any]] = mapped_column(JSONB)


class BankQuestion(Base):
    __tablename__ = "bank_question"
    __table_args__ = (
        CheckConstraint(f"source IN {SOURCE_SQL}", name="source_known"),
        CheckConstraint(f"answer IS NULL OR answer IN {CHOICE_SQL}", name="answer_is_choice_or_null"),
        CheckConstraint("answer IS NULL OR jsonb_exists(options, answer::text)", name="answer_is_an_option"),
        CheckConstraint(
            "accepted IS NULL OR (answer = ANY(accepted) AND cardinality(accepted) >= 2)",
            name="accepted_lists_the_answer",
        ),
        CheckConstraint("content IS NOT NULL OR cardinality(problems) > 0", name="ready_has_content"),
        # what can be shown always has a key
        CheckConstraint("answer IS NOT NULL OR cardinality(problems) > 0", name="no_answer_is_a_problem"),
        CheckConstraint("source = 'campus365' OR NOT verified", name="web_is_not_verified"),
        CheckConstraint("times_asked >= 0", name="times_asked_non_negative"),
        Index(None, "subject_id", "chapter"),
    )

    id: Mapped[str] = mapped_column(Text, primary_key=True)
    # 'campus365' when at least one of Campus365's own papers has it, else 'web': its answer is not verified
    source: Mapped[str] = mapped_column(Text)
    subject_id: Mapped[str] = mapped_column(Text)
    subject_code: Mapped[str] = mapped_column(Text)
    # null: the file has not sorted it into a chapter ("… General")
    chapter: Mapped[str | None] = mapped_column(Text)
    language: Mapped[str] = mapped_column(Text)
    stem: Mapped[str] = mapped_column(Text)
    # the stem with its maths as HTML/MathML, where the file has it
    stem_html: Mapped[str | None] = mapped_column(Text)
    options: Mapped[dict[str, Any]] = mapped_column(JSONB)
    answer: Mapped[str | None] = mapped_column(CHAR(1))
    # Campus365's own publication gives this key; else the student is told it is not verified
    verified: Mapped[bool] = mapped_column(Boolean)
    # the key and its state exactly as the file has them, right or wrong
    key_raw: Mapped[str | None] = mapped_column(Text)
    verification: Mapped[str] = mapped_column(Text)
    explanation: Mapped[str | None] = mapped_column(Text)
    # why it is never shown (app/importer/bank.py); empty: ready
    problems: Mapped[list[str]] = mapped_column(ARRAY(Text))
    # one of our papers' current releases has the same question (stem and options)
    in_papers: Mapped[bool] = mapped_column(Boolean)
    # every right option when its paper accepts several, `answer` among them (as `question.accepted`, F104)
    accepted: Mapped[list[str] | None] = mapped_column(ARRAY(Text))
    # the original paper its key, options and text were taken from (app/importer/originals.py); null: the file's own
    restored_from: Mapped[str | None] = mapped_column(Text)
    # in how many different tests it came (app/domain/sittings.py); 0: no test is known for sure
    times_asked: Mapped[int] = mapped_column(Integer, server_default=text("1"))
    # what the app draws: {stem, options, passage, explanation} as rich fields; null when it can't be drawn
    content: Mapped[dict[str, Any] | None] = mapped_column(JSONB)
    # the file's whole row, with its cross-checks and the names of its pictures: nothing it says is lost
    raw: Mapped[dict[str, Any]] = mapped_column(JSONB)
    imported_at: Mapped[datetime] = mapped_column(server_default=func.now())


class BankAppearance(Base):
    """Where a question was asked. The same question in several papers has several rows."""

    __tablename__ = "bank_appearance"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=False)
    question_id: Mapped[str] = mapped_column(ForeignKey("bank_question.id", ondelete="CASCADE"), index=True)
    exam_id: Mapped[str] = mapped_column(ForeignKey("bank_exam.id", ondelete="CASCADE"), index=True)
    question_no: Mapped[int | None] = mapped_column(Integer)
    language: Mapped[str | None] = mapped_column(Text)
    # false: that test had another question with the same stem (app/importer/same_question.py), so it is not shown there
    same_question: Mapped[bool] = mapped_column(Boolean, server_default=text("true"))
    # false: not shown as a tag nor counted: another question, or the same test under a second name (F120)
    tagged: Mapped[bool] = mapped_column(Boolean, server_default=text("true"))
    # the file's whole row, so nothing it says is lost
    raw: Mapped[dict[str, Any]] = mapped_column(JSONB)


class BankWritten(Base):
    """A written (not multiple-choice) question; the file has almost no answers for them."""

    __tablename__ = "bank_written"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=False)
    exam_id: Mapped[str] = mapped_column(ForeignKey("bank_exam.id", ondelete="CASCADE"), index=True)
    question_no: Mapped[int | None] = mapped_column(Integer)
    subject: Mapped[str | None] = mapped_column(Text)
    text: Mapped[str] = mapped_column(Text)
    answer: Mapped[str | None] = mapped_column(Text)
    # the file's whole row, so nothing it says is lost
    raw: Mapped[dict[str, Any]] = mapped_column(JSONB)
