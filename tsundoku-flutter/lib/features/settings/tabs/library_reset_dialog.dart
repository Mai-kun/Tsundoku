import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/api.dart';
import '../../../shared/api/server_connections.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/text_field.dart';

final _categoryCountsProvider = FutureProvider.autoDispose((ref) {
  ref.watch(serverSessionEpochProvider);
  return ref.watch(apiClientProvider).getResetCategoryCounts();
});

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
  final _confirmation = TextEditingController();
  bool _keepApiKeys = true;

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  void _updateSelection(VoidCallback update) {
    setState(update);
    _confirmation.clear();
  }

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
    final currentCounts = counts.isLoading ? null : counts.asData?.value;
    final selected = {
      for (final entry in _selected.entries)
        if (currentCounts != null &&
            (currentCounts[entry.key] ?? 0) == entry.value)
          entry.key: entry.value,
    };
    final fullReset = selected.length == categories.length;
    final total = selected.values.fold(0, (total, count) => total + count);
    final canDelete =
        total > 0 && _confirmation.text.trim() == copy.confirmationWord;
    final confirmationLabel = copy.typeToConfirm(word: copy.confirmationWord);
    final close = Navigator.of(context).pop;

    return Dialog(
      backgroundColor: theme.bgElevated,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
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
                      borderRadius: BorderRadius.circular(Workspace.radius),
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
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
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
                                _updateSelection(_selected.clear);
                                ref.invalidate(_categoryCountsProvider);
                              },
                              child: Text(t.common.retry),
                            ),
                            data: (counts) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  controlAffinity:
                                      ListTileControlAffinity.leading,
                                  title: Text(copy.resetSelectAll),
                                  tristate: true,
                                  value: fullReset
                                      ? true
                                      : selected.isEmpty
                                      ? false
                                      : null,
                                  onChanged: (_) => _updateSelection(() {
                                    _selected.clear();
                                    if (!fullReset) {
                                      for (final key in categories.keys) {
                                        _selected[key] = counts[key] ?? 0;
                                      }
                                    }
                                  }),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 8,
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
                                          (checked) => _updateSelection(() {
                                            if (checked == true) {
                                              _selected[key] = counts[key] ?? 0;
                                            } else {
                                              _selected.remove(key);
                                            }
                                          }),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (fullReset) ...[
                            const SizedBox(height: 12),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.dangerSoft,
                                borderRadius: BorderRadius.circular(
                                  Workspace.radius,
                                ),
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
                          ],
                          const SizedBox(height: 12),
                          Text(
                            confirmationLabel,
                            style: TextStyle(color: theme.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          Semantics(
                            label: confirmationLabel,
                            child: TsundokuTextField(
                              controller: _confirmation,
                              onChanged: (_) => setState(() {}),
                              focusedBorderColor: theme.dangerText,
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
                  TsundokuButton(
                    key: const ValueKey('confirm-library-reset'),
                    variant: ButtonVariant.danger,
                    onPressed: canDelete
                        ? () => close<LibraryResetSelection>((
                            keepApiKeys: _keepApiKeys,
                            categoryCounts: fullReset
                                ? null
                                : {
                                    for (final entry in selected.entries)
                                      if (entry.value > 0)
                                        entry.key: entry.value,
                                  },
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
    ValueChanged<bool?> onChanged,
  ) {
    return CheckboxListTile(
      value: selected,
      onChanged: onChanged,
      controlAffinity: ListTileControlAffinity.leading,
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      horizontalTitleGap: 4,
      minTileHeight: 44,
      selected: selected,
      selectedTileColor: theme.bgActive,
      tileColor: theme.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Workspace.radius),
        side: BorderSide(
          color: selected ? theme.accentSoft : theme.borderSubtle,
        ),
      ),
      title: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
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
    );
  }
}
