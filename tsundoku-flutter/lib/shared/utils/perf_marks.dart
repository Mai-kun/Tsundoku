/// Cross-platform performance registry backed by Stopwatch. Read the recorded
/// measurements through [tsundokuPerf].
library;

final Map<String, double> tsundokuPerf = <String, double>{};
final Map<String, Stopwatch> _watches = <String, Stopwatch>{};

void markStart(String name) {
  final watch = _watches[name] ??= Stopwatch();
  watch
    ..reset()
    ..start();
}

/// Stores and returns the elapsed milliseconds, or null if no measurement was
/// started.
double? markEnd(String name) {
  final watch = _watches[name];
  if (watch == null) return null;
  watch.stop();
  final duration = watch.elapsedMicroseconds / 1000.0;
  tsundokuPerf[name] = duration;
  return duration;
}
