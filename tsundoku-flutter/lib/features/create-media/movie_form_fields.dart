///
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/features/create-media/form_field.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

class MovieFormFields extends ConsumerWidget {
  final String durationMinutes;
  final String studio;
  final bool isAnime;
  final ValueChanged<String>? onDurationMinutesChange;
  final ValueChanged<String>? onStudioChange;
  final ValueChanged<bool>? onIsAnimeChange;

  const MovieFormFields({
    super.key,
    required this.durationMinutes,
    required this.studio,
    required this.isAnime,
    required this.onDurationMinutesChange,
    required this.onStudioChange,
    required this.onIsAnimeChange,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MediaFieldPair(
          TsundokuFormField(
            label: t.createModal.fields.durationMinutes,
            child: CreateTextField(
              value: durationMinutes,
              number: true,
              onChange: (v) => onDurationMinutesChange?.call(v),
            ),
          ),
          TsundokuFormField(
            label: t.createModal.fields.studio,
            child: CreateTextField(
              value: studio,
              hint: t.createModal.placeholders.studio,
              onChange: (v) => onStudioChange?.call(v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            title: Text(t.createModal.fields.isAnime),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: isAnime,
            onChanged: (value) => onIsAnimeChange?.call(value ?? false),
          ),
        ),
      ],
    );
  }
}
