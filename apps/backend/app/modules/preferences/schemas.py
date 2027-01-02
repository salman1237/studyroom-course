from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints

# As the app names them (its Preference enum). A list, so nothing else is ever stored with an account.
Key = Literal["targetCourseId", "savedPapers", "language", "theme", "sheetColor", "reminderFrequency", "reminderTime"]
Value = Annotated[str, StringConstraints(min_length=1, max_length=20_000, pattern=r"^[^\x00]*$")]


class Preferences(BaseModel):
    saved: bool = Field(description="Whether this student ever saved a choice: if not, the phone's own stay")
    choices: dict[Key, Value] = Field(description="As the app stores them; one at its default is not here")


class PreferenceChanges(BaseModel):
    """Only what the student changed. The others stay as they are."""

    model_config = ConfigDict(extra="forbid")
    choices: dict[Key, Value | None] = Field(min_length=1, description="null: back to the default")
