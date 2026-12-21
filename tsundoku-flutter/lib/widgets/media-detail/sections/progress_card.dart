library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../entities/media/model/media_labels.dart';
import '../../../shared/api/api.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/panel.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/utils/ui_settings.dart';

@visibleForTesting
DateTime Function() readingFinishClock = DateTime.now;

const int _segmentLimit = 36;
const List<int> _milestones = [25, 50, 75];

class ProgressCard extends ConsumerStatefulWidget {
  /// Section label: episodes / chapters / pages / hours.
  final String label;
  final int value;

  /// Localized counter text, when the value needs an inflected unit.
  final String? counterText;

  /// 0 means «unknown» (games): no bar, no time math.
  final int total;
  final double percent;

  /// Short unit after the total: ep. / ch. / pp. / h.
  final String unitShort;

  /// Caption verb for the consumed side: watched / read / played.
  final String doneLabel;
  final String remainLabel;

  final double? minsPerUnit;

  /// Singular noun for the pacing caption: episode / chapter / page.
  final String? unitNoun;
  final List<int> paceOptions;
  final int paceDefault;

  /// A null preference key disables pace persistence.
  final String? paceKind;
  final String startHint;
  final String? finishedAt;
  final String? totalTooltip;
  final Object? error;
  final void Function(int delta) onStep;
  final void Function(int value)? onCounterChange;

  const ProgressCard({
    super.key,
    required this.label,
    required this.value,
    this.counterText,
    required this.total,
    required this.percent,
    required this.unitShort,
    required this.doneLabel,
    required this.remainLabel,
    this.minsPerUnit,
    this.unitNoun,
    required this.paceOptions,
    this.paceDefault = 1,
    this.paceKind,
    required this.startHint,
    this.finishedAt,
    this.totalTooltip,
    required this.error,
    required this.onStep,
    this.onCounterChange,
  });

  @override
  ConsumerState<ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends ConsumerState<ProgressCard> {
  late int _pace = widget.paceKind == null
      ? widget.paceDefault
      : ref
            .read(uiSettingsProvider.notifier)
            .paceFor(widget.paceKind!, widget.paceDefault);

  bool _isEditing = false;
  Offset _dragOrigin = Offset.zero;
  bool _scrubbing = false;

  double get _pct => math.min(100, math.max(0, widget.percent));
  bool get _isCompleted => widget.total > 0 && widget.value >= widget.total;
  bool get _isEmpty => widget.value == 0 && !_isCompleted;
  bool get _segmented => widget.total > 0 && widget.total <= _segmentLimit;
  int get _remainingUnits => math.max(0, widget.total - widget.value);

  int get _watchedMinutes =>
      widget.minsPerUnit != null && widget.minsPerUnit! > 0
      ? (widget.value * widget.minsPerUnit!).round()
      : 0;
  int get _totalMinutes =>
      widget.minsPerUnit != null && widget.minsPerUnit! > 0 && widget.total > 0
      ? (widget.total * widget.minsPerUnit!).round()
      : 0;
  int get _remainingMinutes =>
      widget.minsPerUnit != null && widget.minsPerUnit! > 0
      ? (_remainingUnits * widget.minsPerUnit!).round()
      : 0;

  int? get _daysAtPace => (_pace > 0 && _remainingUnits > 0)
      ? (_remainingUnits / _pace).ceil()
      : null;

  String? _finishEstimate(Translations t, Locale locale) {
    final days = _daysAtPace;
    if (days == null) return null;
    final date = readingFinishClock().add(Duration(days: days));
    initializeDateFormatting(locale.wire, null);
    final label = DateFormat('d MMMM', locale.wire).format(date);
    return t.progress.finishAt(date: label, days: days);
  }

  String _doneCaption(Translations t, Locale locale) {
    if (widget.minsPerUnit != null && widget.minsPerUnit! > 0) {
      return t.progress.doneMinutes(
        verb: widget.doneLabel,
        minutes: formatNumber(_watchedMinutes, locale),
      );
    }
    final caption =
        '${widget.doneLabel} ${formatNumber(widget.value, locale)} ${widget.unitShort}';
    return caption.trim();
  }

  String? _unitDurationCaption(Translations t, Locale locale) {
    final minsPerUnit = widget.minsPerUnit;
    if (minsPerUnit == null ||
        minsPerUnit <= 0 ||
        widget.unitNoun == null ||
        widget.total <= 0) {
      return null;
    }
    final mins = t.progress.minutesValue(minutes: minsPerUnit.round());
    return t.progress.unitAndTotalDuration(
      noun: widget.unitNoun!,
      unitDuration: mins,
      totalDuration: _formatDuration(_totalMinutes, t),
    );
  }

  String? _finishedDateLabel(Locale locale) {
    final finishedAt = widget.finishedAt;
    if (finishedAt == null || finishedAt.isEmpty) return null;
    final date = DateTime.tryParse(finishedAt);
    if (date == null) return null;
    initializeDateFormatting(locale.wire, null);
    return DateFormat('d MMM y', locale.wire).format(date);
  }

  String _formatDuration(int minutes, Translations t) {
    final hours = minutes ~/ 60;
    final mins = (minutes % 60).round();
    if (hours > 0 && mins > 0) {
      return t.progress.durationHM(hours: hours, minutes: mins);
    }
    if (hours > 0) return t.progress.durationH(hours: hours);
    return t.progress.durationM(minutes: mins);
  }

  void _applyValue(int nextVal) {
    final clamped = math.max(
      0,
      widget.total > 0 ? math.min(nextVal, widget.total) : nextVal,
    );
    if (clamped == widget.value) return;
    if (widget.onCounterChange != null) {
      widget.onCounterChange!(clamped);
    } else {
      widget.onStep(clamped - widget.value);
    }
  }

  void _startEditing() {
    setState(() => _isEditing = true);
  }

  void _commitEditing(String editValue) {
    if (!_isEditing) return;
    setState(() => _isEditing = false);
    final parsed = int.tryParse(editValue);
    if (parsed != null) {
      _applyValue(parsed);
    }
  }

  int _valueFromPointer(double barWidth, double dx) {
    if (barWidth <= 0 || widget.total <= 0) return widget.value;
    final x = dx.clamp(0.0, barWidth);
    final ratio = x / barWidth;
    return (ratio * widget.total).round();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final locale = ref.watch(i18nProvider);
    final type = Theme.of(context).textTheme;
    final isCompleted = _isCompleted;

    final errorText = widget.error != null
        ? errorMessage(widget.error!, locale)
        : null;
    final finishEstimate = _finishEstimate(t, locale);
    final unitDurationCaption = _unitDurationCaption(t, locale);
    final finishedDateLabel = _finishedDateLabel(locale);

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Workspace.related,
            children: [
              Semantics(
                header: true,
                child: Text(widget.label, style: type.titleMedium),
              ),
              if (isCompleted)
                Wrap(
                  spacing: Workspace.tight,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      LucideIcons.check,
                      size: Workspace.iconSmall,
                      color: th.success,
                    ),
                    Text(
                      t.progress.completedBadge,
                      style: type.labelMedium?.copyWith(color: th.success),
                    ),
                  ],
                ),
              if (widget.total > 0)
                Text('${_pct.round()}%', style: type.labelLarge),
            ],
          ),
          const SizedBox(height: Workspace.related),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: Workspace.related,
                children: [
                  if (_isEditing)
                    _EditValueField(
                      value: widget.value,
                      total: widget.total,
                      onCommit: _commitEditing,
                      onCancel: () => setState(() => _isEditing = false),
                    )
                  else
                    _ProgressCounter(
                      value: widget.value,
                      text:
                          widget.counterText ??
                          formatNumber(widget.value, locale),
                      title: t.progress.manualInputTitle,
                      onTap: _startEditing,
                    ),
                  if (widget.total > 0)
                    Tooltip(
                      message: widget.totalTooltip ?? '',
                      child: Text(
                        '/ ${formatNumber(widget.total, locale)} ${widget.unitShort}',
                        style: type.bodyMedium?.copyWith(color: th.textMuted),
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: Workspace.related,
                runSpacing: Workspace.related,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!_isEmpty)
                    OutlinedButton(
                      onPressed: widget.value <= 0
                          ? null
                          : () => widget.onStep(-1),
                      child: Text('-1', semanticsLabel: t.card.decrement),
                    ),
                  if (!isCompleted)
                    TsundokuButton(
                      variant: ButtonVariant.primary,
                      detailAction: true,
                      onPressed: () => widget.onStep(1),
                      child: Text(_isEmpty ? t.progress.startButton : '+1'),
                    ),
                  if (!_isEmpty &&
                      !isCompleted &&
                      (widget.total == 0 || widget.total - widget.value >= 5))
                    OutlinedButton(
                      onPressed: () => widget.onStep(5),
                      child: const Text('+5'),
                    ),
                ],
              ),
            ],
          ),

          if (errorText != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Semantics(
                liveRegion: true, // role="alert"
                child: Text(
                  errorText,
                  style: type.bodySmall?.copyWith(color: th.danger),
                ),
              ),
            ),

          if (widget.total > 0) ...[
            const SizedBox(height: 16),
            // role="slider": aria-valuenow/min/max.
            Semantics(
              slider: true,
              onIncrease: widget.value < widget.total
                  ? () => _applyValue(widget.value + 1)
                  : null,
              onDecrease: widget.value > 0
                  ? () => _applyValue(widget.value - 1)
                  : null,
              label: widget.label,
              value: '${widget.value}/${widget.total}',
              increasedValue: widget.value < widget.total
                  ? '${widget.value + 1}/${widget.total}'
                  : null,
              decreasedValue: widget.value > 0
                  ? '${widget.value - 1}/${widget.total}'
                  : null,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final barWidth = constraints.maxWidth;
                  // Let a vertical scroll win before writing any progress.
                  void seek(Offset position) {
                    _applyValue(_valueFromPointer(barWidth, position.dx));
                  }

                  final enabled = widget.total > 0;
                  return GestureDetector(
                    key: const ValueKey('progress-bar'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: enabled
                        ? (details) => seek(details.localPosition)
                        : null,
                    onHorizontalDragDown: enabled
                        ? (details) => _dragOrigin = details.localPosition
                        : null,
                    onHorizontalDragStart: enabled
                        ? (details) {
                            // Without a scrollable ancestor, the horizontal
                            // recognizer can win when a vertical move cancels
                            // the tap. Require actual horizontal intent.
                            final delta = details.localPosition - _dragOrigin;
                            _scrubbing = delta.dx.abs() > delta.dy.abs();
                            if (_scrubbing) seek(details.localPosition);
                          }
                        : null,
                    onHorizontalDragUpdate: enabled
                        ? (details) {
                            if (_scrubbing) seek(details.localPosition);
                          }
                        : null,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: th.target(context),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_segmented)
                            Row(
                              children: [
                                for (var i = 0; i < widget.total; i++)
                                  Expanded(
                                    child: Container(
                                      height: 10,
                                      margin: EdgeInsets.only(
                                        right: i == widget.total - 1 ? 0 : 3,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(3),
                                        color: i < widget.value
                                            ? th.roles.localProgress
                                            : th.roles.track,
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          else
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: Container(
                                height: 10,
                                color: th.roles.track,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: AnimatedContainer(
                                    duration: th.motion(Workspace.quick),
                                    curve: Curves.easeOut,
                                    width: barWidth * _pct / 100,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(999),
                                      color: th.roles.localProgress,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (!_segmented) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              height: 6,
                              child: Stack(
                                children: [
                                  for (final m in _milestones)
                                    Positioned(
                                      left:
                                          barWidth * m / 100 -
                                          3, // -translate-x-1/2
                                      top: 0,
                                      child: Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _pct >= m
                                              ? th.roles.localProgress
                                              : th.roles.track,
                                        ),
                                      ),
                                    ),
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _pct >= 100
                                            ? th.roles.localProgress
                                            : th.roles.track,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: Workspace.related,
              children: [
                Text(
                  _doneCaption(t, locale),
                  style: TextStyle(fontSize: 12, color: th.textMuted),
                ),
                if (!isCompleted)
                  Text(
                    t.progress.remainingOf(
                      remaining: _remainingUnits,
                      total: widget.total,
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: th.textMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],

          if (_isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                widget.startHint,
                style: type.bodySmall?.copyWith(color: th.textMuted),
              ),
            )
          else if (isCompleted) ...[
            if (widget.minsPerUnit != null &&
                widget.minsPerUnit! > 0 &&
                widget.total > 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  spacing: Workspace.group,
                  runSpacing: Workspace.related,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.progress.totalTimeLabel,
                          style: type.bodySmall?.copyWith(color: th.textMuted),
                        ),
                        Text(
                          _formatDuration(_totalMinutes, t),
                          style: type.titleMedium,
                        ),
                      ],
                    ),
                    if (finishedDateLabel != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.progress.finishedOn,
                            style: type.bodySmall?.copyWith(
                              color: th.textMuted,
                            ),
                          ),
                          Text(finishedDateLabel, style: type.titleMedium),
                        ],
                      ),
                  ],
                ),
              ),
          ] else if (widget.minsPerUnit != null &&
              widget.minsPerUnit! > 0 &&
              widget.total > 0) ...[
            const SizedBox(height: Workspace.inset),
            Text(
              widget.remainLabel.isNotEmpty
                  ? widget.remainLabel
                  : t.progress.remainingTimeLabel,
              style: type.bodySmall?.copyWith(color: th.textMuted),
            ),
            Text(
              _formatDuration(_remainingMinutes, t),
              style: type.titleMedium,
            ),
            if (unitDurationCaption != null)
              Text(
                unitDurationCaption,
                style: type.bodySmall?.copyWith(color: th.textMuted),
              ),
            if (widget.paceOptions.isNotEmpty && _remainingUnits > 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: Workspace.related,
                  children: [
                    Text(t.progress.paceLabel, style: type.labelMedium),
                    for (final p in widget.paceOptions)
                      ChoiceChip(
                        label: Text(p.toString()),
                        selected: _pace == p,
                        onSelected: (_) {
                          setState(() => _pace = p);
                          final kind = widget.paceKind;
                          if (kind != null) {
                            unawaited(
                              ref
                                  .read(uiSettingsProvider.notifier)
                                  .setPace(kind, p),
                            );
                          }
                        },
                      ),
                    Text(
                      t.progress.pacePerDay(unit: widget.unitShort),
                      style: TextStyle(fontSize: 12, color: th.textMuted),
                    ),
                    if (finishEstimate != null)
                      Text(
                        '→ $finishEstimate',
                        style: type.bodySmall?.copyWith(color: th.textMuted),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ProgressCounter extends StatefulWidget {
  final int value;
  final String text;
  final String title;
  final VoidCallback onTap;

  const _ProgressCounter({
    required this.value,
    required this.text,
    required this.title,
    required this.onTap,
  });

  @override
  State<_ProgressCounter> createState() => _ProgressCounterState();
}

class _ProgressCounterState extends State<_ProgressCounter> {
  bool _hasValueChanged = false;

  @override
  void didUpdateWidget(covariant _ProgressCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _hasValueChanged = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.title,
      child: TextButton(
        onPressed: widget.onTap,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(widget.value),
          tween: Tween(begin: _hasValueChanged ? 1.12 : 1.0, end: 1.0),
          duration: TsundokuTheme.of(context).motion(Workspace.settle),
          curve: Curves.easeOut,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Text(
            widget.text,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: TsundokuTheme.of(context).textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditValueField extends StatefulWidget {
  final int value;
  final int total;
  final void Function(String value) onCommit;
  final VoidCallback onCancel;

  const _EditValueField({
    required this.value,
    required this.total,
    required this.onCommit,
    required this.onCancel,
  });

  @override
  State<_EditValueField> createState() => _EditValueFieldState();
}

class _EditValueFieldState extends State<_EditValueField> {
  late final TextEditingController _controller = TextEditingController(
    text: '${widget.value}',
  );
  late final FocusNode _focusNode = FocusNode(
    onKeyEvent: (node, event) {
      // Escape cancels the edit without committing.
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.escape) {
        widget.onCancel();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
  );

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) {
        widget.onCommit(_controller.text);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return TsundokuTextField(
      width: 96,
      height: 54,
      controller: _controller,
      focusNode: _focusNode,
      autofocus: true, // use:focusOnMount
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        color: th.textPrimary,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      textAlign: TextAlign.center,
      contentPadding: const EdgeInsets.symmetric(horizontal: Workspace.related),
      onSubmitted: widget.onCommit,
    );
  }
}
