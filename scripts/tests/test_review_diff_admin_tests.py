"""scripts/review_diff.py: the admin console's Vitest files (`*.test.ts(x)`, F081) count as tests."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import review_diff  # noqa: E402


def findings(path: str, added: list[str], removed: list[str] | None = None) -> list[str]:
    files = {path: {"added": list(enumerate(added, 1)), "removed": list(enumerate(removed or [], 1))}}
    return [f.what for f in review_diff.review(files, [], [])]


class AdminTests(unittest.TestCase):
    def test_a_fake_password_in_a_console_test_is_allowed(self) -> None:
        for path in ("apps/admin/src/auth/signin.test.tsx", "apps/admin/src/api/client.test.ts"):
            line = 'await fill("test@example.com", "test-password"); const t = { token: "test-token" };'
            self.assertFalse(any("possible secret" in m for m in findings(path, [line])), path)

    def test_the_same_line_in_console_code_is_an_error(self) -> None:
        msgs = findings("apps/admin/src/auth/AuthContext.tsx", ['const x = { password: "hunter22" };'])
        self.assertTrue(any("possible secret" in m for m in msgs), msgs)

    def test_a_skipped_or_focused_console_test_is_an_error(self) -> None:
        dot = "."  # built at runtime, so this file holds no skipped test for review_diff to flag
        for line in (f'it{dot}skip("signs in", () => {{}});', f'describe{dot}only("x", () => {{}});',
                     f'test{dot}todo("later");', 'x' + 'it("x", () => {});', 'f' + 'describe("x", () => {});'):
            msgs = findings("apps/admin/src/auth/signin.test.tsx", [line])
            self.assertTrue(any("skipped/focused" in m for m in msgs), line)

    def test_a_removed_console_test_case_is_an_error(self) -> None:
        msgs = findings("apps/admin/src/auth/signin.test.tsx", [], ['  it("an admin signs in", async () => {'])
        self.assertTrue(any("test case(s) removed" in m for m in msgs), msgs)


if __name__ == "__main__":
    unittest.main()
