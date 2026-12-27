"""Regression coverage for server identity during desktop update handoff."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from verify_package_update import Fixture


class PackageReadinessTests(unittest.TestCase):
    def test_update_fixture_copies_portable_native_libraries_without_local_state(self):
        with tempfile.TemporaryDirectory() as directory:
            package = Path(directory) / "portable"
            (package / "lib").mkdir(parents=True)
            for name in ("Tsundoku", "lib/libe_sqlite3.so", "lib/libcodec.so.1", "storage.db"):
                (package / name).write_bytes(b"fixture")
            # The runner's temporary path may use a different spelling than resolve().
            fixture = Fixture(package / "lib" / ".." / "Tsundoku", Path(directory) / "app")
            for name in ("lib/libe_sqlite3.so", "lib/libcodec.so.1"):
                self.assertEqual((fixture.root / name).read_bytes(), b"fixture")
            self.assertFalse((fixture.root / "storage.db").exists())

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

    def test_trial_server_is_not_queried_while_it_rolls_back(self):
        from verify_windows_update import WindowsFixture

        with tempfile.TemporaryDirectory() as directory:
            fixture = WindowsFixture.__new__(WindowsFixture)
            fixture.data = Path(directory)
            fixture.ui = fixture.data / "ui"
            fixture.windows = set()
            fixture.active_pid = 101
            marker = fixture.data / "server-instance.json"
            marker.write_text('{"pid": 102}')  # A trial without a usable UI.

            def restored_window(*args, **kwargs):
                marker.write_text('{"pid": 103}')
                return 104, "Tsundoku"

            def check_server():
                self.assertIn(104, fixture.windows)
                fixture.active_pid = 103

            with patch("verify_windows_update.wait_window", side_effect=restored_window), \
                    patch.object(fixture, "server_ready", side_effect=check_server) as ready, \
                    patch.object(fixture, "flutter_used_api", return_value=True):
                self.assertEqual(fixture.launch_desktop(omit_pid=100), 104)
                ready.assert_called_once()
