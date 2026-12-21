///
/// The caller supplies the basic media fields, independent of how the editor is presented.
library;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/entities/media/model/media_labels.dart';
import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/features/edit-media/module_types.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/features/create-media/form_field.dart';

class BaseMediaModule extends ConsumerStatefulWidget {
  final bool flat;

  /// Namespace select IDs so multiple editors can coexist.
  final String idPrefix;
  final MediaType type;
  final String title;
  final FocusNode? titleFocusNode;
  final String score;
  final MediaStatus status;
  final String startedAt;
  final String finishedAt;

  final ValueChanged<MediaType>? onTypeChange;
  final ValueChanged<String>? onTitleChange;
  final ValueChanged<String>? onScoreChange;
  final ValueChanged<MediaStatus>? onStatusChange;
  final ValueChanged<String>? onStartedAtChange;
  final ValueChanged<String>? onFinishedAtChange;

  const BaseMediaModule({
    super.key,
    this.flat = false,
    this.idPrefix = 'edit-media',
    required this.type,
    required this.title,
    this.titleFocusNode,
    required this.score,
    required this.status,
    required this.startedAt,
    required this.finishedAt,
    required this.onTypeChange,
    required this.onTitleChange,
    required this.onScoreChange,
    required this.onStatusChange,
    required this.onStartedAtChange,
    required this.onFinishedAtChange,
  });

  @override
  ConsumerState<BaseMediaModule> createState() => _BaseMediaModuleState();
}

class _BaseMediaModuleState extends ConsumerState<BaseMediaModule> {
  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);

    final statusOptions = MediaStatus.values
        .map(
          (s) => PopoverOption<MediaStatus>(value: s, label: statusLabel(s, t)),
        )
        .toList();

    return ModuleCard(
      flat: widget.flat,
      title: t.createModal.modules.base,
      count: null,
      icon: const Icon(LucideIcons.layers, size: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: type + title (sm:grid-cols-2).
          MediaFieldPair(
            TsundokuFormField(
              label: t.createModal.fields.type,
              child: TsundokuSelect<String>(
                id: '${widget.idPrefix}-type',
                options: kEditMediaTypes
                    .map(
                      (w) => PopoverOption<String>(
                        value: w,
                        label: t['types.$w'] as String,
                      ),
                    )
                    .toList(),
                value: widget.type.wire,
                disabled: widget.onTypeChange == null,
                onChange: (next) =>
                    widget.onTypeChange?.call(MediaType.fromWire(next)),
              ),
            ),
            TsundokuFormField(
              label: t.createModal.fields.title,
              child: CreateTextField(
                value: widget.title,
                focusNode: widget.titleFocusNode,
                hint: t.createModal.placeholders.title,
                onChange: (v) => widget.onTitleChange?.call(v),
              ),
            ),
          ),
          const SizedBox(height: 12), // space-y-3
          // Row 2: score + status.
          MediaFieldPair(
            TsundokuFormField(
              label: t.createModal.fields.score,
              child: CreateTextField(
                value: widget.score,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d{0,2}$')),
                ],
                onChange: (v) => widget.onScoreChange?.call(v),
              ),
            ),
            TsundokuFormField(
              label: t.status.label,
              child: TsundokuSelect<MediaStatus>(
                id: '${widget.idPrefix}-status',
                options: statusOptions,
                value: widget.status,
                onChange: (next) => widget.onStatusChange?.call(next),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Use a native date picker and preserve the API's ISO date format.
          MediaFieldPair(
            TsundokuFormField(
              label: t.createModal.fields.startedAt,
              child: _DatePickerField(
                label: t.createModal.fields.startedAt,
                value: widget.startedAt,
                onChange: (v) => widget.onStartedAtChange?.call(v),
              ),
            ),
            TsundokuFormField(
              label: t.createModal.fields.finishedAt,
              child: _DatePickerField(
                label: t.createModal.fields.finishedAt,
                value: widget.finishedAt,
                onChange: (v) => widget.onFinishedAtChange?.call(v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Select a date with locale-aware display and ISO-8601 storage.
class _DatePickerField extends ConsumerWidget {
  final String value;
  final ValueChanged<String> onChange;
  final String label;

  const _DatePickerField({
    required this.value,
    required this.onChange,
    required this.label,
  });

  DateTime? get _parsedDate {
    if (value.trim().isEmpty) return null;
    return DateTime.tryParse(value);
  }

  String _formatDisplay(DateTime date, Locale locale) {
    initializeDateFormatting(locale.wire, null);
    return intl.DateFormat('d MMM y', locale.wire).format(date);
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final initial = _parsedDate ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      final iso =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      onChange(iso);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = _parsedDate;
    final locale = ref.watch(i18nProvider);
    final displayText = date != null ? _formatDisplay(date, locale) : '—';

    return Row(
      spacing: Workspace.tight,
      children: [
        Expanded(
          child: Semantics(
            label: label,
            child: OutlinedButton.icon(
              onPressed: () => _pickDate(context),
              icon: const Icon(LucideIcons.calendar),
              label: Text(displayText),
            ),
          ),
        ),
        if (value.isNotEmpty)
          IconButton(
            tooltip: ref.watch(tProvider).views.resetDate,
            icon: const Icon(LucideIcons.x),
            onPressed: () => onChange(''),
          ),
      ],
    );
  }
}
