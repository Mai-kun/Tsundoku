/// Геометрия окна приложения + чистая логика «окно не должно потеряться за
/// пределами монитора». Без импортов Flutter/dart:io — используется и из
/// platform_service_io (старт окна), и из sync-виджета, и из тестов.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// Снимок геометрии окна из `settings.window`.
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

/// Границы монитора для клампа (позиция+размер в экранных координатах).
class MonitorBounds {
  final Rect bounds;

  const MonitorBounds(this.bounds);
}

/// Клампит сохранённую геометрию под доступные мониторы: окно обязано быть
/// видимым хотя бы частично на одном из них, размер — в пределах экрана.
/// [displays] пуст/отсутствует → консервативный кламп (минимальный размер и
/// неотрицательная позиция). Возвращаемая геометрия уже пригодна для setBounds.
WindowGeometry clampWindowGeometry(
  WindowGeometry geometry, {
  required Size minimumSize,
  List<Rect> displays = const <Rect>[],
  Size defaultSize = const Size(1440, 900),
}) {
  var width = geometry.width <= 0 ? defaultSize.width : geometry.width.toDouble();
  var height =
      geometry.height <= 0 ? defaultSize.height : geometry.height.toDouble();

  // Доступные экраны: если сохранённая позиция указывает на конкретный
  // монитор, клампим к нему; иначе — к объединению мониторов (или к
  // консервативному прямоугольнику 1920×1080 при неизвестной конфигурации).
  final windows = displays.isEmpty
      ? [const Rect.fromLTWH(0, 0, 1920, 1080)]
      : displays;

  final x = geometry.x?.toDouble();
  final y = geometry.y?.toDouble();
  Rect target;
  if (x == null || y == null) {
    // Позиция не сохранялась: центр на основном мониторе.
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

    // Размер не больше хост-монитора, окно видно хотя бы на 80px внутрь экрана.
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
