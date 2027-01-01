"""Tests for scripts/sync_assets.py (stdlib unittest; run by `verify.sh static`)."""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import sync_assets  # noqa: E402


class SyncAssetsTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.write("content/grading/rules.json", '{"r": 1}')
        self.write("content/grading/golden_cases.json", '{"g": 1}')
        self.write("content/catalog/demo_sets.json", json.dumps({"sets": [{"note_code": "DU_A_2025-26"}]}))
        self.write("content/catalog/subjects.json", '{"subjects": {}}')
        self.write("content/ranked/ranked_sets.json", '{"grace_hours": 24, "sets": ["DU_C_2025-26"]}')
        self.write("content/catalog/bank_universities.json", '{"universities": {}}')
        self.write("content/bundles/DU_A_2025-26@v1-2026-12-14.json", '{"b": 1}')
        self.write("content/bundles/DU_A_2025-26_EN@v1-2026-12-14.json", '{"twin": 1}')  # not a demo set here
        self.write("content/bundles/DU_B_2025-26@v1-2026-12-14.json", '{"other": 1}')
        self.assets = self.root / "apps/mobile/assets"

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def write(self, rel: str, text: str) -> Path:
        path = self.root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def run_main(self, command: str) -> tuple[int, str]:
        err = io.StringIO()
        with contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
            code = sync_assets.main([command], root=self.root)
        return code, err.getvalue()

    def shipped(self) -> set[str]:
        return {str(p.relative_to(self.assets)) for p in self.assets.rglob("*") if p.is_file()}

    def test_sync_copies_grading_and_only_demo_bundles(self) -> None:
        self.assertEqual(self.run_main("sync"), (0, ""))
        self.assertEqual(
            self.shipped(),
            {
                "grading/rules.json",
                "grading/golden_cases.json",
                "catalog/bank_universities.json",
                "catalog/demo_sets.json",
                "catalog/subjects.json",
                "demo/DU_A_2025-26@v1-2026-12-14.json",
            },
        )
        self.assertEqual(self.run_main("check"), (0, ""))

    def test_subject_names_are_shipped_and_a_missing_source_fails_loudly(self) -> None:
        self.assertEqual(self.run_main("sync"), (0, ""))
        copy = self.assets / "catalog/subjects.json"
        self.assertEqual(copy.read_bytes(), (self.root / "content/catalog/subjects.json").read_bytes())
        (self.root / "content/catalog/subjects.json").unlink()
        code, err = self.run_main("check")
        self.assertNotEqual(code, 0)
        self.assertIn("content/catalog/subjects.json is missing", err)

    def test_the_demo_catalogue_is_shipped_and_check_catches_an_edit(self) -> None:
        self.assertEqual(self.run_main("sync"), (0, ""))
        copy = self.assets / "catalog/demo_sets.json"
        self.assertEqual(copy.read_bytes(), (self.root / "content/catalog/demo_sets.json").read_bytes())
        copy.write_text('{"sets": []}', encoding="utf-8")
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("apps/mobile/assets/catalog/demo_sets.json differs", err)

    def test_sync_copies_the_rules_to_the_backend_and_check_catches_an_edit(self) -> None:
        self.assertEqual(self.run_main("sync"), (0, ""))
        backend = self.root / "apps/backend/app/domain/rules.json"
        self.assertEqual(backend.read_text(encoding="utf-8"), '{"r": 1}')
        backend.write_text('{"r": 2}', encoding="utf-8")
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("apps/backend/app/domain/rules.json differs", err)

    def test_sync_copies_the_ranked_list_to_the_backend(self) -> None:
        self.assertEqual(self.run_main("sync"), (0, ""))
        backend = self.root / "apps/backend/app/domain/ranked_sets.json"
        self.assertIn("DU_C_2025-26", backend.read_text(encoding="utf-8"))
        self.assertFalse((self.assets / "ranked_sets.json").exists())
        backend.write_text('{"grace_hours": 24, "sets": []}', encoding="utf-8")
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("apps/backend/app/domain/ranked_sets.json differs", err)

    def test_a_demo_paper_on_the_ranked_list_is_refused(self) -> None:
        self.write("content/ranked/ranked_sets.json", '{"grace_hours": 24, "sets": ["DU_A_2025-26"]}')
        code, err = self.run_main("sync")
        self.assertEqual(code, 1)
        self.assertIn("lists demo paper(s) or their twins DU_A_2025-26", err)

    def test_the_twin_of_a_demo_paper_on_the_ranked_list_is_refused(self) -> None:
        # A paper and its twin are one ranked mock (D-060): the demo ships the twin's answers in the other language.
        demo = {"sets": [{"note_code": "DU_A_2025-26", "twin_note_code": "DU_A_2025-26_EN"}]}
        self.write("content/catalog/demo_sets.json", json.dumps(demo))
        self.write("content/ranked/ranked_sets.json", '{"grace_hours": 24, "sets": ["DU_A_2025-26_EN"]}')
        code, err = self.run_main("sync")
        self.assertEqual(code, 1)
        self.assertIn("or their twins DU_A_2025-26_EN", err)

    def test_a_malformed_ranked_list_is_refused_never_read_as_empty(self) -> None:
        for bad in ('{"sets": []}', '{"grace_hours": 24, "sets": "DU_C"}', '{"grace_hours": 24, "sets": ["A", "A"]}',
                    '{"grace_hours": -1, "sets": []}', '{"grace_hours": true, "sets": []}', "not json"):
            self.write("content/ranked/ranked_sets.json", bad)
            code, err = self.run_main("sync")
            self.assertEqual(code, 1, bad)
            self.assertIn("ranked_sets.json", err)

    def test_check_fails_on_an_edited_copy(self) -> None:
        self.run_main("sync")
        (self.assets / "grading/rules.json").write_text('{"r": 2}', encoding="utf-8")
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("grading/rules.json differs", err)

    def test_check_fails_on_a_missing_copy(self) -> None:
        self.run_main("sync")
        (self.assets / "demo/DU_A_2025-26@v1-2026-12-14.json").unlink()
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("is missing", err)

    def test_check_fails_when_the_copy_folders_are_gone(self) -> None:
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        self.assertIn("grading/rules.json is missing", err)

    def test_stale_release_and_stray_files_are_flagged_and_removed_by_sync(self) -> None:
        self.run_main("sync")
        strays = ["demo/DU_A_2025-26@v0-old.json", "demo/notes.txt", "grading/old_rules.json", "demo/sub/x.json",
                  "catalog/old.json"]  # fmt: skip
        for name in strays:
            self.write(f"apps/mobile/assets/{name}", "{}")
        code, err = self.run_main("check")
        self.assertEqual(code, 1)
        for name in ["v0-old", "notes.txt", "old_rules.json", "sub/x.json", "catalog/old.json"]:
            self.assertIn(name, err)
        self.assertEqual(self.run_main("sync"), (0, ""))
        self.assertNotIn("demo/DU_A_2025-26@v0-old.json", self.shipped())
        self.assertEqual(len(self.shipped()), 6)
        self.assertFalse((self.assets / "demo/sub").exists())  # emptied folder removed
        self.assertTrue((self.assets / "demo").is_dir())

    def test_gitkeep_is_allowed(self) -> None:
        self.run_main("sync")
        self.write("apps/mobile/assets/demo/.gitkeep", "")
        self.assertEqual(self.run_main("check"), (0, ""))

    def test_new_grading_file_is_synced(self) -> None:
        self.write("content/grading/readiness.json", "{}")
        self.run_main("sync")
        self.assertIn("grading/readiness.json", self.shipped())

    def test_file_names_with_spaces(self) -> None:
        self.write("content/bundles/DU_A_2025-26@v 2.json", '{"b": 2}')
        self.assertEqual(self.run_main("sync"), (0, ""))
        self.assertIn("demo/DU_A_2025-26@v 2.json", self.shipped())

    def test_broken_demo_sets_fail_closed_and_delete_nothing(self) -> None:
        self.run_main("sync")
        before = self.shipped()
        for content in [None, "{not json", '{"sets": [', '{"sets": []}', '{"sets": [{"x": 1}]}', "[]"]:
            path = self.root / "content/catalog/demo_sets.json"
            if content is None:
                path.unlink()
            else:
                path.write_text(content, encoding="utf-8")
            for command in ["sync", "check"]:
                code, err = self.run_main(command)
                self.assertEqual(code, 1, (content, command))
                self.assertTrue(err.startswith("ERROR  "), (content, command, err))
                self.assertIn("demo_sets.json", err)
            self.assertEqual(self.shipped(), before, content)

    def test_no_grading_sources_fail_closed(self) -> None:
        self.run_main("sync")
        for path in (self.root / "content/grading").glob("*.json"):
            path.unlink()
        code, err = self.run_main("sync")
        self.assertEqual(code, 1)
        self.assertIn("content/grading/", err)
        self.assertIn("grading/rules.json", self.shipped())  # nothing deleted


if __name__ == "__main__":
    unittest.main()
