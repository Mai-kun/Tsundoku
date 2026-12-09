import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/text_field.dart';

final _categoryCountsProvider = FutureProvider.autoDispose((ref) {
  ref.watch(serverSessionEpochProvider);
  return ref.watch(apiClientProvider).getResetCategoryCounts();
});

enum _ResetScope { categories, library }

typedef LibraryResetSelection = ({
  bool keepApiKeys,
  Map<String, int>? categoryCounts,
});

class LibraryResetDialog extends ConsumerStatefulWidget {
  const LibraryResetDialog({super.key, required this.translations});

  final Translations translations;

  @override
  ConsumerState<LibraryResetDialog> createState() => _LibraryResetDialogState();
}

class _LibraryResetDialogState extends ConsumerState<LibraryResetDialog> {
  static const _countStyle = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  final _selected = <String, int>{};
  _ResetScope _scope = _ResetScope.categories;
  bool _keepApiKeys = true;
  String _confirmation = '';

  @override
  Widget build(BuildContext context) {
    final t = widget.translations;
    final copy = t.settingsModal.backup;
    final theme = TsundokuTheme.of(context);
    final navigation = t.navigation;
    final categories = {
      'tvshow': navigation.tvshow,
      'movie': navigation.movie,
      'anime': navigation.anime,
      'manga': navigation.manga,
      'game': navigation.game,
      'book': navigation.book,
    };
    final counts = ref.watch(_categoryCountsProvider);
    final currentCounts = counts.asData?.value;
    final selected = {
      for (final entry in _selected.entries)
        if (currentCounts?[entry.key] == entry.value) entry.key: entry.value,
    };
    final total = selected.values.fold(0, (total, count) => total + count);
    final fullReset = _scope == _ResetScope.library;
    final canDelete = fullReset
        ? _confirmation.trim() == copy.confirmationWord
        : total > 0;
    final close = Navigator.of(context).pop;

    return Dialog(
      backgroundColor: theme.bgElevated,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.borderSubtle),
      ),
      child: SizedBox(
        width: 500,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.dangerSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        LucideIcons.triangleAlert,
                        color: theme.dangerText,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      copy.resetTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: t.common.close,
                    onPressed: close,
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final textScale =
                          MediaQuery.textScalerOf(context).scale(13) / 13;
                      final twoColumns = width >= 252 * textScale;
                      final scopeWidth = twoColumns ? width / 2 : width;
                      Widget scopeLabel(String label) => ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (scopeWidth - 16).clamp(0, double.infinity),
                        ),
                        child: Text(label, textAlign: TextAlign.center),
                      );

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            copy.resetScope,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<_ResetScope>(
                            direction: twoColumns
                                ? Axis.horizontal
                                : Axis.vertical,
                            expandedInsets: twoColumns ? EdgeInsets.zero : null,
                            showSelectedIcon: false,
                            style: ButtonStyle(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                              ),
                              textStyle: const WidgetStatePropertyAll(
                                TextStyle(fontSize: 13),
                              ),
                              side: WidgetStatePropertyAll(
                                BorderSide(color: theme.borderStrong),
                              ),
                              backgroundColor: WidgetStateProperty.resolveWith(
                                (states) =>
                                    states.contains(WidgetState.selected)
                                    ? theme.accent.withValues(alpha: 0.22)
                                    : theme.bgSurface,
                              ),
                              foregroundColor: WidgetStateProperty.resolveWith(
                                (states) =>
                                    states.contains(WidgetState.selected)
                                    ? theme.textPrimary
                                    : theme.textSecondary,
                              ),
                            ),
                            segments: [
                              ButtonSegment(
                                value: _ResetScope.categories,
                                label: scopeLabel(copy.resetScopeCategories),
                              ),
                              ButtonSegment(
                                value: _ResetScope.library,
                                label: scopeLabel(copy.resetScopeLibrary),
                              ),
                            ],
                            selected: {_scope},
                            onSelectionChanged: (scopes) => setState(() {
                              _scope = scopes.single;
                              _confirmation = '';
                            }),
                          ),
                          const SizedBox(height: 12),
                          if (fullReset) ...[
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.dangerSoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  copy.resetWarning,
                                  style: TextStyle(color: theme.dangerText),
                                ),
                              ),
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _keepApiKeys,
                              onChanged: (value) =>
                                  setState(() => _keepApiKeys = value!),
                              title: Text(copy.keepApiKeys),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              copy.typeToConfirm(word: copy.confirmationWord),
                              style: TextStyle(color: theme.textSecondary),
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              label: copy.typeToConfirm(
                                word: copy.confirmationWord,
                              ),
                              child: TsundokuTextField(
                                onChanged: (text) =>
                                    setState(() => _confirmation = text),
                                focusedBorderColor: theme.dangerText,
                              ),
                            ),
                          ] else
                            counts.when(
                              skipLoadingOnRefresh: false,
                              loading: () => const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(12),
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                              error: (_, _) => TextButton(
                                onPressed: () {
                                  setState(_selected.clear);
                                  ref.invalidate(_categoryCountsProvider);
                                },
                                child: Text(t.common.retry),
                              ),
                              data: (counts) => Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  for (final MapEntry(key: key, value: label)
                                      in categories.entries)
                                    SizedBox(
                                      width: twoColumns
                                          ? (width - 12) / 2
                                          : width,
                                      child: _categoryTile(
                                        theme,
                                        label,
                                        counts[key] ?? 0,
                                        selected.containsKey(key),
                                        () => setState(() {
                                          if (selected.containsKey(key)) {
                                            _selected.remove(key);
                                          } else {
                                            _selected[key] = counts[key]!;
                                          }
                                        }),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 12,
                overflowSpacing: 8,
                children: [
                  TextButton(onPressed: close, child: Text(t.common.cancel)),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.danger,
                      disabledBackgroundColor: theme.dangerSoft,
                      disabledForegroundColor: theme.textMuted,
                    ),
                    onPressed: canDelete
                        ? () => close<LibraryResetSelection>((
                            keepApiKeys: _keepApiKeys,
                            categoryCounts: fullReset ? null : selected,
                          ))
                        : null,
                    child: Text(
                      fullReset
                          ? copy.resetConfirmButton
                          : copy.resetSelectedButton(count: total),
                      textAlign: TextAlign.center,
                      style: _countStyle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _categoryTile(
    TsundokuTheme theme,
    String label,
    int count,
    bool selected,
    VoidCallback onPressed,
  ) {
    return Semantics(
      checked: selected,
      child: OutlinedButton(
        onPressed: count > 0 ? onPressed : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: selected
              ? theme.accent.withValues(alpha: 0.12)
              : theme.bgSurface,
          foregroundColor: theme.textPrimary,
          disabledForegroundColor: theme.textMuted.withValues(alpha: 0.65),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          side: BorderSide(
            color: selected ? theme.accentSoft : theme.borderSubtle,
          ),
          textStyle: const TextStyle(fontSize: 12),
        ),
        child: Row(
          children: [
            Icon(
              selected ? LucideIcons.squareCheck : LucideIcons.square,
              size: 14,
            ),
            const SizedBox(width: 6),
            Expanded(child: Text(label)),
            const SizedBox(width: 4),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.bgCard,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text('$count', style: _countStyle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
