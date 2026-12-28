"""F010: subjects.json maps every subject string in the fixtures; unknown strings fail with ERROR/WHY/FIX."""

import json
import re
import unicodedata
from pathlib import Path

import pytest

from app.importer.paths import content_dir
from app.importer.subjects import SubjectMap, SubjectMapError, UnknownSubjectError, lookup_key

FIXTURES = content_dir() / "fixtures" / "publications"
SUBJECT_FIELD = re.compile(r'"subject"\s*:\s*("(?:[^"\\]|\\.)*")')


@pytest.fixture(scope="module")
def subjects() -> SubjectMap:
    return SubjectMap.load()


def catalogue_subject_strings() -> set[str]:
    data = json.loads((FIXTURES / "dashboard_data.sample.json").read_text(encoding="utf-8"))
    found: set[str] = set()
    for note in data["notes"]:
        raw = note.get("subjects_json")
        if raw:
            found.update(json.loads(raw))
    return found


def exam_subject_strings(path: Path) -> set[str]:
    return {json.loads(m.group(1)) for m in SUBJECT_FIELD.finditer(path.read_text(encoding="utf-8"))}


def test_every_catalogue_subject_maps(subjects: SubjectMap) -> None:
    strings = catalogue_subject_strings()
    assert len(strings) >= 10
    for raw in strings:
        assert subjects.subject_id(raw) in subjects.ids, raw


@pytest.mark.parametrize(
    "fixture",
    [
        "DU_A_2025-26_EN.offline.html",
        "DU_B_2025-26.offline.html",
        "JU_C_2021-22_S1.offline.html",  # F101: "General Knowledge - History (ইতিহাস)"
        "JU_C_2022-23_S1.offline.html",  # F101: "General Knowledge - Bangabandhu Institute of …"
        "JU_C_2016-17_S1.offline.html",  # F101: "- History", "- Drama, Film and Music", "- Fine Arts", "- Science"
        "JU_C_2023-24_S1.offline.html",  # F101: "- Media"
        "JU_C_2015-16_S1.offline.html",  # F101: "- Bangladesh Affairs", "- International Affairs"
        "DU_A_2016-17.offline.html",  # F101: "ইংরেজি (English)"
        "JU_B_2016-17_S1.offline.html",  # F101: "Economics"
    ],
)
def test_every_exam_question_subject_maps(subjects: SubjectMap, fixture: str) -> None:
    strings = exam_subject_strings(FIXTURES / fixture)
    assert strings
    for raw in strings:
        subjects.subject_id(raw, context=fixture)


def test_question_subjects_of_du_a_en_fixture(subjects: SubjectMap) -> None:
    ids = {subjects.subject_id(s) for s in exam_subject_strings(FIXTURES / "DU_A_2025-26_EN.offline.html")}
    assert ids == {"physics", "chemistry", "math", "biology", "bangla", "english"}


def test_bangla_in_either_unicode_form_maps_to_the_same_subject(subjects: SubjectMap) -> None:
    precomposed = "রসা\u09dfন (Chemistry)"  # য় as one code point, as in the DU_A_2025-26_EN exam page
    decomposed = "রসা\u09af\u09bcন (Chemistry)"  # য + ় , as in the catalogue
    assert precomposed != decomposed
    assert subjects.subject_id(precomposed) == subjects.subject_id(decomposed) == "chemistry"


def test_question_and_catalogue_spellings_of_maths_agree(subjects: SubjectMap) -> None:
    assert subjects.subject_id("উচ্চতর গণিত (Higher Mathematics)") == "math"
    assert subjects.subject_id("উচ্চতর গণিত (Mathematics)") == "math"
    assert subjects.subject_id("Higher Mathematics") == "math"


def test_lookup_ignores_outer_and_repeated_spaces(subjects: SubjectMap) -> None:
    assert subjects.subject_id("  Physics  ") == "physics"
    assert subjects.subject_id("General   Knowledge") == "gk"


def test_lookup_ignores_case(subjects: SubjectMap) -> None:
    assert subjects.subject_id("PHYSICS") == "physics"
    assert subjects.subject_id("english (general)") == "english_general"


def test_subject_ids_are_not_aliases(subjects: SubjectMap) -> None:
    with pytest.raises(UnknownSubjectError):
        subjects.subject_id("english_general")


def test_unknown_subject_fails_with_error_why_fix(subjects: SubjectMap) -> None:
    with pytest.raises(UnknownSubjectError) as excinfo:
        subjects.subject_id("Astrology", context="DU_X_2030-31 q7")
    message = str(excinfo.value)
    assert message.startswith("ERROR  ")
    assert "\nWHY    " in message
    assert "\nFIX    " in message
    assert "'Astrology'" in message
    assert "DU_X_2030-31 q7" in message
    assert "content/catalog/subjects.json" in message
    assert excinfo.value.raw == "Astrology"


def test_unknown_bangla_subject_shows_code_points_and_the_nfc_form_to_paste(subjects: SubjectMap) -> None:
    raw = "জ্যোতিষশা\u09dfন"  # not a real subject; contains U+09DF
    with pytest.raises(UnknownSubjectError) as excinfo:
        subjects.subject_id(raw)
    message = str(excinfo.value)
    assert "U+09DF" in message
    assert unicodedata.normalize("NFC", raw) in message
    assert unicodedata.is_normalized("NFC", unicodedata.normalize("NFC", raw))


def test_labels_and_ids(subjects: SubjectMap) -> None:
    for subject_id in subjects.ids:
        assert re.fullmatch(r"[a-z][a-z0-9_]*", subject_id), subject_id
        subject = subjects.get(subject_id)
        assert subject.en.strip()
        assert subject.bn.strip()
        assert unicodedata.is_normalized("NFC", subject.bn)


def test_aliases_in_the_file_are_nfc() -> None:
    data = json.loads((content_dir() / "catalog" / "subjects.json").read_text(encoding="utf-8"))
    for subject_id, entry in data["subjects"].items():
        for alias in entry["aliases"]:
            assert unicodedata.is_normalized("NFC", alias), (
                f"{subject_id}: alias {alias!r} is not NFC; store {unicodedata.normalize('NFC', alias)!r} instead"
            )


def test_an_alias_claimed_by_two_subjects_is_rejected(tmp_path: Path) -> None:
    path = tmp_path / "subjects.json"
    path.write_text(
        json.dumps(
            {
                "subjects": {
                    "physics": {"en": "Physics", "bn": "পদার্থবিজ্ঞান", "aliases": ["Physics"]},
                    "science": {"en": "Science", "bn": "বিজ্ঞান", "aliases": ["physics "]},
                }
            }
        ),
        encoding="utf-8",
    )
    with pytest.raises(SubjectMapError, match="physics"):
        SubjectMap.load(path)


def test_nfc_decomposes_the_precomposed_ya() -> None:
    # U+09DF is a composition exclusion: NFC turns it into U+09AF U+09BC, the form the catalogue uses.
    assert lookup_key("\u09df") == "\u09af\u09bc"


def test_joiners_are_kept_in_lookup_keys() -> None:
    # ZWJ/ZWNJ change Bangla rendering; whitespace collapsing must not drop them.
    assert lookup_key("র\u200dয") != lookup_key("রয")


@pytest.mark.parametrize(
    ("content", "problem"),
    [
        ("{not json", "cannot read it"),
        ('{"other": {}}', 'missing the "subjects" object'),
        ('{"subjects": {"physics": {"en": "Physics", "aliases": []}}}', '"en" and "bn"'),
        ('{"subjects": {"physics": {"en": "Physics", "bn": "পদার্থ", "aliases": "Physics"}}}', '"aliases" list'),
    ],
)
def test_invalid_subjects_file_fails_with_error_why_fix(tmp_path: Path, content: str, problem: str) -> None:
    path = tmp_path / "subjects.json"
    path.write_text(content, encoding="utf-8")
    with pytest.raises(SubjectMapError) as excinfo:
        SubjectMap.load(path)
    message = str(excinfo.value)
    assert message.startswith("ERROR  ")
    assert problem in message
    assert "\nWHY    " in message
    assert "\nFIX    " in message


def test_missing_subjects_file_fails_with_error_why_fix(tmp_path: Path) -> None:
    with pytest.raises(SubjectMapError, match="cannot read it"):
        SubjectMap.load(tmp_path / "absent.json")


@pytest.mark.parametrize(
    "raw",
    [
        "General Knowledge - History (ইতিহাস)",
        "General Knowledge - Bangabandhu Institute of Comparative Literature and Culture",
    ],
)
def test_ju_c_general_knowledge_topics_map_to_general_knowledge(subjects: SubjectMap, raw: str) -> None:
    # F101 (D-083): the JU C papers name a General Knowledge topic after the dash; the subject is General Knowledge
    assert subjects.subject_id(raw) == "gk"


@pytest.mark.parametrize(
    ("raw", "subject_id"),
    [
        ("General Knowledge - Philosophy (দর্শন)", "gk"),
        ("General Knowledge - Media", "gk"),
        ("General Knowledge - Science", "general_science"),  # the human's answer (D-083): everyday science
        ("General Knowledge - Bangladesh Affairs", "gk_bangladesh"),
        ("General Knowledge - International Affairs", "gk_international"),
        ("ইংরেজি (English)", "english"),
        ("Economics", "economics"),
    ],
)
def test_names_from_the_refused_papers_map(subjects: SubjectMap, raw: str, subject_id: str) -> None:
    assert subjects.subject_id(raw) == subject_id
