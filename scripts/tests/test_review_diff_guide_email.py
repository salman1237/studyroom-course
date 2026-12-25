"""scripts/review_diff.py: an institution's helpline email is allowed in the university guide only (F075)."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import review_diff  # noqa: E402

AT = "@"  # built at runtime, so this file holds no address for review_diff to flag


def findings(path: str, line: str) -> list[str]:
    files = {path: {"added": [(1, line)], "removed": []}}
    return [f.what for f in review_diff.review(files, [], [])]


class GuideEmail(unittest.TestCase):
    def test_a_university_helpline_in_the_guide_is_allowed(self) -> None:
        for email in (f"helpline{AT}eis.du.ac.bd", f"info{AT}buet.ac.bd", f"admission{AT}nstu.edu.bd", f"office{AT}ugc.gov.bd"):
            self.assertEqual(findings("content/universities/DU.json", f'"email": "{email}"'), [], email)

    def test_a_personal_address_in_the_guide_is_still_an_error(self) -> None:
        msgs = findings("content/universities/DU.json", f'"email": "someone{AT}gmail.com"')
        self.assertTrue(any("real-looking email" in m for m in msgs), msgs)

    def test_a_personal_address_on_a_university_domain_is_still_an_error(self) -> None:
        for email in (f"firstname.lastname{AT}du.ac.bd", f"someone{AT}harvard.edu", f"admission.firstname{AT}du.ac.bd"):
            msgs = findings("content/universities/DU.json", f'"email": "{email}"')
            self.assertTrue(any("real-looking email" in m for m in msgs), email)

    def test_only_an_email_field_qualifies(self) -> None:
        msgs = findings("content/universities/DU.json", f'"title": "write to helpline{AT}eis.du.ac.bd"')
        self.assertTrue(any("real-looking email" in m for m in msgs), msgs)

    def test_an_institution_address_elsewhere_is_still_an_error(self) -> None:
        msgs = findings("apps/backend/app/main.py", f'x = "helpline{AT}eis.du.ac.bd"')
        self.assertTrue(any("real-looking email" in m for m in msgs), msgs)


if __name__ == "__main__":
    unittest.main()
