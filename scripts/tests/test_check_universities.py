"""scripts/check_universities.py: coverage and sourcing rules for content/universities/ (F075)."""

import copy
import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import check_universities as cu  # noqa: E402

TODAY = date(2026, 12, 25)


def public(uid: str, test: str | None = None) -> dict:
    profile = {"ownership": "public", "category": "general", "sources": ["s"]}
    if test:
        profile["admission_test"] = test
    return {
        "id": uid,
        "name": {"en": f"{uid} University", "bn": "বিশ্ববিদ্যালয়"},
        "profile": profile,
        "sources": [{"id": "s", "title": "t", "url": "https://en.wikipedia.org/wiki/X", "checked": "2026-12-25"}],
    }


def complete() -> dict[str, dict]:
    docs = {uid: public(uid, cu.EXPECTED_TEST.get(uid)) for uid in cu.PUBLIC}
    for i in range(cu.MIN_PRIVATE):
        d = public(f"P-X{i}")
        d["profile"]["ownership"] = "private"
        docs[f"P-X{i}"] = d
    return docs


class CheckUniversities(unittest.TestCase):
    def test_a_complete_guide_passes(self) -> None:
        errors, warnings = cu.check(complete(), TODAY)
        self.assertEqual(errors, [])
        self.assertEqual(warnings, [])

    def test_a_missing_public_university_is_an_error(self) -> None:
        docs = complete()
        del docs["BUET"]
        errors, _ = cu.check(docs, TODAY)
        self.assertIn("BUET.json: missing (every public university is in the guide)", errors)

    def test_ownership_must_match_the_coverage_list(self) -> None:
        docs = complete()
        docs["DU"]["profile"]["ownership"] = "private"
        docs["P-X0"]["profile"]["ownership"] = "public"
        errors, _ = cu.check(docs, TODAY)
        self.assertIn("DU.json: ownership is 'private', expected 'public'", errors)
        self.assertIn("P-X0.json: a public university not in the coverage list (add it to PUBLIC)", errors)

    def test_the_main_tests_need_the_expected_admission_test(self) -> None:
        docs = complete()
        docs["IU"]["profile"]["admission_test"] = "own"
        del docs["BAU"]["profile"]["admission_test"]
        errors, _ = cu.check(docs, TODAY)
        self.assertIn("IU.json: admission_test is 'own', expected 'gst'", errors)
        self.assertIn("BAU.json: admission_test is None, expected 'agricultural'", errors)

    def test_a_third_party_portal_is_never_a_source(self) -> None:
        docs = complete()
        docs["RU"]["sources"][0]["url"] = "https://admission.talukdaracademy.com.bd/ru"
        errors, _ = cu.check(docs, TODAY)
        self.assertIn("RU.json: source 's' is a third-party admission portal (admission.talukdaracademy.com.bd)", errors)

    def test_too_few_private_universities_is_an_error(self) -> None:
        docs = complete()
        del docs["P-X0"]
        errors, _ = cu.check(docs, TODAY)
        self.assertIn(f"only {cu.MIN_PRIVATE - 1} private universities (expected at least {cu.MIN_PRIVATE})", errors)

    def test_stale_sources_and_missing_bangla_names_are_warnings(self) -> None:
        docs = complete()
        docs["CU"]["sources"][0]["checked"] = "2025-01-01"
        docs["JU"]["name"]["bn"] = docs["JU"]["name"]["en"]
        errors, warnings = cu.check(docs, TODAY)
        self.assertEqual(errors, [])
        self.assertIn("CU.json: source 's' last checked 723 days ago", warnings)
        self.assertIn("JU.json: no Bangla name collected yet (shows the English name)", warnings)

    def test_untranslated_short_names_and_shorter_bangla_addresses_are_warnings(self) -> None:
        docs = complete()
        docs["RU"]["short_name"] = {"en": "RU", "bn": "RU"}
        docs["KU"]["short_name"] = {"en": "KU", "bn": "খুবি"}
        docs["CU"]["location"] = {"address": {"en": "Hathazari, Chattogram", "bn": "চট্টগ্রাম"}}
        docs["JU"]["location"] = {"address": {"en": "Savar, Dhaka", "bn": "সাভার, ঢাকা"}}
        errors, warnings = cu.check(docs, TODAY)
        self.assertEqual(errors, [])
        self.assertEqual(
            sorted(warnings),
            [
                "CU.json: the Bangla address gives less detail than the English one",
                "RU.json: no Bangla short name collected yet (shows the English one)",
            ],
        )

    def test_main_reads_a_directory_and_sets_the_exit_code(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            for uid, doc in complete().items():
                (Path(tmp) / f"{uid}.json").write_text(json.dumps(doc), encoding="utf-8")
            self.assertEqual(cu.main(["--no-schema", "--dir", tmp]), 0)
            (Path(tmp) / "P-EXTRA.json").write_text("{not json", encoding="utf-8")
            self.assertEqual(cu.main(["--no-schema", "--dir", tmp]), 1, "an unreadable file is an error")
            (Path(tmp) / "P-EXTRA.json").unlink()
            self.assertEqual(cu.main(["--no-schema", "--dir", tmp]), 0)
            (Path(tmp) / "DU.json").unlink()
            self.assertEqual(cu.main(["--no-schema", "--dir", tmp]), 1)

    def test_the_committed_guide_passes(self) -> None:
        docs, errors = cu.load(cu.GUIDE)
        self.assertEqual(errors, [])
        self.assertEqual(cu.check(docs, TODAY)[0], [])

    def test_check_does_not_change_the_documents(self) -> None:
        docs = complete()
        before = copy.deepcopy(docs)
        cu.check(docs, TODAY)
        self.assertEqual(docs, before)


if __name__ == "__main__":
    unittest.main()
