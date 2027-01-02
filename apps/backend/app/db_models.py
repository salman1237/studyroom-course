"""Imports every ORM model so `Base.metadata` is complete (Alembic autogenerate, migration tests)."""

from app.core.db import Base
from app.importer.models import ImportRun
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.bank.models import BankAppearance, BankExam, BankQuestion, BankWritten
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from app.modules.courses.models import Course, University
from app.modules.learners.models import AccountDeletionRequest, Learner, LearnerDeletion
from app.modules.preferences.models import LearnerPreferences
from app.modules.ranked.models import RankedAttempt
from app.modules.reports.models import QuestionReport
from app.modules.universities.models import GuideChange, GuideUniversity
from app.modules.xp.models import BankPractice, BankPracticeAnswer, XpEvent

__all__ = [
    "AccountDeletionRequest",
    "Attempt",
    "AttemptAnswer",
    "AttemptCorrection",
    "BankAppearance",
    "BankExam",
    "BankPractice",
    "BankPracticeAnswer",
    "BankQuestion",
    "BankWritten",
    "Base",
    "Course",
    "GuideChange",
    "GuideUniversity",
    "ImportRun",
    "Learner",
    "LearnerDeletion",
    "LearnerPreferences",
    "Question",
    "QuestionReport",
    "QuestionSet",
    "QuestionSetRelease",
    "RankedAttempt",
    "University",
    "XpEvent",
]
