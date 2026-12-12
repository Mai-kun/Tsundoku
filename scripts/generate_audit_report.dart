import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run scripts/generate_audit_report.dart <baseline results.json>',
    );
    exitCode = 2;
    return;
  }
  final source = File(args.single);
  final record = jsonDecode(source.readAsStringSync()) as Map<String, dynamic>;
  final checks = (record['checks'] as List).cast<Map<String, dynamic>>();
  if (checks.isEmpty) throw const FormatException('No checks recorded');
  final output = File('${source.parent.path}/AUDIT_REPORT.md');
  final text = StringBuffer('# Tsundoku engineering checks\n\n');
  for (final key in [
    'version',
    'commit',
    'platform',
    'dart',
    'generatedAt',
    'trackedChangesPresent',
    'status',
  ]) {
    text.writeln('- $key `${record[key] ?? 'unavailable'}`');
  }
  text.writeln(
    '\n| Check | Result | Seconds | Evidence |\n| --- | --- | ---: | --- |',
  );
  for (final check in checks) {
    final log = check['log'];
    final evidence = log == null ? check['reason'] : '[$log]($log)';
    text.writeln(
      '| ${check['name']} | ${check['status']} | ${check['elapsedSeconds'] ?? ''} | $evidence |',
    );
  }
  text.writeln(
    '\nA passing advisory scan means it ran. Review its findings in the log.',
  );
  output.writeAsStringSync(text.toString());
  stdout.writeln('Report: ${output.path}');
}
