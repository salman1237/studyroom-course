"""When the label of a list taken from a web site doesn't prove in which test a question came (F120, D-092).

Two faults of the client's file, both found against Campus365's own papers:

- a label that holds several papers: three "Recent" lists were filed under one name each, so questions of Medical and
  Dental 2026-27 stand under NU Science 2025-26. The page a question came from shows it;
- a list that mixes in another unit's questions: a third of the site's "JU A 2019-20" are in Campus365's own JU D
  papers, and in none of its JU A papers."""

from collections.abc import Collection, Mapping
from urllib.parse import unquote

from app.domain.sittings import Sitting, same_season

# A page of this site that is one whole paper; its other pages are parts (subjects) of one.
_WHOLE_PAPER = "/all/mcq-questions"
# So many questions of a test in Campus365's own papers say what it held.
OWN_LEAST = 40


def _page(address: str) -> str:
    return unquote(address).split("?")[0].rstrip("/")


def from_another_paper(source: str, own: str) -> bool:
    """Whether [source], the page a question came from, is a whole paper other than its list's [own] page."""
    page = _page(source)
    return source.startswith("http") and page.endswith(_WHOLE_PAPER) and page != _page(own)


def of_another_unit(question: str, test: Sitting, own: Mapping[Sitting, Collection[str]]) -> bool:
    """[question] stands under [test] on a web list only. False proof: Campus365's own papers of that test are there and
    don't have it, and its own paper of another unit of the same university and season does."""
    if len(own.get(test, ())) < OWN_LEAST or question in own[test]:
        return False
    return any(
        question in questions
        for other, questions in own.items()
        if other.university == test.university and other.unit != test.unit and same_season(other, test)
    )
