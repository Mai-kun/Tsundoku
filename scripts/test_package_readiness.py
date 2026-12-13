"""Regression coverage for server identity during desktop update handoff."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from verify_package_update import Fixture


class PackageReadinessTests(unittest.TestCase):
    def test_readiness_retains_the_pid_after_a_marker_race(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Fixture.__new__(Fixture)
            fixture.data = Path(directory)
            fixture.port = 12345
            fixture.library_item = None
            marker = fixture.data / "server-instance.json"
            marker.write_text("{")  # The first poll overlaps the marker write.
            with patch("verify_package_update.request", side_effect=[204, 204, 200]), \
                    patch("verify_package_update.time.sleep",
                          side_effect=lambda _: marker.write_text('{"pid": 4312}')):
                fixture.server_ready()
            self.assertEqual(fixture.active_pid, 4312)
