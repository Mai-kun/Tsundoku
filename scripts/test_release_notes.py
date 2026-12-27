import os
from pathlib import Path
import subprocess
from sys import executable
from tempfile import TemporaryDirectory
import unittest


SCRIPT = Path(__file__).with_name("release_notes.py").resolve()
REPOSITORY = "Mai-kun/Tsundoku"
REPO_URL = f"https://github.com/{REPOSITORY}"


class ReleaseNotesTest(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.env = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
        self.git("init", "-b", "main")
        self.git("config", "user.name", "Release Notes Test")
        self.git("config", "user.email", "test@example.com")

    def git(self, *args):
        result = subprocess.run(
            ["git", *args], cwd=self.repo, env=self.env,
            capture_output=True, encoding="utf-8", check=True,
        )
        return result.stdout.strip()

    def commit(self, title, *message):
        self.git("commit", "--allow-empty", "-m", title, *message)
        return self.git("rev-parse", "HEAD")

    def generate(self, tag, *args):
        return subprocess.run(
            [executable, str(SCRIPT), "--tag", tag, "--repository", REPOSITORY, *args],
            cwd=self.repo, env=self.env, capture_output=True, encoding="utf-8",
        )

    def test_existing_tag_uses_highest_lower_reachable_stable_tag(self):
        first = self.commit("feat: Changes from an older release")
        self.git("tag", "v0.9.0")
        self.git("switch", "-c", "side")
        self.commit("fix: Unrelated branch change")
        self.git("tag", "v0.19.0")
        self.git("switch", "main")
        self.commit("fix: Changes included in the previous release")
        self.git("tag", "-a", "v0.10.0", "-m", "Previous release")
        self.git("tag", "v0.22.0", first)
        fix = self.commit("fix(ui): Исправить окно")
        self.git("tag", "v0.20.0-rc.1")
        self.git("switch", "-c", "feature")
        feature = self.commit("feat: Add library filters")
        self.git("switch", "main")
        self.commit("Improve search results")
        self.git("merge", "--no-ff", "-m", "Merge feature branch", "feature")
        self.git("tag", "v0.20.0")
        self.commit("fix: Committed after the release")

        result = self.generate("v0.20.0")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("## Новые возможности\n\n- Add library filters", result.stdout)
        self.assertIn("## Исправления\n\n- **ui** — Исправить окно", result.stdout)
        self.assertIn("## Другие изменения\n\n- Improve search results", result.stdout)
        self.assertIn(f"{REPO_URL}/commit/{fix}", result.stdout)
        self.assertIn(f"{REPO_URL}/commit/{feature}", result.stdout)
        self.assertIn(f"**Full Changelog**: {REPO_URL}/compare/v0.10.0...v0.20.0", result.stdout)
        self.assertNotIn("docker-and-migration.md", result.stdout)
        for excluded in (
            "Changes from an older release", "Unrelated branch change", "Changes included in the previous release",
            "Merge feature branch", "Committed after the release",
        ):
            self.assertNotIn(excluded, result.stdout)

    def test_untagged_release_writes_notes_for_explicit_build_commit(self):
        self.commit("chore: Set up the project")
        self.git("tag", "v1.0.0")
        target = self.commit("feat(api)!: Replace the legacy endpoint")
        self.commit("fix: Newer change excluded from this build")
        output = self.repo / "release notes.md"

        result = self.generate(
            "v2.0.0", "--target", target, "--include-migration-note", "--output", str(output),
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "")
        body = output.read_text(encoding="utf-8")
        self.assertIn("## Несовместимые изменения\n\n- **api** — Replace the legacy endpoint", body)
        self.assertIn(f"{REPO_URL}/compare/v1.0.0...v2.0.0", body)
        self.assertIn(f"{REPO_URL}/blob/main/docs/docker-and-migration.md", body)
        self.assertNotIn("Newer change excluded from this build", body)

    def test_initial_release_links_to_history_and_limits_long_ranges(self):
        for number in range(52):
            self.git("commit", "--allow-empty", "-m", f"Add catalog fixture {number:02}")
        self.git("tag", "v1.0.0")

        result = self.generate("v1.0.0")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.count("- Add catalog fixture"), 50)
        self.assertIn("Add catalog fixture 51", result.stdout)
        self.assertNotIn("Add catalog fixture 01", result.stdout)
        self.assertIn("Ещё 2", result.stdout)
        self.assertIn(f"{REPO_URL}/commits/v1.0.0", result.stdout)

    def test_breaking_change_trailers_promote_commit_subjects(self):
        self.commit("Initial project")
        self.git("tag", "v1.0.0")
        self.commit("fix(api): Remove legacy endpoints", "-m", "BREAKING CHANGE: Requests use a new endpoint")
        self.commit("refactor: Drop obsolete formats", "-m", "BREAKING-CHANGE: Export now uses JSON")

        result = self.generate("v2.0.0", "--target", "HEAD")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("## Несовместимые изменения", result.stdout)
        self.assertIn("Remove legacy endpoints", result.stdout)
        self.assertIn("Drop obsolete formats", result.stdout)
        self.assertNotIn("## Исправления", result.stdout)
        self.assertNotIn("## Рефакторинг", result.stdout)

    def test_empty_range_reports_that_there_are_no_changes(self):
        self.commit("Initial project")
        self.git("tag", "v1.0.0")
        self.git("tag", "v1.0.1")

        # A Windows runner can default to a legacy code page for redirected stdout.
        self.env["PYTHONIOENCODING"] = "cp1252"
        result = self.generate("v1.0.1")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Список изменений пуст.", result.stdout)
        self.assertIn(f"**Full Changelog**: {REPO_URL}/compare/v1.0.0...v1.0.1", result.stdout)

    def test_existing_tag_must_match_explicit_build_commit(self):
        self.commit("Initial project")
        self.git("tag", "v1.0.0")
        target = self.commit("feat: Add library filters")

        result = self.generate("v1.0.0", "--target", target)

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("v1.0.0 already points to", result.stderr)


if __name__ == "__main__":
    unittest.main()
