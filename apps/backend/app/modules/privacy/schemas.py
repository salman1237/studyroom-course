from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, SecretStr


class AccountDeletion(BaseModel):
    model_config = ConfigDict(extra="forbid")

    requested_at: datetime = Field(description="When it was first asked for: asking again keeps the first date")


class AccountDeletionSignIn(BaseModel):
    """The public page's form: the Campus365 sign-in that proves whose account it is. Passed to Campus365 once; never
    stored or logged."""

    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=3, max_length=254)
    password: SecretStr = Field(min_length=1, max_length=200)
