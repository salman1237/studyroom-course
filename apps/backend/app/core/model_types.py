"""Shared column helpers for ORM models (conventions: docs/Data_Model.md §1)."""

from datetime import datetime
from decimal import Decimal
from typing import Annotated

from sqlalchemy import Numeric, func
from sqlalchemy.orm import mapped_column

CreatedAt = Annotated[datetime, mapped_column(server_default=func.now())]
UpdatedAt = Annotated[datetime, mapped_column(server_default=func.now(), onupdate=func.now())]
NegativeMarking = Annotated[Decimal, mapped_column(Numeric(4, 2))]

CHOICE_SQL = "('A', 'B', 'C', 'D', 'E')"  # E only on a five-option question (F105; question.option_count)
