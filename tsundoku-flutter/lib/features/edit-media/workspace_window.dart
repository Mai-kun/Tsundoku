///
/// Drag by the title bar and resize from the bottom-right handle. Dragging leaves body inputs available.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/edit-media/workspace_layout.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

/// Keep viewport margins in sync with the layout constraints.
const double _sideMargin = 16;
const double _topBar = 64;
const double _bottomMargin = 16;

/// Preserve a full collapse target even in compact touch mode.
double workspaceHeaderHeight(BuildContext context) {
  final target = TsundokuTheme.of(context).target(context);
  final title = MediaQuery.textScalerOf(context).scale(16) * 1.4;
  return math.max(40.0, math.max(target, title) + 2 * Workspace.hairline);
}

class WorkspaceWindow extends ConsumerStatefulWidget {
  final String id; // WorkspaceWindowId
  final String title;
  final IconData icon;
  final int? count;
  final WorkspaceRect rect;
  final double z;
  final bool highlighted;

  /// A collapsed window anchors its thread to the title bar.
  final bool collapsed;
  final ValueChanged<bool>? onCollapsedChange;
  final VoidCallback onFront;
  final ValueChanged<bool> onHoverChange;
  final ValueChanged<bool> onDragStateChange;
  final VoidCallback onSettled;
  final ValueChanged<WorkspaceRect> onRectChange;
  final double viewportW;
  final double viewportH;
  final Widget child;

  const WorkspaceWindow({
    super.key,
    required this.id,
    required this.title,
    required this.icon,
    required this.count,
    required this.rect,
    required this.z,
    required this.highlighted,
    required this.collapsed,
    required this.onCollapsedChange,
    required this.onFront,
    required this.onHoverChange,
    required this.onDragStateChange,
    required this.onSettled,
    required this.onRectChange,
    required this.viewportW,
    required this.viewportH,
    required this.child,
  });

  @override
  ConsumerState<WorkspaceWindow> createState() => _WorkspaceWindowState();
}

class _WorkspaceWindowState extends ConsumerState<WorkspaceWindow> {
  bool _resizing = false;
  ({bool resizing, Offset start, WorkspaceRect origin})? _drag;

  void _apply(WorkspaceRect next) => widget.onRectChange(next);

  void _startDrag(bool resizing, Offset global) {
    if (_drag != null) return;
    widget.onFront();
    widget.onDragStateChange(true);
    setState(() {
      _resizing = resizing;
      _drag = (resizing: resizing, start: global, origin: widget.rect);
    });
  }

  void _handleMove(Offset global) {
    final drag = _drag;
    if (drag == null) return;
    final min = minWindowSize(widget.id);
    final vw = widget.viewportW;
    final vh = widget.viewportH;
    final origin = drag.origin;
    final rect = widget.rect;
    if (!drag.resizing) {
      // Keep the window in the visible region during a drag.
      final x = (origin.x + (global.dx - drag.start.dx))
          .clamp(_sideMargin, math.max(vw - _sideMargin - rect.w, _sideMargin))
          .toDouble();
      final y = (origin.y + (global.dy - drag.start.dy))
          .clamp(_topBar, math.max(vh - _bottomMargin - rect.h, _topBar))
          .toDouble();
      _apply(WorkspaceRect(x: x, y: y, w: rect.w, h: rect.h));
    } else {
      _apply(
        WorkspaceRect(
          x: rect.x,
          y: rect.y,
          w: math.max(
            min.w,
            math.min(
              origin.w + (global.dx - drag.start.dx),
              vw - rect.x - _sideMargin,
            ),
          ),
          h: math.max(
            min.h,
            math.min(
              origin.h + (global.dy - drag.start.dy),
              vh - rect.y - _bottomMargin,
            ),
          ),
        ),
      );
    }
  }

  void _finishDrag() {
    if (_drag == null) return;
    setState(() {
      _drag = null;
      _resizing = false;
    });
    widget.onDragStateChange(false);
    widget.onSettled();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final collapsed = widget.collapsed;
    final headerHeight = workspaceHeaderHeight(context);
    final type = Theme.of(context).textTheme;

    return Positioned(
      left: widget.rect.x,
      top: widget.rect.y,
      width: widget.rect.w,
      child: MouseRegion(
        onEnter: (_) => widget.onHoverChange(true),
        onExit: (_) {
          if (_drag == null) widget.onHoverChange(false);
        },
        child: AnimatedContainer(
          // Apply live resize updates without animating height.
          duration: _resizing ? Duration.zero : th.motion(Workspace.settle),
          curve: Workspace.curve,
          height: collapsed ? headerHeight : widget.rect.h,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
            border: Border.all(
              color: widget.highlighted ? th.roles.ring : th.borderSubtle,
            ),
            color: th.bgElevated,
          ),
          child: Stack(
            children: [
              Column(
                children: [
                  // ----------------------------------------------------------
                  // ----------------------------------------------------------
                  // Use a pan recognizer so dragging continues after the pointer leaves the window.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (details) {
                      _startDrag(false, details.globalPosition);
                    },
                    onPanUpdate: (details) =>
                        _handleMove(details.globalPosition),
                    onPanEnd: (_) => _finishDrag(),
                    onPanCancel: () => _finishDrag(),
                    child: Container(
                      // Subtract the border from the available height to keep the outer size stable.
                      height: headerHeight - 2 * Workspace.hairline,
                      decoration: BoxDecoration(
                        color: th.bgSurface,
                        border: Border(
                          bottom: BorderSide(color: th.borderSubtle),
                        ),
                      ),
                      padding: const EdgeInsets.only(left: Workspace.field),
                      child: Row(
                        spacing: Workspace.related,
                        children: [
                          Icon(
                            widget.icon,
                            size: Workspace.iconSmall,
                            color: th.textMuted,
                          ),
                          Expanded(
                            child: Tooltip(
                              message: widget.title,
                              child: Semantics(
                                header: true,
                                child: Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: type.titleSmall,
                                ),
                              ),
                            ),
                          ),
                          if ((widget.count ?? 0) > 0)
                            Text('${widget.count}', style: type.labelMedium),
                          IconButton(
                            tooltip: collapsed
                                ? t.createModal.workspaceWindow.expand
                                : t.createModal.workspaceWindow.collapse,
                            onPressed: widget.onCollapsedChange == null
                                ? null
                                : () => widget.onCollapsedChange!(!collapsed),
                            icon: AnimatedRotation(
                              turns: collapsed ? 0.5 : 0,
                              duration: th.motion(Workspace.quick),
                              curve: Workspace.curve,
                              child: const Icon(LucideIcons.chevronUp),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Keep the body mounted so collapse preserves its state.
                  // --------------------------------------------------------
                  Expanded(
                    child: AnimatedOpacity(
                      duration: th.motion(Workspace.quick),
                      curve: Curves.easeOutCubic,
                      opacity: collapsed ? 0 : 1,
                      child: ExcludeFocus(
                        excluding: collapsed,
                        child: IgnorePointer(
                          ignoring: collapsed,
                          child: Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) => widget.onFront(),
                            child: TsundokuSmoothScrollView(
                              padding: EdgeInsets.all(th.padding),
                              child: widget.child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              // ------------------------------------------------------------
              // ------------------------------------------------------------
              if (!collapsed)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (details) {
                      _startDrag(true, details.globalPosition);
                    },
                    onPanUpdate: (details) =>
                        _handleMove(details.globalPosition),
                    onPanEnd: (_) => _finishDrag(),
                    onPanCancel: () => _finishDrag(),
                    child: SizedBox(
                      width: 20, // size-5
                      height: 20,
                      child: CustomPaint(
                        painter: _ResizeGripPainter(color: th.textMuted),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Paint the three diagonal strokes of the resize handle.
class _ResizeGripPainter extends CustomPainter {
  final Color color;

  const _ResizeGripPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (size.width > 0) canvas.scale(size.width / 20);
    final path = Path()
      ..moveTo(19, 7)
      ..lineTo(7, 19)
      ..moveTo(19, 12)
      ..lineTo(12, 19)
      ..moveTo(19, 17)
      ..lineTo(17, 19);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ResizeGripPainter oldDelegate) =>
      oldDelegate.color != color;
}
