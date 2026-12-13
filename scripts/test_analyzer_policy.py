"""Keep the SDK build stage on the repository's C# analyzer policy."""

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


class AnalyzerPolicyTests(unittest.TestCase):
    def test_server_inherits_repository_policy(self):
        self.assertTrue((ROOT / ".editorconfig").is_file())
        self.assertFalse((ROOT / "MediaTracker.Server/.editorconfig").exists())

    def test_container_gets_policy_before_publish(self):
        dockerfile = (ROOT / "Dockerfile").read_text(encoding="utf-8")
        build, publish, _ = dockerfile.partition("RUN dotnet publish")
        self.assertTrue(publish)
        self.assertRegex(build, r"(?m)^COPY (?:\S+ )*\.editorconfig (?:\S+ )*\./$")
