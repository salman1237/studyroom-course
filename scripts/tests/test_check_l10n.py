"""The translation checker reads the arguments of a message, not the words of its plural branches."""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from check_l10n import placeholders  # noqa: E402


class PlaceholdersTest(unittest.TestCase):
    def test_plain_arguments(self) -> None:
        self.assertEqual(placeholders("{mark} out of {total}"), {"mark", "total"})

    def test_a_plural_branch_is_words_not_an_argument(self) -> None:
        self.assertEqual(placeholders("{count, plural, one{day} other{days}}"), {"count"})
        self.assertEqual(placeholders("{count, plural, other{দিন}}"), {"count"})

    def test_arguments_inside_branches_count(self) -> None:
        text = "{day}: {count, plural, =0{none} one{{count} of {total}} other{{count} left}} {end}"
        self.assertEqual(placeholders(text), {"day", "count", "total", "end"})

    def test_a_missing_argument_is_still_seen(self) -> None:
        self.assertNotEqual(placeholders("{count, plural, other{{count} {name}}}"), placeholders("{count, plural, other{{count}}}"))


if __name__ == "__main__":
    unittest.main()
