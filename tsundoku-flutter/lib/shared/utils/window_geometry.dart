/// Platform-independent window bounds and display clamping, shared by
/// startup, synchronization, and tests.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// Saved geometry from settings.window.
class WindowGeometry {
  final int width;
  final int height;
  final int? x;
  final int? y;
  final bool isMaximized;

  const WindowGeometry({
    this.width = 1440,
    this.height = 900,
    this.x,
    this.y,
    this.isMaximized = false,
  });

  factory WindowGeometry.fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return const WindowGeometry();
    return WindowGeometry(
      width: (raw['width'] as num?)?.toInt() ?? 1440,
      height: (raw['height'] as num?)?.toInt() ?? 900,
      x: (raw['x'] as num?)?.toInt(),
      y: (raw['y'] as num?)?.toInt(),
      isMaximized: raw['isMaximized'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'width': width,
        'height': height,
        'x': x,
        'y': y,
        'isMaximized': isMaximized,
      };

  @override
  bool operator ==(Object other) =>
      other is WindowGeometry &&
      other.width == width &&
      other.height == height &&
      other.x == x &&
      other.y == y &&
      other.isMaximized == isMaximized;

  @override
  int get hashCode => Object.hash(width, height, x, y, isMaximized);
}

/// Display bounds in screen coordinates.
class MonitorBounds {
  final Rect bounds;

  const MonitorBounds(this.bounds);
}

/// Clamp the window to the available displays while keeping part of it
/// visible. Without display information, use conservative dimensions and a
/// nonnegative position. The result can be applied directly.
WindowGeometry clampWindowGeometry(
  WindowGeometry geometry, {
  required Size minimumSize,
  List<Rect> displays = const <Rect>[],
  Size defaultSize = const Size(1440, 900),
}) {
  var width = geometry.width <= 0 ? defaultSize.width : geometry.width.toDouble();
  var height =
      geometry.height <= 0 ? defaultSize.height : geometry.height.toDouble();

  // Clamp to the display containing the saved position, or to the combined
  // desktop when the saved position matches none. Use a conservative 1920 ×
  // 1080 fallback when the display layout is unknown.
  final windows = displays.isEmpty
      ? [const Rect.fromLTWH(0, 0, 1920, 1080)]
      : displays;

  final x = geometry.x?.toDouble();
  final y = geometry.y?.toDouble();
  Rect target;
  if (x == null || y == null) {
    // Center on the primary display when no position was saved.
    final primary = windows.first;
    target = Rect.fromCenter(
      center: primary.center,
      width: width,
      height: height,
    );
  } else {
    final point = Offset(x, y);
    final host = windows.firstWhere(
      (display) => display.contains(point),
      orElse: () => windows.first,
    );
    target = Rect.fromLTWH(x, y, width, height);

    // Keep the window within the host display size and at least 80 pixels
    // visible.
    final maxWidth = math.max(minimumSize.width, host.width);
    final maxHeight = math.max(minimumSize.height, host.height);
    width = width.clamp(minimumSize.width, maxWidth);
    height = height.clamp(minimumSize.height, maxHeight);

    final minVisible = 80.0;
    final left = target.left
        .clamp(
          host.left - (width - minVisible),
          math.max(host.left, host.right - minVisible),
        )
        .toDouble();
    final top = target.top
        .clamp(
          host.top - (height - minVisible),
          math.max(host.top, host.bottom - minVisible),
        )
        .toDouble();
    target = Rect.fromLTWH(left, top, width, height);
  }

  return WindowGeometry(
    width: target.width.round(),
    height: target.height.round(),
    x: geometry.x == null ? null : target.left.round(),
    y: geometry.y == null ? null : target.top.round(),
    isMaximized: geometry.isMaximized,
  );
}
