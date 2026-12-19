/// Stacks notifications and pauses the countdown during pointer or keyboard interaction.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_theme.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/toast.dart';
import '../../shared/ui/tsundoku_scroll.dart';

/// Grace window after the pointer leaves: the countdown stays frozen for
/// exactly 1s and only then smoothly resumes (a re-enter cancels it).
const int _graceMs = 1000;

const Duration _frameStep = Duration(milliseconds: 16); // ≈ 60fps rAF

class _TimerState {
  bool focused = false;
  int elapsed = 0;
  int? last;
  int? grace;
}

class ToastContainer extends ConsumerStatefulWidget {
  const ToastContainer({super.key});

  @override
  ConsumerState<ToastContainer> createState() => _ToastContainerState();
}

class _ToastContainerState extends ConsumerState<ToastContainer> {
  final Set<String> _expanded = <String>{};
  final Set<String> _hovered = <String>{};

  // The border and auto-dismiss share one clock, including the hover pause.

  final Map<String, _TimerState> _timers = <String, _TimerState>{};
  final Map<String, ValueNotifier<double>> _progressNotifiers =
      <String, ValueNotifier<double>>{};
  Timer? _clock;

  bool _hasButtons(ToastItem toast) =>
      toast.showOk || toast.undo != null || toast.actions.isNotEmpty;

  void _startTimer(ToastItem toast) {
    if (toast.durationMs <= 0) return;
    _timers.putIfAbsent(toast.id, () => _TimerState());
    _progressNotifiers.putIfAbsent(toast.id, () => ValueNotifier<double>(1.0));
    _ensureClock();
  }

  void _stopTimer(String id) {
    _timers.remove(id);
    final notifier = _progressNotifiers.remove(id);
    notifier?.dispose();
  }

  void _focusCard(String id, bool focused) {
    final timer = _timers[id];
    if (timer == null) return;
    timer.focused = focused;
    timer.grace = focused ? null : _graceMs;
  }

  void _tick() {
    final now = clock.now().millisecondsSinceEpoch;
    final toasts = ref.read(toastStoreProvider);
    var active = false;
    for (final toast in toasts) {
      final timer = _timers[toast.id];
      if (timer == null) continue;

      if (timer.last == null) {
        timer.last = now;
        active = true;
        continue;
      }

      final dt = now - timer.last!;
      timer.last = now;
      if (timer.focused ||
          _hovered.contains(toast.id) ||
          _expanded.contains(toast.id)) {
        timer.grace = null; // back on the card: any pending grace is cancelled
      } else if (timer.grace != null) {
        timer.grace = timer.grace! - dt;
        if (timer.grace! <= 0) timer.grace = null; // grace over → resume
      } else {
        timer.elapsed += dt;
      }

      final remaining = (1 - timer.elapsed / toast.durationMs)
          .clamp(0.0, 1.0)
          .toDouble();
      final notifier = _progressNotifiers[toast.id];
      if (notifier != null && notifier.value != remaining) {
        notifier.value = remaining;
      }
      if (remaining <= 0) {
        // Auto-expiry: dismiss without onClose, which stays reserved for X.
        ref.read(toastStoreProvider.notifier).dismiss(toast.id);
        _stopTimer(toast.id);
        continue;
      }
      active = true;
    }
    // Drop clocks of toasts removed through dismissToast (buttons, X).
    for (final id in _timers.keys.toList()) {
      if (!toasts.any((t) => t.id == id)) _stopTimer(id);
    }
    // Cancel the countdown timer as soon as the last active toast is gone.
    if (!active) {
      _clock?.cancel();
      _clock = null;
    }
  }

  void _ensureClock() {
    _clock ??= Timer.periodic(_frameStep, (_) => _tick());
  }

  @override
  void dispose() {
    _clock?.cancel();
    for (final n in _progressNotifiers.values) {
      n.dispose();
    }
    _progressNotifiers.clear();
    super.dispose();
  }

  void _enterCard(ToastItem toast) {
    _hovered.add(toast.id);
    final timer = _timers[toast.id];
    if (timer != null) timer.grace = null; // return cancels pending resume
  }

  void _leaveCard(ToastItem toast) {
    _hovered.remove(toast.id);
    final timer = _timers[toast.id];
    // While expanded the clock stays frozen; otherwise hold exactly 1s.
    if (timer != null && !_expanded.contains(toast.id)) {
      timer.grace = _graceMs;
    }
  }

  void _toggleExpanded(ToastItem toast) {
    setState(() {
      if (_expanded.contains(toast.id)) {
        _expanded.remove(toast.id);
      } else {
        _expanded.add(toast.id);
      }
    });
  }

  void _close(ToastItem toast) {
    toast.onClose?.call();
    _stopTimer(toast.id);
    dismissToast(ref, toast.id);
  }

  void _runAction(ToastItem toast, void Function() onClick) {
    // The profile or a pending promotion can change before the next frame.
    if (!ref.read(toastStoreProvider).contains(toast)) return;
    _stopTimer(toast.id);
    dismissToast(ref, toast.id);
    onClick();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final toasts = ref.watch(toastStoreProvider);

    // Resume the countdown after a short grace period when the pointer leaves.
    final ids = <String>{};
    for (final toast in toasts) {
      ids.add(toast.id);
      _startTimer(toast);
    }
    for (final id in _timers.keys.toList()) {
      if (!ids.contains(id)) _stopTimer(id);
    }

    _expanded.retainAll(ids);
    _hovered.retainAll(ids);
    if (toasts.isEmpty) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        // fixed right-5 bottom-5 = 1.25rem = 20px
        padding: const EdgeInsets.only(right: 20, bottom: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420, // w-[420px]
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final toast in toasts)
                Focus(
                  key: ValueKey(toast.id),
                  canRequestFocus: false,
                  onFocusChange: (value) => _focusCard(toast.id, value),
                  child: _ToastCard(
                    toast: toast,
                    t: t,
                    isExpanded: _expanded.contains(toast.id),
                    progressListenable: _progressNotifiers[toast.id],
                    hasButtons: _hasButtons(toast),
                    onEnter: () => _enterCard(toast),
                    onLeave: () => _leaveCard(toast),
                    onToggle: () => _toggleExpanded(toast),
                    onClose: () => _close(toast),
                    onRunAction: (action) => _runAction(toast, action),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData? _actionIcon(String actionId) {
  switch (actionId) {
    case 'keepStatus':
      return LucideIcons.tag;
    default:
      return null;
  }
}

class _ToastCard extends StatelessWidget {
  final ToastItem toast;
  final Translations t;
  final bool isExpanded;
  final ValueListenable<double>? progressListenable;
  final bool hasButtons;
  final VoidCallback onEnter;
  final VoidCallback onLeave;
  final VoidCallback onToggle;
  final VoidCallback onClose;
  final void Function(void Function() onClick) onRunAction;

  const _ToastCard({
    required this.toast,
    required this.t,
    required this.isExpanded,
    required this.progressListenable,
    required this.hasButtons,
    required this.onEnter,
    required this.onLeave,
    required this.onToggle,
    required this.onClose,
    required this.onRunAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final (accent, statusIcon) = switch (toast.type) {
      ToastType.error => (theme.dangerText, LucideIcons.circleAlert),
      ToastType.success => (
        TsundokuPalette.successLine,
        LucideIcons.circleCheck,
      ),
      ToastType.warning => (theme.warningText, LucideIcons.triangleAlert),
      ToastType.info => (theme.accentSoft, LucideIcons.info),
    };
    final headerButtonStyle = IconButton.styleFrom(
      foregroundColor: theme.textSecondary,
      overlayColor: theme.bgHover,
      padding: EdgeInsets.zero,
      minimumSize: const Size.square(24),
      maximumSize: const Size.square(24),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: MouseRegion(
        onEnter: (_) => onEnter(),
        onExit: (_) => onLeave(),
        child: CustomPaint(
          foregroundPainter: _ToastBorderPainter(
            track: theme.borderStrong,
            accent: accent,
            progress: progressListenable,
          ),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.bgCard.withValues(alpha: .95),
              borderRadius: BorderRadius.circular(TsundokuPalette.radiusBox),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x80000000),
                  offset: Offset(0, 25),
                  blurRadius: 50,
                  spreadRadius: -12,
                ),
                BoxShadow(
                  color: Color(0x66000000),
                  offset: Offset(0, 8),
                  blurRadius: 20,
                  spreadRadius: -6,
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: accent.withValues(alpha: .3)),
                      ),
                      child: Icon(statusIcon, size: 16, color: accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        toast.title,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.375,
                          fontWeight: FontWeight.w600,
                          color: theme.textPrimary,
                        ),
                      ),
                    ),
                    if (!isExpanded && hasButtons)
                      _CompactButtons(
                        toast: toast,
                        t: t,
                        onRunAction: onRunAction,
                      ),
                    const SizedBox(width: 4),
                    IconButton(
                      style: headerButtonStyle,
                      tooltip: isExpanded ? t.toast.collapse : t.toast.expand,
                      onPressed: onToggle,
                      icon: Icon(
                        isExpanded
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 16,
                      ),
                    ),
                    IconButton(
                      style: headerButtonStyle,
                      tooltip: t.toast.close,
                      onPressed: onClose,
                      icon: const Icon(LucideIcons.x, size: 16),
                    ),
                  ],
                ),
                // Expansion grows upward from the bottom of the toast stack.
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  curve: const Cubic(0.16, 1, 0.3, 1),
                  alignment: Alignment.bottomCenter,
                  child: isExpanded
                      ? _ExpandedBody(
                          toast: toast,
                          t: t,
                          hasButtons: hasButtons,
                          onRunAction: onRunAction,
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact icon row: undo / actions / OK (collapses into the expanded footer).
class _CompactButtons extends StatelessWidget {
  final ToastItem toast;
  final Translations t;
  final void Function(void Function() onClick) onRunAction;

  const _CompactButtons({
    required this.toast,
    required this.t,
    required this.onRunAction,
  });

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[];
    final undo = toast.undo;
    if (undo != null) {
      buttons.add(
        _SquareButton(
          size: 28,
          semanticLabel: t.toast.undo,
          icon: LucideIcons.rotateCw, // RotateCcw size={14}
          iconSize: 14,
          onPressed: () => onRunAction(undo),
        ),
      );
    }
    for (final action in toast.actions) {
      final icon = _actionIcon(action.id);
      buttons.add(
        _SquareButton(
          size: 28,
          semanticLabel: action.label,
          icon: icon,
          iconSize: 14,
          letterFallback: icon == null ? action.label.characters.first : null,
          onPressed: () => onRunAction(action.onClick),
        ),
      );
    }
    if (toast.showOk) {
      buttons.add(
        _SquareButton(
          size: 28,
          semanticLabel: t.toast.ok,
          icon: LucideIcons.check, // Check size={15}
          iconSize: 15,
          background: const Color(0xFF4F46E5), // bg-indigo-600
          hoverBackground: const Color(0xFF6366F1), // hover:bg-indigo-500
          iconColor: Colors.white,
          onPressed: () => onRunAction(() {}),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final b in buttons) ...[
          if (buttons.first != b) const SizedBox(width: 6), // gap-1.5
          b,
        ],
      ],
    );
  }
}

/// Compact icons and expanded labels expose the same action to Tab and assistive tools.
class _ToastActionButton extends StatelessWidget {
  final String label;
  final double radius;
  final VoidCallback onPressed;
  final Widget child;

  const _ToastActionButton({
    required this.label,
    required this.radius,
    required this.onPressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: label,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: onPressed,
          child: ExcludeSemantics(
            child: Builder(
              builder: (context) => DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Focus.of(context).hasFocus
                      ? Border.all(
                          color: TsundokuTheme.of(context).textPrimary,
                          width: 2,
                        )
                      : null,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A compact toast action that can use a provider-specific background.
class _SquareButton extends StatefulWidget {
  final double size;
  final String semanticLabel;
  final IconData? icon;
  final double iconSize;
  final String? letterFallback;
  final Color? background;
  final Color? hoverBackground;
  final Color? iconColor;
  final VoidCallback onPressed;

  const _SquareButton({
    required this.size,
    required this.semanticLabel,
    required this.iconSize,
    required this.onPressed,
    this.icon,
    this.letterFallback,
    this.background,
    this.hoverBackground,
    this.iconColor,
  });

  @override
  State<_SquareButton> createState() => _SquareButtonState();
}

class _SquareButtonState extends State<_SquareButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hovered = _hovered;
    final bg = widget.background ?? Colors.white.withAlpha(13); // bg-white/5
    final hoverBg = widget.hoverBackground ?? Theme.of(context).hoverColor;
    final fg =
        widget.iconColor ??
        (hovered ? Colors.white : const Color(0xFFCBD5E1)); // text-slate-300

    return Tooltip(
      message: widget.semanticLabel,
      excludeFromSemantics: true,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: _ToastActionButton(
          label: widget.semanticLabel,
          radius: 8,
          onPressed: widget.onPressed,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: hovered ? hoverBg : bg,
              borderRadius: BorderRadius.circular(8), // rounded-lg
              border: Border.all(color: Colors.white.withAlpha(26)), // white/10
            ),
            child: Center(
              child: widget.icon != null
                  ? Icon(widget.icon, size: widget.iconSize, color: fg)
                  : Text(
                      widget.letterFallback ?? '',
                      style: TextStyle(
                        fontSize: 11, // text-[11px]
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedBody extends StatelessWidget {
  final ToastItem toast;
  final Translations t;
  final bool hasButtons;
  final void Function(void Function() onClick) onRunAction;

  const _ExpandedBody({
    required this.toast,
    required this.t,
    required this.hasButtons,
    required this.onRunAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8), // pt-2 (border-t white/5)
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0x0DFFFFFF)), // border-white/5
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160), // max-h-40
                child: TsundokuSmoothScrollView(
                  child: Text(
                    toast.description,
                    style: const TextStyle(
                      fontSize: 11, // text-[11px]
                      height: 1.625, // leading-relaxed
                      color: Color(0xFFCBD5E1), // text-slate-300
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (hasButtons) ...[
            const SizedBox(height: 8), // mt-2
            Wrap(
              spacing: 6, // gap-1.5
              runSpacing: 6,
              children: [
                if (toast.undo != null)
                  _PillButton(
                    label: t.toast.undo,
                    onPressed: () => onRunAction(toast.undo!),
                  ),
                for (final action in toast.actions)
                  _PillButton(
                    label: action.label,
                    onPressed: () => onRunAction(action.onClick),
                  ),
                if (toast.showOk)
                  _PillButton(
                    label: t.toast.ok,
                    filled: true, // bg-indigo-600
                    onPressed: () => onRunAction(() {}),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// A toast action with an accent fill for the primary action.
class _PillButton extends StatefulWidget {
  final String label;
  final bool filled;
  final VoidCallback onPressed;

  const _PillButton({
    required this.label,
    required this.onPressed,
    this.filled = false,
  });

  @override
  State<_PillButton> createState() => _PillButtonState();
}

class _PillButtonState extends State<_PillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _ToastActionButton(
        label: widget.label,
        radius: 6,
        onPressed: widget.onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 4,
          ), // px-2.5 py-1
          decoration: BoxDecoration(
            color: widget.filled
                ? (_hovered
                      ? const Color(0xFF6366F1) // hover:bg-indigo-500
                      : const Color(0xFF4F46E5)) // bg-indigo-600
                : (_hovered
                      ? Theme.of(context).hoverColor
                      : Colors.white.withAlpha(13)),
            borderRadius: BorderRadius.circular(6), // rounded-md
            border: widget.filled
                ? null
                : Border.all(color: Colors.white.withAlpha(26)), // white/10
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 11, // text-[11px]
              fontWeight: widget.filled ? FontWeight.w600 : FontWeight.w500,
              color: widget.filled
                  ? Colors.white
                  : (_hovered
                        ? Colors.white
                        : const Color(0xFFE2E8F0)), // text-slate-200
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the countdown on the same outline as the card, without relayout.
class _ToastBorderPainter extends CustomPainter {
  static const double _strokeWidth = 1.5;

  final Color track;
  final Color accent;
  final ValueListenable<double>? progress;

  _ToastBorderPainter({
    required this.track,
    required this.accent,
    required this.progress,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(_strokeWidth / 2);
    if (bounds.isEmpty) return;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          bounds,
          const Radius.circular(TsundokuPalette.radiusBox - _strokeWidth / 2),
        ),
      );
    canvas.drawPath(
      outline,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeWidth,
    );

    final remaining = progress?.value ?? 0;
    if (remaining <= 0) return;
    final metric = outline.computeMetrics().single;
    final segment = remaining >= 1
        ? outline
        : metric.extractPath(0, remaining * metric.length);
    canvas.drawPath(
      segment,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = _strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ToastBorderPainter oldDelegate) =>
      track != oldDelegate.track ||
      accent != oldDelegate.accent ||
      progress != oldDelegate.progress;
}
