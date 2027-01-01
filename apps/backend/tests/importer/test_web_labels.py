"""F120: a web list's label is no proof of the test. Campus365's own papers and the page a question came from are."""

import json
from urllib.parse import quote

from app.domain.sittings import Sitting
from app.importer.paths import bank_same_tests_file
from app.importer.web_labels import from_another_paper, of_another_unit

SITE = "https://site.test/"
JU_A, JU_D = Sitting("JU", "A", "2019-20"), Sitting("JU", "D", "2019-20")


def test_a_whole_paper_other_than_the_lists_own() -> None:
    own = SITE + quote("বিজ্ঞান-ইউনিট") + "/all/mcq-questions"
    assert not from_another_paper(SITE + "বিজ্ঞান-ইউনিট/all/mcq-questions?page=2", own)  # written another way
    assert from_another_paper(SITE + "medical/all/mcq-questions", own)
    # parts of one paper, by subject, are what most lists are made of; and Campus365's own files
    assert not from_another_paper(SITE + "ju/physics/mcq", SITE + "ju/biology/mcq")
    assert not from_another_paper("zip:JU/A/questions.json", own)
    assert not from_another_paper("", own)


def test_a_question_of_another_units_own_paper() -> None:
    own = {JU_A: {f"a{i}" for i in range(40)}, JU_D: {"d1", "a1"}}
    assert of_another_unit("d1", JU_A, own)
    assert not of_another_unit("a1", JU_A, own)  # both units really asked it
    assert not of_another_unit("x", JU_A, own)  # no paper of ours says otherwise
    assert not of_another_unit("d1", JU_A, {**own, JU_A: {f"a{i}" for i in range(39)}})  # too little of it to say
    assert not of_another_unit("d1", JU_A, {JU_A: own[JU_A], Sitting("JU", "D", "2017-18"): {"d1"}})  # years apart
    assert not of_another_unit("d1", JU_A, {JU_A: own[JU_A], Sitting("RU", "D", "2019-20"): {"d1"}})
    assert of_another_unit("d1", Sitting("JU", "A", "2019-20"), {JU_A: own[JU_A], Sitting("JU", "D", "2019"): {"d1"}})


def test_the_named_pairs_are_two_tests_each() -> None:
    for pair in json.loads(bank_same_tests_file().read_text(encoding="utf-8"))["pairs"]:
        first, second = (Sitting(*name.split(" ")) for name in pair)
        assert first != second
