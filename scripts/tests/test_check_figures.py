"""scripts/check_figures.py: every figure in content/figures/ says where it came from and how it was checked (F107)."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import check_figures as cf  # noqa: E402

SVG = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2 2"><line x1="0" y1="0" x2="2" y2="2"/></svg>'
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 16


class CheckFigures(unittest.TestCase):
    def tree(self, entry: dict | None = None, files: dict[str, bytes] | None = None) -> Path:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name) / "content" / "figures"
        (root / "DU_A_2015-16_BN").mkdir(parents=True)
        for name, body in (files if files is not None else {"DU_A_2015-16_BN/q7.svg": SVG.encode()}).items():
            (root / name).write_bytes(body)
        base = {"file": "DU_A_2015-16_BN/q7.svg", "source": "https://example.org/p", "checked": "by eye"}
        manifest = {"DU_A_2015-16_BN": {"q7": {**base, **(entry or {})}}}
        (root / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        return root

    def test_the_repository_figures_pass(self) -> None:
        errors, _ = cf.check()
        self.assertEqual(errors, [])

    def test_a_good_entry_passes(self) -> None:
        self.assertEqual(cf.check(self.tree()), ([], 1))

    def test_source_and_checked_are_required(self) -> None:
        errors, _ = cf.check(self.tree({"source": "http://example.org", "checked": " "}))
        self.assertTrue(any("source" in e for e in errors) and any("checked" in e for e in errors))

    def test_an_unsafe_svg_is_refused(self) -> None:
        for inner in ["<script>x</script>", '<a href="https://x"><line/></a>', '<line onclick="x()"/>',
                      "<foreignObject><p>x</p></foreignObject>", '<image href="https://x/i.png"/>']:  # fmt: skip
            bad = f'<svg xmlns="http://www.w3.org/2000/svg">{inner}</svg>'
            errors, _ = cf.check(self.tree(files={"DU_A_2015-16_BN/q7.svg": bad.encode()}))
            self.assertTrue(any("script, link" in e for e in errors), inner)

    def test_more_than_one_svg_is_refused(self) -> None:
        two = (SVG + "<p>Answer is C</p>" + SVG).encode()
        errors, _ = cf.check(self.tree(files={"DU_A_2015-16_BN/q7.svg": two}))
        self.assertTrue(any("one <svg>" in e for e in errors))

    def test_a_file_must_be_what_its_name_says(self) -> None:
        errors, _ = cf.check(self.tree({"file": "DU_A_2015-16_BN/q7.png"}, {"DU_A_2015-16_BN/q7.png": b"GIF89a"}))
        self.assertTrue(any("not a png" in e for e in errors))

    def test_a_figure_not_in_the_manifest_is_refused(self) -> None:
        root = self.tree()
        (root / "DU_A_2015-16_BN" / "q8.png").write_bytes(PNG)
        errors, _ = cf.check(root)
        self.assertTrue(any("q8.png is not in manifest.json" in e for e in errors))

    def test_a_file_outside_the_folder_is_refused(self) -> None:
        errors, _ = cf.check(self.tree({"file": "../../outside.svg"}))
        self.assertTrue(any("not a file inside content/figures" in e for e in errors))


if __name__ == "__main__":
    unittest.main()
