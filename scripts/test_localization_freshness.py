"""Verify value-only translation changes are detected without writing generated sources."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


PACKAGE = Path(__file__).resolve().parents[1] / "tsundoku-flutter"


class LocalizationFreshnessTests(unittest.TestCase):
    def assert_detects_stale_value(self, args, relative_source, key, generated_name):
        dart = os.environ.get("TSUNDOKU_DART") or shutil.which("dart")
        self.assertIsNotNone(dart)
        with tempfile.TemporaryDirectory(prefix="tsundoku-i18n-test-") as temporary:
            fixture = Path(temporary)
            for name in ("lib/i18n", "lib/shared/i18n/generated", "tool"):
                shutil.copytree(PACKAGE / name, fixture / name)
            for name in ("slang.yaml", ".dart_tool/package_config.json"):
                target = fixture / name
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(PACKAGE / name, target)
            generated = fixture / "lib/shared/i18n/generated" / generated_name
            original = generated.read_bytes()
            source = fixture / "lib/i18n" / relative_source
            original_source = source.read_text(encoding="utf-8")
            value = json.loads(original_source)[key]
            updated_source = original_source.replace(
                json.dumps(value, ensure_ascii=False),
                json.dumps(f"{value} (freshness fixture)", ensure_ascii=False),
                1,
            )
            self.assertNotEqual(updated_source, original_source)
            source.write_text(updated_source, encoding="utf-8")
            result = subprocess.run([dart, *args], cwd=fixture, capture_output=True, check=False)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn(generated_name.encode(), result.stderr)
            self.assertEqual(generated.read_bytes(), original)
            self.assertEqual(source.read_text(encoding="utf-8"), updated_source)

    def test_slang_rejects_changed_translation_value(self):
        self.assert_detects_stale_value(
            ["tool/generate_slang_localization_data.dart", "--check"], "en/common.i18n.json", "add", "strings_en.g.dart",
        )

    def test_legacy_rejects_changed_translation_value(self):
        self.assert_detects_stale_value(
            ["tool/generate_legacy_localization_data.dart", "--check"],
            "legacy/shared.json", "unknownCreatorName", "legacy_shared.g.dart",
        )
