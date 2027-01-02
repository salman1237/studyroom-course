"""The university admission guide's content (FR-21, F074): one document per university, as stored in
`content/universities/<ID>.json`, in the `guide_university` table and in the API's responses.

Every fact sits in a section that names its sources (`sources`: ids into the document's `sources` list, each with a URL
and the date it was checked, Q-36). A fact nobody could source is left out (the key is absent; the files never hold
null), never guessed; the app then says "not yet collected". Text a student reads is `{en, bn}`. Costs are whole
taka, approximate, dated by their source."""

from datetime import UTC, date, datetime, timedelta
from typing import Literal, Self

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, model_validator

Ownership = Literal["public", "private"]
Category = Literal["general", "science_technology", "engineering", "agricultural", "medical", "specialized"]
Division = Literal["Barishal", "Chattogram", "Dhaka", "Khulna", "Mymensingh", "Rajshahi", "Rangpur", "Sylhet"]
# How the university admits first-year students: its own test, or one of the shared (cluster) tests.
AdmissionTest = Literal["own", "gst", "agricultural", "engineering", "medical", "none"]
TravelMode = Literal["bus", "train", "launch", "air", "metro", "local"]  # local: rickshaw, van, CNG, city bus

SOURCE_ID = r"^[a-z0-9][a-z0-9_-]{0,31}$"


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)


class Text(_Strict):
    en: str = Field(min_length=1, pattern=r"\S")
    bn: str = Field(min_length=1, pattern=r"\S")


class Source(_Strict):
    id: str = Field(pattern=SOURCE_ID)
    title: str = Field(min_length=1, description="The page or document, e.g. the circular's title")
    url: HttpUrl
    checked: date = Field(description="When the fact was last checked against this source")

    @model_validator(mode="after")
    def _not_in_future(self) -> Self:
        # a day of slack: a file written in Dhaka (UTC+6) just after midnight
        if self.checked > datetime.now(UTC).date() + timedelta(days=1):
            raise ValueError(f"source {self.id}: checked {self.checked} is in the future")
        return self


class _Sourced(_Strict):
    sources: list[str] = Field(min_length=1, description="Ids of the document's sources this section comes from")


class Helpline(_Strict):
    label: Text
    phone: str | None = Field(default=None, pattern=r"^\+?[0-9 ()-]{5,24}$")
    email: str | None = Field(default=None, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")

    @model_validator(mode="after")
    def _reachable(self) -> Self:
        if self.phone is None and self.email is None:
            raise ValueError("a helpline needs a phone or an email")
        return self


class Profile(_Sourced):
    ownership: Ownership
    category: Category
    admission_test: AdmissionTest | None = Field(default=None, description="Absent when no source says which test")
    established: int | None = Field(default=None, ge=1800, le=2100)
    website: HttpUrl | None = None
    wikipedia: HttpUrl | None = None
    helplines: list[Helpline] = Field(default_factory=list)


class Location(_Sourced):
    division: Division
    district: str = Field(min_length=1)
    address: Text
    lat: float = Field(ge=20.5, le=26.7, description="Inside Bangladesh")
    lng: float = Field(ge=88.0, le=92.7)


class Unit(_Sourced):
    """One admission unit (or the whole test, for a university with one) in one session."""

    id: str = Field(pattern=r"^[A-Za-z0-9-]{1,16}$", examples=["A"])
    name: Text
    session: str = Field(pattern=r"^20[0-9]{2}-[0-9]{2}$", examples=["2026-27"])
    seats: int | None = Field(default=None, ge=1)
    application_fee_bdt: int | None = Field(default=None, ge=0)
    application_opens: date | None = None
    application_closes: date | None = None
    exam_date: date | None = None
    exam_note: Text | None = None
    eligibility: Text | None = None
    circular_url: HttpUrl | None = None

    @model_validator(mode="after")
    def _window(self) -> Self:
        if self.application_opens and self.application_closes and self.application_opens > self.application_closes:
            raise ValueError(f"unit {self.id}: application_opens is after application_closes")
        if self.application_closes and self.exam_date and self.exam_date < self.application_closes:
            raise ValueError(f"unit {self.id}: exam_date is before application_closes")
        return self


class Campus(_Sourced):
    """What the place is like, in a few words (F126)."""

    intro: Text | None = Field(default=None, description="What the university is, without claims nobody can check")
    facilities: Text | None = None
    directions: Text | None = Field(default=None, description="How to get there, as one text")

    @model_validator(mode="after")
    def _some_fact(self) -> Self:
        if self.intro is None and self.facilities is None and self.directions is None:
            raise ValueError("campus needs an intro, facilities or directions (leave the section out otherwise)")
        return self


class Halls(_Sourced):
    count: int | None = Field(default=None, ge=0)
    capacity: int | None = Field(default=None, ge=0, description="Students the halls hold")
    note: Text | None = None

    @model_validator(mode="after")
    def _some_fact(self) -> Self:
        if self.count is None and self.capacity is None and self.note is None:
            raise ValueError("halls needs a count, a capacity or a note (leave the section out otherwise)")
        return self


class Departments(_Sourced):
    items: list[Text] = Field(min_length=1)


class Ranking(_Sourced):
    name: str = Field(min_length=1, examples=["QS World University Rankings"])
    year: int = Field(ge=2000, le=2100)
    rank: str = Field(min_length=1, examples=["554", "801-1000"])


class Route(_Sourced):
    mode: TravelMode
    origin: Text = Field(description="Where the trip starts, e.g. Dhaka (Gabtoli)")
    description: Text
    cost_bdt_min: int | None = Field(default=None, ge=0)
    cost_bdt_max: int | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def _costs(self) -> Self:
        if self.cost_bdt_min is not None and self.cost_bdt_max is not None and self.cost_bdt_min > self.cost_bdt_max:
            raise ValueError("cost_bdt_min is above cost_bdt_max")
        return self


class Living(_Sourced):
    monthly_bdt_min: int | None = Field(default=None, ge=0)
    monthly_bdt_max: int | None = Field(default=None, ge=0)
    note: Text

    @model_validator(mode="after")
    def _costs(self) -> Self:
        low, high = self.monthly_bdt_min, self.monthly_bdt_max
        if low is not None and high is not None and low > high:
            raise ValueError("monthly_bdt_min is above monthly_bdt_max")
        return self


class University(_Strict):
    id: str = Field(pattern=r"^[A-Z][A-Z0-9-]{1,15}$", examples=["DU"], description="Its code, as in course ids")
    name: Text
    short_name: Text | None = Field(default=None, description="Absent when no source gives an abbreviation")
    profile: Profile
    location: Location | None = None
    campus: Campus | None = None
    units: list[Unit] = Field(default_factory=list)
    halls: Halls | None = None
    departments: Departments | None = None
    rankings: list[Ranking] = Field(default_factory=list)
    transport: list[Route] = Field(default_factory=list)
    living: Living | None = None
    sources: list[Source] = Field(min_length=1)

    @model_validator(mode="after")
    def _references(self) -> Self:
        ids = [s.id for s in self.sources]
        duplicates = sorted({i for i in ids if ids.count(i) > 1})
        if duplicates:
            raise ValueError(f"source ids used twice: {', '.join(duplicates)}")
        units = [u.id for u in self.units]
        if len(units) != len(set(units)):
            raise ValueError("unit ids must be unique")
        known = set(ids)
        sections: list[_Sourced | None] = [self.profile, self.location, self.campus, self.halls]
        sections += [self.departments, self.living]
        sections += [*self.units, *self.rankings, *self.transport]
        cited = {ref for section in sections if section is not None for ref in section.sources}
        unknown = sorted(cited - known)
        if unknown:
            raise ValueError(f"unknown source ids: {', '.join(unknown)}")
        unused = sorted(known - cited)
        if unused:
            raise ValueError(f"sources nobody cites: {', '.join(unused)}")
        return self
