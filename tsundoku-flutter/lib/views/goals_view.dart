/// Displays yearly goals and lets the user create, edit or remove them.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../features/goals/create_goal_modal.dart';
import '../features/goals/goal_year.dart';
import '../shared/api/api.dart';
import '../shared/api/server_session.dart';
import '../shared/i18n/index.dart';
import '../shared/ui/modal.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/dtos.dart';
import '../shared/ui/confirm_dialog.dart';
import '../shared/ui/toast.dart';
import '../widgets/goals/goal_card.dart';

class GoalsView extends ConsumerStatefulWidget {
  final int refreshKey;
  final ValueChanged<String> onOpenMedia;
  final VoidCallback onMediaChanged;

  const GoalsView({
    super.key,
    required this.refreshKey,
    required this.onOpenMedia,
    required this.onMediaChanged,
  });

  @override
  ConsumerState<GoalsView> createState() => _GoalsViewState();
}

class _GoalsViewState extends ConsumerState<GoalsView>
    with ServerDataState<GoalsView> {
  int _year = DateTime.now().year.clamp(firstGoalYear, lastGoalYear);

  List<int> get _years => [
    if (_year > firstGoalYear) _year - 1,
    _year,
    if (_year < lastGoalYear) _year + 1,
  ];

  List<GoalDto> _goals = const [];
  bool _loading = true;
  Object? _loadError;
  bool _isEditorOpen = false;
  GoalDto? _editing;

  int _requestSequence = 0;
  int _lastLoadedYear = -1;
  int _lastLoadedRefreshKey = -1;

  @override
  void initState() {
    super.initState();
    _checkAndLoad();
  }

  @override
  void didUpdateWidget(covariant GoalsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) {
      _checkAndLoad();
    }
  }

  Future<void> _pickYear() async {
    final year = await showDialog<int>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 360,
          height: 320,
          child: YearPicker(
            firstDate: DateTime(firstGoalYear),
            lastDate: DateTime(lastGoalYear),
            selectedDate: DateTime(_year),
            onChanged: (date) => Navigator.of(context).pop(date.year),
          ),
        ),
      ),
    );
    if (year != null && isCurrentServerData) _selectYear(year);
  }

  void _selectYear(int year) {
    if (_year != year) {
      setState(() {
        _year = year;
        _goals = const [];
      });
    }
    _checkAndLoad();
  }

  void _checkAndLoad({bool refresh = false}) {
    if (!refresh &&
        _year == _lastLoadedYear &&
        widget.refreshKey == _lastLoadedRefreshKey) {
      return;
    }
    _lastLoadedYear = _year;
    _lastLoadedRefreshKey = widget.refreshKey;
    _loadGoals(++_requestSequence, _year);
  }

  Future<void> _loadGoals(int sequence, int targetYear) async {
    setState(() {
      _loading = _goals.isEmpty;
      _loadError = null;
    });

    try {
      final loaded = await ref.read(apiClientProvider).getGoals(targetYear);
      if (!isCurrentServerData) return;
      if (sequence == _requestSequence) {
        setState(() {
          _goals = loaded;
          _loading = false;
        });
      }
    } catch (error) {
      if (!isCurrentServerData) return;
      if (sequence == _requestSequence) {
        setState(() {
          _loadError = error;
          _loading = false;
        });
      }
    }
  }

  int get _completedCount => _goals.where((g) => g.isCompleted).length;

  int get _totalStepsTarget =>
      _goals.fold<int>(0, (sum, g) => sum + math.max(0, g.targetCount));

  int get _totalStepsCurrent => _goals.fold<int>(
    0,
    (sum, g) =>
        sum + (g.targetCount > 0 ? g.currentCount.clamp(0, g.targetCount) : 0),
  );

  int get _overallPercent => _totalStepsTarget > 0
      ? ((_totalStepsCurrent / _totalStepsTarget) * 100).round()
      : 0;

  Future<void> _removeGoal(GoalDto goal) async {
    final t = ref.read(tProvider);
    final confirmed = await confirmAction(
      ref,
      ConfirmRequest(
        key: 'delete-goal',
        title: t.goals.deleteConfirm(title: goal.title),
        confirmLabel: t.goals.confirmDeleteBtn,
        danger: true,
      ),
    );
    if (!confirmed || !isCurrentServerData) return;

    final sequence = _requestSequence;
    final prevGoals = _goals;
    setState(() => _goals = _goals.where((g) => g.id != goal.id).toList());
    try {
      await ref.read(apiClientProvider).deleteGoal(goal.id);
      if (!isCurrentServerData) return;
      showToast(
        ref,
        ToastOptions(title: t.goals.deleted, description: t.toast.descDeleted),
      );
    } catch (_) {
      if (!isCurrentServerData) return;
      if (sequence == _requestSequence) {
        setState(() => _goals = prevGoals);
      }
      showToast(
        ref,
        ToastOptions(
          title: t.errors.unexpected,
          description: t.toast.descRetry,
          type: ToastType.error,
        ),
      );
    }
  }

  void _onGoalSaved(GoalDto goal) {
    if (!isCurrentServerData) return;
    final sequence = ++_requestSequence;
    setState(() {
      if (_year != goal.year) _goals = const [];
      _year = goal.year;
      _loading = _goals.isEmpty;
      _loadError = null;
    });
    widget.onMediaChanged();
    // The parent normally changes refreshKey. Avoid a second GET in that case.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isCurrentServerData && sequence == _requestSequence) {
        _checkAndLoad(refresh: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final tokens = Theme.of(context).extension<TsundokuTheme>()!;

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Top Bar: Ring summary + Year switcher + Create button ──
            _buildTopBar(t, tokens),
            const SizedBox(height: 24),

            // ── Content: Error / Empty / Grid ──────────────────────────
            if (_loadError != null)
              _buildErrorBox(t)
            else if (_goals.isEmpty && !_loading)
              _buildEmptyBox(t, tokens)
            else
              _buildGoalsGrid(t),
          ],
        ),

        // ── Modal ──────────────────────────────────────────────────
        TsundokuOverlayModal(
          isOpen: _isEditorOpen,
          modal: CreateGoalModal(
            isOpen: _isEditorOpen,
            year: _year,
            initialGoal: _editing,
            onClose: () => setState(() {
              _isEditorOpen = false;
              _editing = null;
            }),
            onCreated: _onGoalSaved,
          ),
        ),
      ],
    );
  }

  Widget _buildTopBar(Translations t, TsundokuTheme tokens) {
    final percent = _overallPercent;
    final done = _completedCount;
    final total = _goals.length;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 16,
      children: [
        // Left: Summary ring + text
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _GoalSummaryRing(percent: percent),
            const SizedBox(width: 16),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.goals.summaryOf(done: done, total: total),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _goals.isEmpty
                        ? t.goals.overallProgress
                        : t.goals.stepsSummary(
                            current: _totalStepsCurrent,
                            target: _totalStepsTarget,
                            percent: percent,
                          ),
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // Right: Year buttons + Create button
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            // Year switcher
            Container(
              decoration: BoxDecoration(
                color: tokens.bgElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withAlpha(20)),
              ),
              child: Wrap(
                children: _years.map((y) {
                  final isSelected = _year == y;
                  final button = InkWell(
                    onTap: isSelected ? _pickYear : () => _selectYear(y),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? tokens.accentBright.withAlpha(
                                51,
                              ) // bg-accent-bright/20
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        y.toString(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected
                              ? const Color(0xFFA5B4FC)
                              : tokens.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  );
                  return isSelected
                      ? Tooltip(message: t.goalsFlow.chooseYear, child: button)
                      : button;
                }).toList(),
              ),
            ),

            // Create button
            ElevatedButton.icon(
              onPressed: () => setState(() => _isEditorOpen = true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF5446CF),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: const Color(0xFF818CF8).withAlpha(102),
                  ),
                ),
              ),
              icon: const Icon(LucideIcons.trophy, size: 16),
              label: Text(
                t.goals.createGoal,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildErrorBox(Translations t) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFB7185).withAlpha(26), // rose-400/10
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFB7185).withAlpha(64)),
      ),
      child: Row(
        children: [
          const Text(
            '!',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFFFECDD3),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t.goals.loadFailed,
              style: const TextStyle(fontSize: 12, color: Color(0xFFFECDD3)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyBox(Translations t, TsundokuTheme tokens) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: tokens.bgCard.withAlpha(128),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white.withAlpha(26),
          style: BorderStyle.solid,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        t.goals.empty,
        style: TextStyle(fontSize: 14, color: tokens.textMuted),
      ),
    );
  }

  Widget _buildGoalsGrid(Translations t) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount =
            width >=
                1280 // xl:grid-cols-3
            ? 3
            : width >=
                  768 // md:grid-cols-2
            ? 2
            : 1;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _goals.length; i += crossAxisCount) ...[
              if (i > 0) const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < crossAxisCount; c++) ...[
                      if (c > 0) const SizedBox(width: 16),
                      if (i + c < _goals.length)
                        Expanded(
                          child: GoalCard(
                            goal: _goals[i + c],
                            onOpenMedia: widget.onOpenMedia,
                            onEdit: (goal) => setState(() {
                              _editing = goal;
                              _isEditorOpen = true;
                            }),
                            onDelete: (g) => _removeGoal(g),
                          ),
                        )
                      else
                        const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

// ── Radial Progress Summary Ring ─────────────────────────────────────────────
class _GoalSummaryRing extends StatelessWidget {
  final int percent;

  const _GoalSummaryRing({required this.percent});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 80,
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(80, 80),
            painter: _RingPainter(percent: percent),
          ),
          Text(
            '$percent%',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final int percent;

  _RingPainter({required this.percent});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const radius = 34.0;
    const strokeWidth = 7.0;

    final trackPaint = Paint()
      ..color = const Color(0xFF2A3040)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    if (percent > 0) {
      final sweepAngle = (percent / 100.0) * 2 * math.pi;
      final progressPaint = Paint()
        ..color = const Color(0xFF818CF8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.percent != percent;
}
