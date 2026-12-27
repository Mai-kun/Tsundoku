/// Shows active jobs, pending reviews, and provider limits. The job connection lasts for the
/// widget lifetime.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/jobs_client.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/index.dart' show ApiRateLimitStatus;
import '../../shared/ui/button.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import 'job_cancellation_notice.dart';

class ActivityDropdown extends ConsumerStatefulWidget {
  final bool compact;
  const ActivityDropdown({super.key, this.compact = false});

  @override
  ConsumerState<ActivityDropdown> createState() => _ActivityDropdownState();
}

class _ActivityDropdownState extends ConsumerState<ActivityDropdown> {
  final OverlayPortalController _portal = OverlayPortalController();
  final GlobalKey _buttonKey = GlobalKey();

  List<ApiRateLimitStatus> _rateLimits = const <ApiRateLimitStatus>[];
  bool _rateLimitsRefreshing = false;
  Timer? _countdownTimer;
  Timer? _pollTimer;
  Timer? _hoverCloseTimer;

  Future<void> _refreshRateLimits() async {
    setState(() => _rateLimitsRefreshing = true);
    try {
      _rateLimits = await ref.read(apiClientProvider).getRateLimits();
    } catch (_) {
      // Ignore polling errors
    } finally {
      if (mounted) setState(() => _rateLimitsRefreshing = false);
    }
  }

  void _startRateLimitTracking() {
    unawaited(_refreshRateLimits());
    _stopRateLimitTracking();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_rateLimits.isEmpty) return;
      setState(() {
        _rateLimits = _rateLimits
            .map(
              (item) => ApiRateLimitStatus(
                provider: item.provider,
                remaining: item.remaining,
                limit: item.limit,
                resetSecondsRemaining: item.resetSecondsRemaining > 0
                    ? item.resetSecondsRemaining - 1
                    : 0,
                updatedAt: item.updatedAt,
              ),
            )
            .toList();
      });
    });

    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => unawaited(_refreshRateLimits()),
    );
  }

  void _stopRateLimitTracking() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _scheduleHoverClose() {
    _cancelHoverClose();
    _hoverCloseTimer = Timer(const Duration(milliseconds: 500), _hide);
  }

  void _cancelHoverClose() {
    _hoverCloseTimer?.cancel();
    _hoverCloseTimer = null;
  }

  void _toggle() {
    if (_portal.isShowing) {
      _hide();
    } else {
      PopoverCoordinator.instance.registerOpen(context, _hide);
      _portal.show();
      _startRateLimitTracking();
    }
  }

  void _hide() {
    PopoverCoordinator.instance.unregister(_hide);
    _cancelHoverClose();
    _stopRateLimitTracking();
    if (_portal.isShowing) _portal.hide();
  }

  void _openProcesses(JobsModalTab tab) {
    _hide();
    ref.read(jobsClientProvider.notifier).openModal(tab);
  }

  String _statusLabel(JobProgress job, Translations t) {
    switch (job.status) {
      case JobStatus.queued:
        return t.activity.queued;
      case JobStatus.completed:
        return t.activity.completed;
      case JobStatus.failed:
        return t.activity.failed;
      case JobStatus.unknown:
        return t.activity.unknownOutcome;
      case JobStatus.cancelled:
        return t.activity.cancelled;
      default:
        return runningJobStep(job, t);
    }
  }

  bool _isCancellable(JobProgress job) =>
      job.status == JobStatus.queued || job.status == JobStatus.running;

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_hide);
    _cancelHoverClose();
    _stopRateLimitTracking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final (activeCount, pendingCount) = ref.watch(
      jobsClientProvider.select(
        (s) => (s.jobs.where(isActiveJob).length, s.clarificationCount),
      ),
    );

    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (overlayContext) {
        if (!_portal.isShowing) return const SizedBox.shrink();
        final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) return const SizedBox.shrink();
        final buttonTop = box.localToGlobal(Offset.zero).dy;
        final buttonRight = box.localToGlobal(Offset(box.size.width, 0)).dx;
        final screen = MediaQuery.of(overlayContext);
        final top = buttonTop + box.size.height + Workspace.related;
        final maxWidth = (screen.size.width - Workspace.inset)
            .clamp(0.0, 384.0)
            .toDouble();
        final right = (screen.size.width - buttonRight)
            .clamp(Workspace.related, screen.size.width - maxWidth)
            .toDouble();

        return Positioned(
          top: top,
          right: right,
          width: maxWidth,
          child: MouseRegion(
            onEnter: (_) => _cancelHoverClose(),
            onExit: (_) {
              if (_portal.isShowing) _scheduleHoverClose();
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    (screen.size.height -
                            top -
                            screen.padding.bottom -
                            screen.viewInsets.bottom -
                            Workspace.related)
                        .clamp(0.0, 560.0)
                        .toDouble(),
              ),
              child: _Popover(state: this, t: t, th: th),
            ),
          ),
        );
      },
      child: MouseRegion(
        onEnter: (_) => _cancelHoverClose(),
        onExit: (_) {
          if (_portal.isShowing) _scheduleHoverClose();
        },
        child: _ActivityButton(
          key: _buttonKey,
          t: t,
          th: th,
          compact: widget.compact,
          activeCount: activeCount,
          pendingCount: pendingCount,
          onPressed: _toggle,
        ),
      ),
    );
  }
}

class _ActivityButton extends StatefulWidget {
  final Translations t;
  final TsundokuTheme th;
  final bool compact;
  final int activeCount;
  final int pendingCount;
  final VoidCallback onPressed;

  const _ActivityButton({
    super.key,
    required this.t,
    required this.th,
    required this.compact,
    required this.activeCount,
    required this.pendingCount,
    required this.onPressed,
  });

  bool get spinning => activeCount > 0 && !th.reducedMotion;

  @override
  State<_ActivityButton> createState() => _ActivityButtonState();
}

class _ActivityButtonState extends State<_ActivityButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3), // animate-[spin_3s_linear_infinite]
  );

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _spin.repeat();
  }

  @override
  void didUpdateWidget(_ActivityButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning == oldWidget.spinning) return;
    if (widget.spinning) {
      _spin.repeat();
    } else {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = widget.th;
    final hasActive = widget.activeCount > 0;
    final count = hasActive ? widget.activeCount : widget.pendingCount;
    final fill = hasActive ? th.accent : th.warning;
    final ink = fill.computeLuminance() > .179 ? Colors.black : Colors.white;
    final icon = Icon(
      LucideIcons.activity,
      size: Workspace.icon,
      color: th.textMuted,
    );
    return Tooltip(
      message: widget.t.activity.open,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          TsundokuButton(
            variant: ButtonVariant.ghost,
            size: ButtonSize.icon,
            iconOnly: true,
            onPressed: widget.onPressed,
            child: widget.spinning
                ? RotationTransition(turns: _spin, child: icon)
                : icon,
          ),
          if (count > 0)
            Positioned(
              top: -Workspace.tight,
              right: -Workspace.tight,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: Workspace.inset),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Workspace.tight,
                  ),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(Workspace.radius),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Popover extends ConsumerWidget {
  final _ActivityDropdownState state;
  final Translations t;
  final TsundokuTheme th;

  const _Popover({required this.state, required this.t, required this.th});

  String _statusLabel(JobProgress job) => state._statusLabel(job, t);
  bool _isCancellable(JobProgress job) => state._isCancellable(job);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(jobsClientProvider);
    final activeCount = jobs.jobs.where(isActiveJob).length;
    final pendingCount = jobs.clarificationCount;
    return Material(
      color: Colors.transparent,
      child: Container(
        width: 384, // sm:w-96
        constraints: const BoxConstraints(maxHeight: 560),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: th.bgOverlay,
          borderRadius: BorderRadius.circular(Workspace.panelRadius),
          border: Border.all(color: th.borderSubtle),
        ),
        child: TsundokuSmoothScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(th: th, t: t, activeCount: activeCount),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: th.motion(Workspace.settle),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: pendingCount > 0
                    ? Padding(
                        key: const ValueKey('pending-review'),
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TsundokuButton(
                          variant: ButtonVariant.primary,
                          child: Text(
                            t.backgroundJobs.pendingCount(count: pendingCount),
                          ),
                          onPressed: () =>
                              state._openProcesses(JobsModalTab.review),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('no-pending-review')),
              ),
              AnimatedSwitcher(
                duration: th.motion(Workspace.settle),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: jobs.jobs.isEmpty
                    ? Padding(
                        key: const ValueKey('empty-jobs'),
                        padding: const EdgeInsets.symmetric(
                          vertical: Workspace.related,
                          horizontal: 4,
                        ),
                        child: Column(
                          children: [
                            Text(
                              t.activity.empty,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: th.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t.activity.emptyHint,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: th.textMuted,
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        key: const ValueKey('jobs-list'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final job in jobs.jobs)
                            _JobCard(
                              job: job,
                              t: t,
                              th: th,
                              statusLabel: _statusLabel(job),
                              cancellable: _isCancellable(job),
                              cancellation: jobs.cancellations[job.jobId],
                              onCancel: () => unawaited(
                                state.ref
                                    .read(jobsClientProvider.notifier)
                                    .cancel(job.jobId),
                              ),
                            ),
                        ],
                      ),
              ),
              if (state._rateLimits.isNotEmpty)
                _RateLimitsSection(state: state, t: t, th: th),
              const SizedBox(height: 12),
              TsundokuButton(
                variant: ButtonVariant.primary,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      LucideIcons.panelsTopLeft,
                      size: Workspace.iconSmall,
                    ),
                    const SizedBox(width: Workspace.related),
                    Flexible(child: Text(t.backgroundJobs.openWindow)),
                  ],
                ),
                onPressed: () => state._openProcesses(JobsModalTab.jobs),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final TsundokuTheme th;
  final Translations t;
  final int activeCount;

  const _Header({required this.th, required this.t, required this.activeCount});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            t.activity.label,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (activeCount > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: th.roles.selected,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$activeCount',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: th.roles.link,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

class _JobCard extends StatelessWidget {
  final JobProgress job;
  final Translations t;
  final TsundokuTheme th;
  final String statusLabel;
  final bool cancellable;
  final JobCancellation? cancellation;
  final VoidCallback onCancel;

  const _JobCard({
    required this.job,
    required this.t,
    required this.th,
    required this.statusLabel,
    required this.cancellable,
    required this.cancellation,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = (job.progressPercent / 100).clamp(0.0, 1.0).toDouble();
    final title = jobDisplayTitle(job, t);

    return Container(
      margin: const EdgeInsets.only(bottom: Workspace.tight),
      padding: const EdgeInsets.symmetric(vertical: Workspace.related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis, // truncate
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: th.textPrimary,
                  ),
                ),
              ),
              if (cancellable && cancellation == null)
                IconButton(
                  tooltip: t.activity.cancelAria(title: title),
                  onPressed: onCancel,
                  icon: const Icon(LucideIcons.x, size: 14),
                  color: th.textMuted,
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Container(height: 4, color: th.roles.track),
                FractionallySizedBox(
                  widthFactor: fraction,
                  child: Container(height: 4, color: th.roles.progress),
                ),
              ],
            ),
          ),
          const SizedBox(height: Workspace.related),
          Row(
            children: [
              Expanded(
                child: Text(
                  job.errorMessage ?? statusLabel,
                  maxLines: job.status == JobStatus.unknown ? 3 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: job.status == JobStatus.failed
                        ? th.danger
                        : th.textMuted,
                  ),
                ),
              ),
              Text(
                '${job.progressPercent.round()}%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: th.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (cancellation case final request?)
            JobCancellationNotice(request: request, t: t, onRetry: onCancel),
        ],
      ),
    );
  }
}

/// The open popover refreshes limits every ten seconds and updates the countdown every
/// second.
class _RateLimitsSection extends StatelessWidget {
  final _ActivityDropdownState state;
  final Translations t;
  final TsundokuTheme th;

  const _RateLimitsSection({
    required this.state,
    required this.t,
    required this.th,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: Workspace.field),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: th.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.activity.rateLimitsTitle,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              _RefreshButton(
                t: t,
                refreshing: state._rateLimitsRefreshing,
                onRefresh: () => unawaited(state._refreshRateLimits()),
              ),
            ],
          ),
          const SizedBox(height: Workspace.tight),
          for (final limit in state._rateLimits)
            _RateLimitCard(limit: limit, t: t, th: th),
        ],
      ),
    );
  }
}

class _RefreshButton extends StatelessWidget {
  final Translations t;
  final bool refreshing;
  final VoidCallback onRefresh;
  const _RefreshButton({
    required this.t,
    required this.refreshing,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: t.activity.rateLimitsRefresh,
    onPressed: refreshing ? null : onRefresh,
    icon: refreshing && !TsundokuTheme.of(context).reducedMotion
        ? const SizedBox.square(
            dimension: Workspace.iconSmall,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(LucideIcons.rotateCw, size: Workspace.iconSmall),
  );
}

class _RateLimitCard extends StatelessWidget {
  final ApiRateLimitStatus limit;
  final Translations t;
  final TsundokuTheme th;

  const _RateLimitCard({
    required this.limit,
    required this.t,
    required this.th,
  });

  @override
  Widget build(BuildContext context) {
    if (limit.limit <= 0) {
      final isCoolingDown = limit.resetSecondsRemaining > 0;
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(vertical: Workspace.related),
        child: Row(
          children: [
            Expanded(
              child: Text(
                limit.provider,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: th.textPrimary,
                ),
              ),
            ),
            Flexible(
              child: Text(
                isCoolingDown
                    ? t.activity.resetInSeconds(
                        sec: limit.resetSecondsRemaining,
                      )
                    : t.activity.rateLimitsUnlimited,
                style: TextStyle(
                  fontSize: 12,
                  color: isCoolingDown ? th.warning : th.textMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final ratio = limit.limit > 0 ? limit.remaining / limit.limit : 0.0;
    final percent = (ratio * 100).round().clamp(0, 100);
    final barColor = limit.remaining <= 0
        ? th.danger
        : ratio < 0.3
        ? th.warning
        : th.success;

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(vertical: Workspace.related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  limit.provider,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: th.textPrimary,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  t.activity.remaining(
                    remaining: limit.remaining,
                    limit: limit.limit,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: th.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Workspace.related),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Container(height: 4, color: th.roles.track),
                FractionallySizedBox(
                  widthFactor: percent / 100,
                  alignment: Alignment.centerLeft,
                  child: Container(height: 4, color: barColor),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  limit.resetSecondsRemaining > 0
                      ? t.activity.resetInSeconds(
                          sec: limit.resetSecondsRemaining,
                        )
                      : t.activity.resetReady,
                  style: TextStyle(fontSize: 12, color: th.textMuted),
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 12,
                  color: th.textMuted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
