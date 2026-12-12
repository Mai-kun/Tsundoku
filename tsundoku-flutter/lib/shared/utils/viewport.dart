/// Shares the current viewport width across views. Home uses it to keep
/// section limits aligned with grid columns during resize.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Start at 1280 pixels until the first MediaQuery update.
const double defaultViewportWidth = 1280;

class ViewportController extends Notifier<double> {
  @override
  double build() => defaultViewportWidth;

  /// AppShell calls this when the MediaQuery width changes.
  void update(double width) {
    if (state != width) state = width;
  }
}

final viewportProvider = NotifierProvider<ViewportController, double>(
  ViewportController.new,
);

/// Reads the current viewport width from the provider.
double windowWidth(Ref ref) => ref.watch(viewportProvider);
