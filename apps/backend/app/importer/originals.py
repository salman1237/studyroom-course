"""Campus365's own original papers, to give the bank's questions their own keys and maths back (F113, D-085).

The master SQL was put together from these files and lost things on the way: keys were joined by question number alone,
formulas were reduced to plain characters. The ZIP (`gold_drive_publications_extracted_snapshot.zip`) holds, per paper,
`questions.json` with its `keys.json` (one row per subject and number: the key, its state, the proof) and the offline
exam pages. It is only read, in memory; nothing in it is run or unpacked."""

import json
import re
import zipfile
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Literal

from app.domain.stem_key import stem_key
from app.importer.bank_content import Rich, from_html, from_text
from app.importer.exam_html import extract_exam_json

# A page doesn't say how its key was found; its notes do when none was printed.
_SOLVED = re.compile(r"\bno printed key\b|\bprinted key \(none\)|\bblind[- ]solve|\bnot printed\b", re.IGNORECASE)

State = Literal["verified", "solved", "held"]
_FOLDER = "_extracted_zips/"
_LARGEST = 20_000_000
# `changed`: they corrected the printed key and wrote the proof. `solved`: no key was printed, they worked it out.
_STATES: dict[str, State] = {"verified": "verified", "changed": "verified", "solved": "solved", "held": "held"}


class OriginalsError(ValueError):
    """The ZIP isn't the originals, or a paper in it doesn't add up."""


@dataclass(frozen=True)
class Original:
    """One question as its own paper has it. A None text can't be drawn as written."""

    file: str
    stem: Rich | None
    options: dict[str, Rich | None]
    option_texts: dict[str, str]
    answer: str | None
    accepted: tuple[str, ...]  # every right option when the paper accepts several, else empty
    state: State
    note: str  # what the paper's makers wrote about the key
    passage: Rich | None
    has_passage: bool
    needs_figure: bool


# source file → stem key → the questions with that stem
Originals = dict[str, dict[str, list[Original]]]


def _error(name: str, problem: object) -> OriginalsError:
    return OriginalsError(
        f"ERROR  {name}: {problem}\n"
        "WHY    A key is taken from an original only when the file names it without doubt.\n"
        "FIX    Give gold_drive_publications_extracted_snapshot.zip as downloaded.\n"
    )


def read_originals(path: Path) -> Originals:
    found: Originals = defaultdict(lambda: defaultdict(list))
    try:
        with zipfile.ZipFile(path) as archive:
            for info in archive.infolist():
                name = info.filename
                if info.file_size > _LARGEST:
                    raise _error(name, "larger than any paper")
                if name.startswith(_FOLDER) and name.endswith("/questions.json"):
                    paper = json.loads(archive.read(name))
                    keys = json.loads(archive.read(name.removesuffix("questions.json") + "keys.json"))
                    source = "zip:" + name.removeprefix(_FOLDER)
                    for stem, original in _from_json(source, paper, keys):
                        found[source][stem_key(stem)].append(original)
                elif name.endswith(".html"):
                    for stem, original in _from_page(name, archive.read(name).decode("utf-8")):
                        found[name][stem_key(stem)].append(original)
    except (
        zipfile.BadZipFile, RuntimeError, AttributeError, KeyError, TypeError, UnicodeDecodeError, json.JSONDecodeError,
    ) as exc:  # fmt: skip
        raise _error(path.name, f"{type(exc).__name__}: {exc}") from exc
    if not found:
        raise _error(path.name, "no paper found in it")
    return found


def _from_json(source: str, paper: dict[str, Any], keys: dict[str, Any]) -> list[tuple[str, Original]]:
    rows: dict[tuple[str, int], dict[str, Any]] = {}
    for row in keys["questions"]:
        place = (row["subject"], row["question_number"])
        if place in rows:
            raise _error(source, f"two keys for {place}")
        rows[place] = row
    passages = {p["id"]: p["text"] for p in paper.get("passages") or []}
    out = []
    for q in paper["questions"]:
        row = rows[(q["subject"], q["no"])]
        # the row repeats the start of its question (without its signs): a key that belongs to another one is never used
        if not stem_key(q["stem"]).startswith(stem_key(str(row["question"]))[:20]):
            continue
        answer = row["key"] if row["key"] in q["options"] else None
        state = _STATES.get(row["status"], "held") if answer else "held"
        accepted = tuple(sorted(row.get("accepted_keys") or ()))
        # an id of the paper's list, or the text itself
        passage = passages.get(q["passage"], q["passage"] if len(q["passage"]) > 40 else None) if q["passage"] else None
        texts = {letter: str(text or "") for letter, text in q["options"].items()}
        out.append((
            q["stem"],
            Original(
                file=source, stem=from_text(q["stem"]), options={k: from_text(t) for k, t in texts.items()},
                option_texts=texts, answer=answer, accepted=accepted if len(accepted) > 1 else (), state=state,
                note=str(row.get("proof_or_reason") or ""), passage=from_text(passage) if passage else None,
                has_passage=bool(q["passage"]),
                needs_figure=bool(q.get("figure") or q.get("has_figure_or_formula_image")),
            ),
        ))  # fmt: skip
    return out


def _from_page(name: str, page: str) -> list[tuple[str, Original]]:
    if "const EXAM" not in page:
        return []
    try:
        exam = extract_exam_json(page)
    except ValueError as exc:
        raise _error(name, exc) from exc
    out = []
    for q in exam["questions"]:
        letters = tuple(part.strip() for part in str(q.get("answer") or "").split(","))
        answer = letters[0] if all(letter in q["options"] for letter in letters) else None
        note = str(q.get("explanation") or "")
        known: State = "solved" if _SOLVED.search(note) else "verified"
        svg = q.get("svg") or ""
        out.append((
            q["q_html"],
            Original(
                file=name, stem=from_html(q["q_html"] + svg),
                options={k: from_html(t) for k, t in q["options"].items()},
                option_texts=dict(q["options"]), answer=answer,
                accepted=letters if answer and len(letters) > 1 else (),
                state=known if answer and not q.get("held") and not q.get("bonus_reason") else "held", note=note,
                passage=None, has_passage=False,
                needs_figure=not svg and "figure in the original" in q["q_html"],
            ),
        ))  # fmt: skip
    return out
