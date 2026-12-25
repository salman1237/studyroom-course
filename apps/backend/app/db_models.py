"""Imports every ORM model so `Base.metadata` is complete (Alembic autogenerate, migration tests)."""

from app.core.db import Base
from app.importer.models import ImportRun
from app.modules.attempts.models import Attempt, AttemptAnswer
from app.modules.content.models import Question, QuestionSet, QuestionSetRelease
from app.modules.corrections.models import AttemptCorrection
from app.modules.courses.models import Course, University
from app.modules.learners.models import Learner, LearnerDeletion
from app.modules.ranked.models import RankedAttempt
from app.modules.reports.models import QuestionReport
from app.modules.universities.models import GuideChange, GuideUniversity

__all__ = [
    "Attempt",
    "AttemptAnswer",
    "AttemptCorrection",
    "Base",
    "Course",
    "GuideChange",
    "GuideUniversity",
    "ImportRun",
    "Learner",
    "LearnerDeletion",
    "Question",
    "QuestionReport",
    "QuestionSet",
    "QuestionSetRelease",
    "RankedAttempt",
    "University",
]
