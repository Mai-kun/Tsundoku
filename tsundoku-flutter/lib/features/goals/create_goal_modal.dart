/// Create a goal from a preset or edit an existing definition.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/dtos.dart';
import '../../shared/ui/confirm_dialog.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/popover_menu.dart';
import '../../shared/ui/text_field.dart';
import 'goal_api.dart';
import 'goal_conditions.dart';
import 'goal_year.dart';

class CreateGoalModal extends ConsumerStatefulWidget {
  final bool isOpen;
  final int year;
  final GoalDto? initialGoal;
  final VoidCallback onClose;
  final ValueChanged<GoalDto> onCreated;

  const CreateGoalModal({
    super.key,
    required this.isOpen,
    required this.year,
    this.initialGoal,
    required this.onClose,
    required this.onCreated,
  });

  @override
  ConsumerState<CreateGoalModal> createState() => _CreateGoalModalState();
}

class _CreateGoalModalState extends ConsumerState<CreateGoalModal>
    with ServerDataState<CreateGoalModal> {
  String _tab = 'templates'; // 'templates' | 'custom'
  bool _busy = false;
  String _error = '';

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _iconController = TextEditingController();
  final _yearController = TextEditingController();
  final _targetController = TextEditingController();
  final _fromController = TextEditingController();
  final _toController = TextEditingController();
  late GoalConditions _conditions;
  late GoalCountMode _mode;
  late String _category;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant CreateGoalModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen &&
        (!oldWidget.isOpen ||
            oldWidget.initialGoal?.id != widget.initialGoal?.id)) {
      _reset();
    }
  }

  void _reset() {
    final goal = widget.initialGoal;
    _tab = goal == null ? 'templates' : 'custom';
    _busy = false;
    _error = '';
    _titleController.text = goal?.title ?? '';
    _descriptionController.text = goal?.description ?? '';
    _iconController.text = goal?.icon ?? '🎯';
    _yearController.text = (goal?.year ?? widget.year).toString();
    _targetController.text = (goal?.targetCount ?? 10).toString();
    _category = goal?.category ?? 'all';
    _conditions = GoalConditions(goal?.smartQueryJson);
    _mode = _conditions.mode;
    _fromController.text = _conditions.from;
    _toController.text = _conditions.to;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _iconController.dispose();
    _yearController.dispose();
    _targetController.dispose();
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  Future<void> _submit(CreateGoalPayload payload) async {
    if (_busy || !isCurrentServerData) return;
    final existing = widget.initialGoal;
    final id = existing?.id;
    final conditions = _conditions;
    final mode = GoalConditions(payload.smartQueryJson).mode;
    var previewing = mode != GoalCountMode.current || mode != conditions.mode;
    bool current() =>
        isCurrentServerData &&
        widget.isOpen &&
        identical(conditions, _conditions);
    setState(() {
      _busy = true;
      _error = '';
    });

    try {
      final api = ref.read(apiClientProvider);
      if (previewing) {
        // A previous server would silently ignore the new condition. Check support
        // before any write and compare the old and proposed credit on conversion.
        final preview = await api.previewGoal(payload);
        if (!current()) return;
        if (GoalConditions(preview.smartQueryJson).mode != mode) {
          setState(() {
            _busy = false;
            _error = ref.read(tProvider).goalCycles.unsupported;
          });
          return;
        }
        if (mode != conditions.mode) {
          final t = ref.read(tProvider);
          if (ref.read(confirmDialogProvider).current != null) {
            setState(() {
              _busy = false;
              _error = t.goalCycles.previewFailed;
            });
            return;
          }
          final confirmed = await confirmAction(
            ref,
            ConfirmRequest(
              key: 'preview-annual-goal',
              title: mode.label(t),
              description: existing == null
                  ? t.goalCycles.credit(
                      year: payload.year,
                      count: preview.currentCount,
                    )
                  : t.goalCycles.compare(
                      previous: existing.currentCount,
                      count: preview.currentCount,
                      year: payload.year,
                    ),
              confirmLabel: existing == null
                  ? t.goals.modal.create
                  : t.common.save,
              allowRemember: false,
            ),
          );
          if (!current()) return;
          if (!confirmed) {
            setState(() => _busy = false);
            return;
          }
        }
        previewing = false;
      }
      final goal = id == null
          ? await api.createGoal(payload)
          : await api.updateGoal(id, payload);
      if (!current()) return;
      widget.onCreated(goal);
      widget.onClose();
    } catch (error) {
      if (!current()) return;
      final t = ref.read(tProvider);
      setState(() {
        _error = previewing
            ? error is ApiError && const {404, 405, 501}.contains(error.status)
                  ? t.goalCycles.unsupported
                  : t.goalCycles.previewFailed
            : id == null
            ? t.goals.modal.createFailed
            : switch (error) {
                ApiError(status: 405 || 501) => t.goalsFlow.unsupported,
                ApiError(status: 404) => t.goalsFlow.missing,
                _ => t.goalsFlow.failed,
              };
        _busy = false;
      });
    }
  }

  void _submitCustom() {
    final title = _titleController.text.trim();
    final targetCount = int.tryParse(_targetController.text.trim(), radix: 10);
    final year = parseGoalYear(_yearController.text);
    final desc = _descriptionController.text.trim();
    final icon = _iconController.text.trim();

    if (title.isEmpty) return;
    final messages = ref.read(tProvider).goalsFlow;
    if (year == null) {
      setState(() => _error = messages.invalidYear);
      return;
    }
    if (targetCount == null || targetCount < 1 || targetCount > 100000) {
      setState(() => _error = messages.invalidTarget);
      return;
    }

    final String? query;
    try {
      query = _conditions.encode(
        _fromController.text.trim(),
        _toController.text.trim(),
        countMode: _mode,
      );
    } on FormatException {
      setState(() => _error = messages.range);
      return;
    }

    _submit(
      CreateGoalPayload(
        title: title,
        description: desc.isNotEmpty ? desc : null,
        icon: icon.isNotEmpty ? icon : '🎯',
        year: year,
        targetCount: targetCount,
        category: _category,
        smartQueryJson: query,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOpen) return const SizedBox.shrink();

    final t = ref.watch(tProvider);
    final tokens = Theme.of(context).extension<TsundokuTheme>()!;

    final editing = widget.initialGoal != null;
    final goalYear = parseGoalYear(_yearController.text);

    final categoryOptions = [
      PopoverOption(value: 'all', label: t.goals.modal.categoryAll),
      PopoverOption(value: 'book', label: t.navigation.book),
      PopoverOption(value: 'movie', label: t.navigation.movie),
      PopoverOption(value: 'anime', label: t.navigation.anime),
      PopoverOption(value: 'manga', label: t.navigation.manga),
      PopoverOption(value: 'game', label: t.navigation.game),
      PopoverOption(value: 'tvshow', label: t.navigation.tvshow),
    ];

    final templates = [
      (
        title: t.goals.modal.templateBooks(n: 15),
        icon: 'book',
        iconData: LucideIcons.bookOpen,
        target: 15,
        category: 'book',
        smartQueryJson: null,
      ),
      (
        title: t.goals.modal.templateGames(n: 10),
        icon: 'game',
        iconData: LucideIcons.gamepad2,
        target: 10,
        category: 'game',
        smartQueryJson: null,
      ),
      (
        title: t.goals.modal.templateAnime(n: 30),
        icon: 'tv',
        iconData: LucideIcons.tv,
        target: 30,
        category: 'anime',
        smartQueryJson: null,
      ),
      (
        title: t.goals.modal.templateRetro(n: 5),
        icon: 'film',
        iconData: LucideIcons.film,
        target: 5,
        category: 'movie',
        smartQueryJson: '{"releaseYearTo":1999,"sortOrder":"desc"}',
      ),
    ];

    final labelStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: tokens.textMuted,
    );
    Widget field(String label, Widget input) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: labelStyle),
        const SizedBox(height: 6),
        Semantics(label: label, child: input),
      ],
    );
    Widget pair(Widget first, Widget second) => LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(300)) {
          return Column(children: [first, const SizedBox(height: 12), second]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
    Widget number(String label, TextEditingController controller) => field(
      label,
      TsundokuTextField(
        controller: controller,
        enabled: !_busy,
        keyboardType: TextInputType.number,
      ),
    );

    return TsundokuModal(
      isOpen: widget.isOpen,
      onClose: widget.onClose,
      size: ModalSize.md,
      contentPadding: EdgeInsets.zero,
      closable: !_busy,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal header
            Row(
              children: [
                Container(
                  width: 36, // size-9
                  height: 36,
                  decoration: BoxDecoration(
                    color: tokens.bgElevated,
                    borderRadius: BorderRadius.circular(8), // rounded-lg
                    border: Border.all(
                      color: Colors.white.withAlpha(20),
                    ), // border-white/[0.08]
                  ),
                  child: const Icon(
                    LucideIcons.trophy,
                    size: 17,
                    color: Color(0xFF818CF8),
                  ),
                ),
                const SizedBox(width: 10), // gap-2.5
                Expanded(
                  child: Text(
                    editing ? t.goalsFlow.edit : t.goals.modal.createTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t.common.cancel,
                  onPressed: _busy ? null : widget.onClose,
                  icon: const Icon(LucideIcons.x, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (!editing) ...[
              Row(
                children: [
                  for (final (tab, label) in [
                    ('templates', t.goals.modal.templatesTab),
                    ('custom', t.goals.modal.customTab),
                  ])
                    Expanded(
                      child: Semantics(
                        selected: _tab == tab,
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _tab = tab;
                                  _error = '';
                                }),
                          style: TextButton.styleFrom(
                            backgroundColor: _tab == tab
                                ? tokens.accent.withAlpha(38)
                                : tokens.bgCard,
                            foregroundColor: _tab == tab
                                ? tokens.textPrimary
                                : tokens.textMuted,
                          ),
                          child: Text(label, textAlign: TextAlign.center),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // Tab Content
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _tab == 'templates'
                  ? Column(
                      key: const ValueKey('templates-tab'),
                      children: templates.map((tmpl) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: _busy
                                ? null
                                : () {
                                    if (goalYear == null) {
                                      setState(() {
                                        _error = t.goalsFlow.invalidYear;
                                        _tab = 'custom';
                                      });
                                      return;
                                    }
                                    _submit(
                                      CreateGoalPayload(
                                        title: '${tmpl.title} $goalYear',
                                        icon: tmpl.icon,
                                        year: goalYear,
                                        targetCount: tmpl.target,
                                        category: tmpl.category,
                                        smartQueryJson: tmpl.smartQueryJson,
                                        description: null,
                                      ),
                                    );
                                  },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: tokens.bgCard.withAlpha(153),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.white.withAlpha(26),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    tmpl.iconData,
                                    size: 20,
                                    color: const Color(0xFF818CF8),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      tmpl.title,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    goalYear?.toString() ?? '—',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.textMuted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    )
                  : Column(
                      key: const ValueKey('custom-tab'),
                      // Custom tab fields
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        field(
                          t.goals.modal.titleField,
                          TsundokuTextField(
                            controller: _titleController,
                            enabled: !_busy,
                            onChanged: (_) => setState(() {}),
                            maxLength: 120,
                          ),
                        ),
                        const SizedBox(height: 12),
                        pair(
                          number(t.goals.modal.yearField, _yearController),
                          number(t.goals.modal.targetField, _targetController),
                        ),
                        const SizedBox(height: 12),
                        pair(
                          field(
                            t.goals.modal.categoryField,
                            TsundokuSelect<String>(
                              id: 'goal-category',
                              height: 36,
                              options: categoryOptions,
                              value: _category,
                              disabled: _busy,
                              onChange: (value) =>
                                  setState(() => _category = value),
                            ),
                          ),
                          field(
                            t.goals.modal.iconField,
                            TsundokuTextField(
                              controller: _iconController,
                              enabled: !_busy,
                              maxLength: 8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        field(
                          t.goals.modal.descriptionField,
                          TsundokuTextField(
                            controller: _descriptionController,
                            enabled: !_busy,
                            maxLength: 300,
                          ),
                        ),
                        if (_conditions.editable) ...[
                          const SizedBox(height: 12),
                          pair(
                            number(t.goalsFlow.from, _fromController),
                            number(t.goalsFlow.to, _toController),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _mode == GoalCountMode.current
                                ? t.goalsFlow.conditions
                                : t.goalCycles.dated,
                            style: labelStyle,
                          ),
                          const SizedBox(height: 12),
                          field(
                            t.goalCycles.metric,
                            TsundokuSelect<GoalCountMode>(
                              id: 'goal-count-mode',
                              height: 36,
                              options: [
                                for (final option in GoalCountMode.values)
                                  PopoverOption(
                                    value: option,
                                    label: option.label(t),
                                  ),
                              ],
                              value: _mode,
                              disabled: _busy,
                              onChange: (value) =>
                                  setState(() => _mode = value),
                            ),
                          ),
                        ],
                        if (_conditions.hasOtherConditions ||
                            !_conditions.editable) ...[
                          const SizedBox(height: 6),
                          Text(t.goalsFlow.extra, style: labelStyle),
                        ],
                      ],
                    ),
            ),

            // Error display
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _error.isNotEmpty
                  ? Padding(
                      key: ValueKey(_error),
                      padding: const EdgeInsets.only(top: 12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFB7185)
                              .withAlpha(26), // rose-400/10
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFFB7185).withAlpha(64),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Text(
                              '!',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFFECDD3),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFFECDD3),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('no-error')),
            ),

            // Submit button for custom tab
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _tab == 'custom'
                  ? Padding(
                      key: const ValueKey('submit-custom'),
                      padding: const EdgeInsets.only(top: 16),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton(
                          onPressed:
                              _busy || _titleController.text.trim().isEmpty
                              ? null
                              : _submitCustom,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF5446CF),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: BorderSide(
                                color: const Color(0xFF818CF8).withAlpha(102),
                              ),
                            ),
                          ),
                          child: Text(
                            editing ? t.common.save : t.goals.modal.create,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('submit-none')),
            ),
          ],
        ),
      ),
    );
  }
}
