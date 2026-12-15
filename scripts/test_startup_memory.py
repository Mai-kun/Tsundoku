"""Protect active caches during server bootstrap."""

from pathlib import Path
import unittest


class StartupMemoryTests(unittest.TestCase):
    def test_server_bootstrap_never_calls_the_full_idle_trim(self):
        # The full idle path evicts live library pages, clears SQLite pools
        # and discards resident pages. Keep that policy at idle, window close
        # and the explicit system endpoint, outside the startup entry point.
        program = Path(__file__).resolve().parents[1] / "MediaTracker.Server" / "Program.cs"
        source = program.read_text(encoding="utf-8-sig")
        self.assertNotRegex(
            source,
            r"\bMemoryOptimizer\s*\.\s*TrimMemory\s*\(",
            "A startup trim discards pages that Home may already be using.",
        )
