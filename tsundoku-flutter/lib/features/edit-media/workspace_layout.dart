///
/// Clamp a saved layout to the current viewport so windows remain accessible on smaller displays.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

typedef WorkspaceWindowId =
    String; // 'main' | 'alt' | 'notes' | 'quotes' | 'images'

class WorkspaceRect {
  final double x;
  final double y;
  final double w;
  final double h;

  const WorkspaceRect({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'w': w, 'h': h};

  static WorkspaceRect fromJson(Map<String, dynamic> json) => WorkspaceRect(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    w: (json['w'] as num).toDouble(),
    h: (json['h'] as num).toDouble(),
  );

  @override
  bool operator ==(Object other) =>
      other is WorkspaceRect &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);
}

class OffsetPoint {
  final double x;
  final double y;

  const OffsetPoint(this.x, this.y);

  @override
  bool operator ==(Object other) =>
      other is OffsetPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

class WorkspaceSize {
  final double w;
  final double h;

  const WorkspaceSize({required this.w, required this.h});
}

class WorkspaceLayout {
  /// Store the draggable cover position separately from the fixed cover size.
  OffsetPoint cover;
  Map<WorkspaceWindowId, WorkspaceRect> windows;

  WorkspaceLayout({required this.cover, required this.windows});
}

const List<String> kWorkspaceWindowIds = <String>[
  'main',
  'alt',
  'notes',
  'quotes',
  'images',
];

/// Default position of the fixed-size cover.
const WorkspaceSize kCoverSize = WorkspaceSize(w: 220, h: 330);

const Map<WorkspaceWindowId, WorkspaceSize> kMinWindowSizes =
    <WorkspaceWindowId, WorkspaceSize>{
      'main': WorkspaceSize(w: 380, h: 320),
      'alt': WorkspaceSize(w: 280, h: 180),
      'notes': WorkspaceSize(w: 280, h: 180),
      'quotes': WorkspaceSize(w: 300, h: 200),
      'images': WorkspaceSize(w: 300, h: 240),
    };

WorkspaceSize minWindowSize(WorkspaceWindowId id) => kMinWindowSizes[id]!;

/// Reserve the viewport margins and space for the toolbar.
const double kSideMargin = 16;
const double kTopBar = 64;
const double kBottomMargin = 16;

WorkspaceRect clampWindowRect(
  WorkspaceRect rect,
  WorkspaceWindowId id,
  double viewportW,
  double viewportH,
) {
  final min = kMinWindowSizes[id]!;
  // Constrain the window size to the available region before positioning it.
  final w = rect.w
      .clamp(min.w, math.max(viewportW - 2 * kSideMargin, min.w))
      .toDouble();
  final h = rect.h
      .clamp(min.h, math.max(viewportH - kTopBar - kBottomMargin, min.h))
      .toDouble();
  // Keep the whole window inside the viewport, even if it ends up smaller than its preferred minimum.
  return WorkspaceRect(
    w: w,
    h: h,
    x: rect.x
        .clamp(kSideMargin, math.max(viewportW - kSideMargin - w, kSideMargin))
        .toDouble(),
    y: rect.y
        .clamp(kTopBar, math.max(viewportH - kBottomMargin - h, kTopBar))
        .toDouble(),
  );
}

OffsetPoint clampPoint(OffsetPoint point, double viewportW, double viewportH) {
  const w = 220.0; // Keep this in sync with kCoverSize.width; const evaluation cannot read the field.
  const h = 330.0; // kCoverSize.h
  return OffsetPoint(
    point.x
        .clamp(kSideMargin, math.max(viewportW - kSideMargin - w, kSideMargin))
        .toDouble(),
    point.y
        .clamp(kTopBar, math.max(viewportH - kBottomMargin - h, kTopBar))
        .toDouble(),
  );
}

/// Arrange the default windows around the cover relative to the available viewport.
WorkspaceLayout defaultLayout(double viewportW, double viewportH) {
  final bandTop = kTopBar + 20;
  final bandBottom = viewportH - kBottomMargin;
  final bandH = bandBottom - bandTop;

  const horizontalGap = 16.0;
  const verticalGap = 20.0;
  final centerW = (viewportW * 0.25)
      .clamp(minWindowSize('alt').w, 440.0)
      .toDouble();
  final sideW = viewportW - 2 * (kSideMargin + horizontalGap) - centerW;
  final leftW = math.max(minWindowSize('main').w, sideW / 2);
  final rightW = math.max(minWindowSize('images').w, sideW - leftW);
  final centerLeft = kSideMargin + leftW + horizontalGap;
  final rightX = centerLeft + centerW + horizontalGap;

  final mainH = (bandH * 0.58)
      .clamp(
        minWindowSize('main').h,
        math.max(
          minWindowSize('main').h,
          bandH - verticalGap - minWindowSize('quotes').h,
        ),
      )
      .toDouble();
  final quotesH = bandH - mainH - verticalGap;
  final notesH = math.max(
    minWindowSize('notes').h,
    (bandH * 0.38).floorToDouble(),
  );
  final imagesH = bandH - notesH - verticalGap;

  final altH = math.max(
    minWindowSize('alt').h,
    math.min(260.0, bandH - kCoverSize.h - verticalGap),
  );

  return WorkspaceLayout(
    cover: clampPoint(
      OffsetPoint(
        centerLeft + (centerW - kCoverSize.w) / 2,
        bandTop + altH + verticalGap,
      ),
      viewportW,
      viewportH,
    ),
    windows: {
      'main': clampWindowRect(
        WorkspaceRect(x: kSideMargin, y: bandTop, w: leftW, h: mainH),
        'main',
        viewportW,
        viewportH,
      ),
      'quotes': clampWindowRect(
        WorkspaceRect(
          x: kSideMargin,
          y: bandTop + mainH + verticalGap,
          w: leftW,
          h: quotesH,
        ),
        'quotes',
        viewportW,
        viewportH,
      ),
      'alt': clampWindowRect(
        WorkspaceRect(x: centerLeft, y: bandTop, w: centerW, h: altH),
        'alt',
        viewportW,
        viewportH,
      ),
      'notes': clampWindowRect(
        WorkspaceRect(x: rightX, y: bandTop, w: rightW, h: notesH),
        'notes',
        viewportW,
        viewportH,
      ),
      'images': clampWindowRect(
        WorkspaceRect(
          x: rightX,
          y: bandTop + notesH + verticalGap,
          w: rightW,
          h: imagesH,
        ),
        'images',
        viewportW,
        viewportH,
      ),
    },
  );
}

const String kEditWorkspaceStorageKey = 'tsundoku.editWorkspace.layout.v2';

Future<WorkspaceLayout> loadLayout(double viewportW, double viewportH) async {
  final layout = defaultLayout(viewportW, viewportH);
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(kEditWorkspaceStorageKey);
    if (raw == null) return layout;
    final parsed = jsonDecode(raw);
    if (parsed is! Map<String, dynamic>) return layout;
    final cover = parsed['cover'];
    if (cover is Map<String, dynamic> &&
        cover['x'] is num &&
        cover['y'] is num) {
      layout.cover = clampPoint(
        OffsetPoint(
          (cover['x'] as num).toDouble(),
          (cover['y'] as num).toDouble(),
        ),
        viewportW,
        viewportH,
      );
    }
    final windows = parsed['windows'];
    if (windows is Map<String, dynamic>) {
      for (final id in kWorkspaceWindowIds) {
        final rect = windows[id];
        if (rect is! Map<String, dynamic>) continue;
        final merged = WorkspaceRect(
          x: rect['x'] is num
              ? (rect['x'] as num).toDouble()
              : layout.windows[id]!.x,
          y: rect['y'] is num
              ? (rect['y'] as num).toDouble()
              : layout.windows[id]!.y,
          w: rect['w'] is num
              ? (rect['w'] as num).toDouble()
              : layout.windows[id]!.w,
          h: rect['h'] is num
              ? (rect['h'] as num).toDouble()
              : layout.windows[id]!.h,
        );
        layout.windows[id] = clampWindowRect(merged, id, viewportW, viewportH);
      }
    }
    return layout;
  } catch (_) {
    return layout;
  }
}

/// A null layout restores the responsive default on the next open.
Future<void> saveLayout(WorkspaceLayout? layout) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (layout == null) {
      await prefs.remove(kEditWorkspaceStorageKey);
      return;
    }
    await prefs.setString(
      kEditWorkspaceStorageKey,
      jsonEncode(<String, Object?>{
        'cover': {'x': layout.cover.x, 'y': layout.cover.y},
        'windows': {
          for (final e in layout.windows.entries) e.key: e.value.toJson(),
        },
      }),
    );
  } catch (_) {
    // Keep the current layout in memory if persistence is unavailable.
  }
}
