/// Stacks notifications and pauses the countdown during pointer or keyboard interaction.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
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
        padding: const EdgeInsets.all(Workspace.inset),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420, // w-[420px]
          ),
          child: SingleChildScrollView(
            primary: false,
            reverse: true,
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
      ToastType.success => (theme.success, LucideIcons.circleCheck),
      ToastType.warning => (theme.warningText, LucideIcons.triangleAlert),
      ToastType.info => (theme.roles.info, LucideIcons.info),
    };
    final actions = <Widget>[];
    void addAction(
      String label,
      IconData? icon,
      VoidCallback run, {
      bool primary = false,
    }) {
      void invoke() => onRunAction(run);
      if (!isExpanded && icon != null) {
        actions.add(
          Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: IconButton(
              onPressed: invoke,
              icon: Icon(icon, semanticLabel: label, size: Workspace.icon),
            ),
          ),
        );
      } else {
        actions.add(
          primary
              ? FilledButton(onPressed: invoke, child: Text(label))
              : TextButton(onPressed: invoke, child: Text(label)),
        );
      }
    }

    if (toast.undo case final undo?) {
      addAction(t.toast.undo, LucideIcons.rotateCw, undo);
    }
    for (final action in toast.actions) {
      addAction(action.label, _actionIcon(action.id), action.onClick);
    }
    if (toast.showOk) {
      addAction(t.toast.ok, LucideIcons.check, () {}, primary: true);
    }

    return Padding(
      padding: const EdgeInsets.only(top: Workspace.related),
      child: MouseRegion(
        onEnter: (_) => onEnter(),
        onExit: (_) => onLeave(),
        child: CustomPaint(
          foregroundPainter: _ToastBorderPainter(
            track: theme.roles.line,
            // The icon carries severity. The perimeter only shows time left.
            accent: Color.alphaBlend(
              accent.withValues(alpha: .28),
              theme.bgOverlay,
            ),
            progress: theme.reducedMotion ? null : progressListenable,
          ),
          child: Material(
            color: theme.bgOverlay,
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
            animationDuration: Duration.zero,
            child: Padding(
              padding: EdgeInsets.all(theme.padding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(statusIcon, size: Workspace.icon, color: accent),
                      const SizedBox(width: Workspace.related),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            toast.title,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isExpanded ? t.toast.collapse : t.toast.expand,
                        onPressed: onToggle,
                        icon: Icon(
                          isExpanded
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: Workspace.iconSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: t.toast.close,
                        onPressed: onClose,
                        icon: const Icon(
                          LucideIcons.x,
                          size: Workspace.iconSmall,
                        ),
                      ),
                    ],
                  ),
                  if (toast.description.isNotEmpty)
                    AnimatedSize(
                      duration: theme.motion(Workspace.settle),
                      curve: Workspace.curve,
                      alignment: Alignment.bottomCenter,
                      child: isExpanded
                          ? ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 160),
                              child: TsundokuSmoothScrollView(
                                child: Text(
                                  toast.description,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: theme.textSecondary),
                                ),
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  if (hasButtons)
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: Workspace.related,
                      runSpacing: Workspace.related,
                      children: actions,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToastBorderPainter extends CustomPainter {
  static const double _strokeWidth = Workspace.hairline;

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
          const Radius.circular(Workspace.panelRadius - _strokeWidth / 2),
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
