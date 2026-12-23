from pydantic import BaseModel


class Me(BaseModel):
    """The learner as course-service sees them (API_Design §2): only what course-service keeps (Rule B2)."""

    uid: str
    username: str | None
