///
/// Drag by the title bar and resize from the bottom-right handle. Dragging leaves body inputs available.
library;

import 'dart:math' as math;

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

/// Collapsed height is the title bar height.
const double _headerH = 40;

/// Animate collapse only; interactive resizing applies immediately.
const Duration _heightTransition = Duration(milliseconds: 220);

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
          duration: _resizing ? Duration.zero : _heightTransition,
          curve: const Cubic(0.16, 1, 0.3, 1),
          height: collapsed ? _headerH : widget.rect.h,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12), // rounded-xl
            border: Border.all(
              color: widget.highlighted
                  ? th.accent.withAlpha(153) // border-accent/60
                  : Colors.white.withAlpha(20), // border-white/[0.08]
            ),
            color: const Color(0xF212151C), // bg-[#12151c]/95
            boxShadow: const [
              BoxShadow(
                color: Color(0x80000000), // shadow-2xl shadow-black/50
                blurRadius: 25,
                offset: Offset(0, 10),
              ),
            ],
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
                    onPanStart: (details) {
                      _startDrag(false, details.globalPosition);
                    },
                    onPanUpdate: (details) =>
                        _handleMove(details.globalPosition),
                    onPanEnd: (_) => _finishDrag(),
                    onPanCancel: () => _finishDrag(),
                    child: Container(
                      // Subtract the border from the available height to keep the outer size stable.
                      height: _headerH - 2,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: Colors.white.withAlpha(15),
                          ), // white/[0.06]
                        ),
                        color: Colors.white.withAlpha(8), // bg-white/[0.03]
                      ),
                      child: Row(
                        children: [
                          const SizedBox(width: 12), // px-3
                          Container(
                            width: 24, // size-6
                            height: 24,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                6,
                              ), // rounded-md
                              color: Colors.white.withAlpha(
                                13,
                              ), // bg-white/[0.05]
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              widget.icon,
                              size: 15,
                              color: th.accentSoft,
                            ),
                          ),
                          const SizedBox(width: 8), // gap-2
                          Expanded(
                            child: Text(
                              widget.title.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12, // text-xs
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.68, // tracking-[0.14em]
                                color: th.textPrimary,
                              ),
                            ),
                          ),
                          if (widget.count != null && widget.count! > 0) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ), // px-2 py-0.5
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: Colors.white.withAlpha(
                                  15,
                                ), // bg-white/[0.06]
                              ),
                              child: Text(
                                '${widget.count}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFCBD5E1), // slate-300
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          // Handle collapse without starting a drag on the title bar.
                          Semantics(
                            label: collapsed
                                ? t.createModal.workspaceWindow.expand
                                : t.createModal.workspaceWindow.collapse,
                            button: true,
                            child: GestureDetector(
                              onTap: () =>
                                  widget.onCollapsedChange?.call(!collapsed),
                              child: SizedBox(
                                width: 24, // size-6
                                height: 24,
                                child: AnimatedRotation(
                                  turns: collapsed ? 0.5 : 0, // rotate-180
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(
                                    LucideIcons.chevronUp,
                                    size: 14,
                                    color: th.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12), // px-3
                        ],
                      ),
                    ),
                  ),
                  // --------------------------------------------------------
                  // Keep the body mounted so collapse preserves its state.
                  // --------------------------------------------------------
                  Expanded(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      opacity: collapsed ? 0 : 1,
                      child: IgnorePointer(
                        ignoring: collapsed, // inert={collapsed}
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (_) => widget.onFront(),
                          child: TsundokuSmoothScrollView(
                            padding: const EdgeInsets.all(12),
                            child: widget.child,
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
                        painter: _ResizeGripPainter(
                          color: th.textMuted.withAlpha(153), // text-muted/60
                        ),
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
