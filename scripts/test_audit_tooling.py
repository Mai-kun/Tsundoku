"""Exercise audit exit codes and unavailable metrics with disposable fixtures."""

import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path


SCRIPTS = Path(__file__).resolve().parent
DART = os.environ.get("TSUNDOKU_DART") or shutil.which("dart")


@unittest.skipUnless(DART, "Dart SDK is required")
class AuditToolingTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="tsundoku-audit-tests-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "scripts").mkdir()
        shutil.copy2(SCRIPTS / "audit_arguments.dart", self.root / "scripts")

    def run_script(self, name, *args):
        source = self.root / "scripts" / name
        shutil.copy2(SCRIPTS / name, source)
        environment = dict(os.environ, TEMP=str(self.root), TMP=str(self.root))
        return subprocess.run(
            [DART, "run", str(source), *map(str, args)],
            capture_output=True, text=True, cwd=self.root, env=environment,
            encoding="utf-8", errors="replace", timeout=60, check=False,
        )

    def test_dead_process_cannot_pass_smoke(self):
        binary = Path(os.environ["SystemRoot"]) / "System32" / "where.exe" if os.name == "nt" else "/bin/false"
        result = self.run_script("smoke_test_artifact.dart", binary)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Server boot", result.stderr)

    def test_benchmark_export_without_statistics_fails(self):
        artifact = self.root / "benchmarks"
        results = artifact / "results"
        results.mkdir(parents=True)
        (results / "stats-report-full.json").write_text(json.dumps({
            "Benchmarks": [{"Method": "CalculateAdvancedStats", "Statistics": None}]
        }), encoding="utf-8")
        result = self.run_script("run_benchmarks.dart", "--skip-run", artifact)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Missing/invalid mean", result.stderr)

    def test_lcov_distinguishes_unavailable_branch_coverage(self):
        lcov = self.root / "sample.info"
        lcov.write_text("SF:lib/example.dart\nDA:1,1\nDA:2,0\nLF:2\nLH:1\nend_of_record\n", encoding="utf-8")
        result = self.run_script("parse_frontend_coverage.dart", lcov)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads((self.root / "reports/frontend-coverage.json").read_text())
        self.assertEqual(report["lineCoveragePercent"], 50)
        self.assertIsNone(report["branchCoveragePercent"])
        self.assertNotIn("statementsCoveragePercent", report)

    def test_independent_coverage_and_sqlite_summaries(self):
        reports = self.root / "reports"
        reports.mkdir()
        (reports / "tracker.db").write_bytes(b"other run")
        shutil.copy2(SCRIPTS / "sqlite_ffi.dart", self.root / "scripts")
        for hits in (0, 1):
            evidence = reports / f"run {hits}"
            evidence.mkdir()
            (evidence / "lcov.info").write_text(
                f"SF:lib/sample.dart\nDA:1,{hits}\nLF:1\nLH:{hits}\nend_of_record\n")
            (evidence / "coverage.cobertura.xml").write_text(
                '<coverage branches-valid="0" branches-covered="0"><class filename="Item.cs">'
                f'<line number="1" hits="{hits}" /></class></coverage>')
            with closing(sqlite3.connect(evidence / "tracker.db")) as db:
                db.execute("CREATE TABLE fixture (id INTEGER)")
            for script, source in (("parse_backend_coverage.dart", "coverage.cobertura.xml"),
                                   ("parse_frontend_coverage.dart", "lcov.info"),
                                   ("inspect_sqlite_health.dart", "tracker.db")):
                result = self.run_script(script, evidence / source, f"--reports-dir={evidence}")
                self.assertEqual(result.returncode, 0, result.stderr)
        for hits in (0, 1):
            evidence = reports / f"run {hits}"
            for name in ("backend-coverage.json", "frontend-coverage.json"):
                self.assertFalse((reports / name).exists())
                summary = json.loads((evidence / name).read_text())
                self.assertEqual(summary["lineCoveragePercent"], hits * 100)
            summary = json.loads((evidence / "sqlite-health.json").read_text())
            self.assertEqual(summary["integrityStatus"], "ok")
            self.assertTrue(summary["dbPath"].endswith(f"run {hits}/tracker.db"))
        self.assertFalse((reports / "sqlite-health.json").exists())
        self.assertEqual((reports / "tracker.db").read_bytes(), b"other run")

    def test_payload_handoff_never_falls_back_to_shared_fixture(self):
        shutil.copy2(SCRIPTS / "audit_runner.dart", self.root / "scripts")
        (self.root / "check.dart").write_text("""
import 'dart:io';
import 'scripts/audit_runner.dart';
Future<void> main() async {
  Directory('reports').createSync();
  File('reports/tracker.db').writeAsStringSync('stale');
  for (final mode in ['fresh', 'missing', 'failed']) {
    final run = Directory('reports/$mode')..createSync();
    await auditPayload(run.path, 'current', (name, script, args) async {
      if (!args.contains('--reports-dir=${run.path}')) throw StateError('shared output');
      if (name == 'api-payloads') {
        if (!args.contains('--server=current')) throw StateError('wrong artifact');
        if (mode != 'missing') File('${run.path}/tracker.db').writeAsStringSync(mode);
        return mode != 'failed';
      }
      print('$name ${File(args.first).readAsStringSync()}');
      return true;
    }, (name, reason) => print('$name NOT RUN $mode'));
  }
}
""", encoding="utf-8")
        result = subprocess.run(
            [DART, "run", "check.dart"], cwd=self.root, capture_output=True,
            text=True, timeout=60, encoding="utf-8", check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "sqlite-health fresh", "sqlite-health NOT RUN missing", "sqlite-health NOT RUN failed",
        ])

    def test_missing_explicit_server_cannot_reuse_old_release(self):
        binary = "Tsundoku.exe" if os.name == "nt" else "Tsundoku"
        old = self.root / "dist/Tsundoku-Portable" / binary
        old.parent.mkdir(parents=True)
        old.write_bytes(b"stale")
        result = self.run_script("measure_api_payloads.dart", "--server=missing", "--reports-dir=run")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Release server not found", result.stderr)
        self.assertFalse((self.root / "run/tracker.db").exists())

    def test_partial_lcov_record_cannot_pass(self):
        lcov = self.root / "partial.info"
        lcov.write_text("SF:lib/example.dart\nDA:1,1\n", encoding="utf-8")
        result = self.run_script("parse_frontend_coverage.dart", lcov)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unterminated LCOV source record", result.stderr)

    def test_pub_advisories_distinguish_matches_scope_and_feed_failure(self):
        shutil.copy2(SCRIPTS / "security_audit.dart", self.root / "security_audit.dart")
        (self.root / "pubspec.lock").write_text(
            'packages:\n  sample:\n    description:\n      url: "https://pub.dev"\n'
            '    source: hosted\n    version: "1.2.3"\n  flutter:\n'
            '    source: sdk\n    version: "0.0.0"\nsdks:\n', encoding="utf-8",
        )
        (self.root / "check.dart").write_text("""
import 'dart:convert';
import 'dart:io';
import 'security_audit.dart';
Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final uri = Uri.http('127.0.0.1:${server.port}', '/v1/querybatch');
  var call = 0;
  server.listen((request) async {
    final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
    final queries = body['queries'] as List;
    if (queries.length != 1 || queries.single['package']['name'] != 'sample' ||
        queries.single['version'] != '1.2.3') {
      request.response.statusCode = 400;
    } else {
      request.response.write(switch (call++) {
        0 => '{"results":[{"vulns":[{"id":"OSV-TEST-1"}]}]}',
        1 => '{"results":[{}]}',
        _ => '{"results":[]}',
      });
    }
    await request.response.close();
  });
  try {
    for (var i = 0; i < 3; i++) {
      print(jsonEncode(await auditPubAdvisories('pubspec.lock', endpoint: uri)));
    }
  } finally {
    await server.close(force: true);
  }
}
""", encoding="utf-8")
        result = subprocess.run(
            [DART, "run", "check.dart"], cwd=self.root,
            capture_output=True, text=True, encoding="utf-8", timeout=60, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        affected, no_match, partial = map(json.loads, result.stdout.splitlines())
        self.assertEqual(affected["status"], "FAIL")
        self.assertEqual(affected["affectedVersions"][0]["advisoryIds"], ["OSV-TEST-1"])
        self.assertEqual(no_match["status"], "PASS")
        self.assertEqual(no_match["noMatchingAdvisory"], ["sample"])
        self.assertEqual(no_match["outsideFeedScope"][0]["name"], "flutter")
        self.assertEqual(partial["status"], "ERROR")

    def test_nuget_drift_checks_transitive_stable_versions_and_incomplete_data(self):
        shutil.copy2(SCRIPTS / "security_audit.dart", self.root / "security_audit.dart")
        (self.root / "check.dart").write_text("""
import 'dart:async';
import 'dart:convert';
import 'security_audit.dart';

Future<void> main() async {
  const solution = '<Project Path="Alpha/Alpha.csproj" /><Project Path="Beta/Beta.csproj" />';
  final first = {
    'path': 'C:/scratch/Alpha/Alpha.csproj',
    'frameworks': [{
      'framework': 'net10.0',
      'transitivePackages': [
        {'id': 'Example', 'resolvedVersion': '2.1.0-beta.9'},
        {'id': 'Preview', 'resolvedVersion': '3.0.0-beta'},
      ],
    }],
  };
  final second = {
    'path': '/tmp/Beta/Beta.csproj',
    'frameworks': [{
      'framework': 'net10.0',
      'topLevelPackages': [
        {'id': 'example', 'resolvedVersion': '2.1.0+local'},
      ],
    }],
  };
  final calls = <String, int>{};
  Future<List<String>> lookup(String id) async {
    calls.update(id, (count) => count + 1, ifAbsent: () => 1);
    return id == 'preview' ? ['3.0.0-beta'] : ['2.1', '2.0.99', '10.0.0-preview'];
  }
  String inventory(List projects) => jsonEncode({'version': 1, 'projects': projects});
  final full = inventory([first, second]);
  print(jsonEncode(await evaluateNugetDrift(full, solution, lookup)));
  print(jsonEncode(calls));
  print(jsonEncode(await evaluateNugetDrift(inventory([first]), solution, lookup)));
  print(jsonEncode(await evaluateNugetDrift(full, solution, (id) async {
    if (id == 'example') throw TimeoutException('test feed deadline');
    return [];
  })));
}
""", encoding="utf-8")
        result = subprocess.run(
            [DART, "run", "check.dart"], cwd=self.root,
            capture_output=True, text=True, encoding="utf-8", timeout=60, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        full, calls, partial, missing_feed = map(json.loads, result.stdout.splitlines())
        self.assertEqual(full["status"], "INFORMATIONAL")
        self.assertEqual(full["projectsScanned"], 2)
        self.assertEqual(full["resolvedEntries"], 3)
        self.assertEqual(full["onlyListedPrereleases"], ["preview"])
        self.assertEqual(calls, {"example": 1, "preview": 1})
        update, = full["possibleUpdates"]
        self.assertEqual(update["kind"], "transitive")
        self.assertEqual(update["latestListedStable"], "2.1")
        self.assertEqual(partial["failureKind"], "invalidResult")
        self.assertEqual(missing_feed["status"], "ERROR")
        self.assertEqual(
            [item["kind"] for item in missing_feed["unknownPackages"]],
            ["timeout", "invalidResult"],
        )

    def test_dependency_tool_retries_network_and_reports_other_failures(self):
        shutil.copy2(SCRIPTS / "security_audit.dart", self.root / "security_audit.dart")
        (self.root / "fake.dart").write_text("""
import 'dart:io';
Future<void> main(List<String> args) async {
  if (args.single == 'timeout') {
    File('child.pid').writeAsStringSync('$pid');
    await Future<void>.delayed(const Duration(minutes: 1));
  } else if (args.single == 'tool-error') {
    stderr.writeln('invalid usage');
    exitCode = 42;
  } else {
    final marker = File('tried');
    if (marker.existsSync()) {
      stdout.writeln('valid response');
    } else {
      marker.createSync();
      stderr.writeln('SocketException: Connection refused');
      exitCode = 1;
    }
  }
}
""", encoding="utf-8")
        (self.root / "check.dart").write_text("""
import 'dart:convert';
import 'dart:io';
import 'security_audit.dart';
Future<void> main() async {
  for (final mode in ['network', 'tool-error', 'timeout']) {
    final run = await runDependencyTool(
      Platform.resolvedExecutable, ['fake.dart', mode], Directory.current.path, mode,
      deadline: const Duration(seconds: 4),
    );
    print(jsonEncode({'failure': run.result.failure, 'attempts': run.attempts}));
  }
}
""", encoding="utf-8")
        result = subprocess.run(
            [DART, "run", "check.dart"], cwd=self.root,
            capture_output=True, text=True, encoding="utf-8", timeout=60, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        recovered, tool_error, timeout = map(json.loads, result.stdout.splitlines())
        self.assertIsNone(recovered["failure"])
        self.assertEqual([attempt["exitCode"] for attempt in recovered["attempts"]], [1, 0])
        self.assertEqual(recovered["attempts"][0]["failureKind"], "networkUnavailable")
        self.assertIn("Connection refused", (self.root / "network-1.stderr.log").read_text())
        self.assertIn("valid response", (self.root / "network-2.stdout.log").read_text())
        self.assertEqual(tool_error["failure"], "toolFailure")
        self.assertEqual([attempt["exitCode"] for attempt in tool_error["attempts"]], [42])
        self.assertEqual(timeout["failure"], "timeout")
        self.assertEqual(len(timeout["attempts"]), 1)
        self.assertIsNotNone(timeout["attempts"][0]["exitCode"])

    def test_sqlite_inspection_requires_an_explicit_fixture(self):
        shutil.copy2(SCRIPTS / "sqlite_ffi.dart", self.root / "scripts/sqlite_ffi.dart")
        with closing(sqlite3.connect(self.root / "healthy.db")) as db:
            db.execute("CREATE TABLE fixture (id INTEGER)")
        result = self.run_script("inspect_sqlite_health.dart")
        self.assertNotEqual(result.returncode, 0)
        result = self.run_script("inspect_sqlite_health.dart", self.root / "healthy.db")
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads((self.root / "reports/sqlite-health.json").read_text())
        self.assertEqual(data["integrityStatus"], "ok")
        self.assertNotIn("walCheckpoint", data)


if __name__ == "__main__":
    unittest.main()
