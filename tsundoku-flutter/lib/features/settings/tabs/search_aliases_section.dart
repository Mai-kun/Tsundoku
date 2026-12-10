import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/search/search_commands.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';

class SearchAliasesSection extends ConsumerStatefulWidget {
  const SearchAliasesSection({super.key});

  @override
  ConsumerState<SearchAliasesSection> createState() =>
      _SearchAliasesSectionState();
}

class _SearchAliasesSectionState extends ConsumerState<SearchAliasesSection> {
  final _name = TextEditingController();
  ({String target, String? alias})? _editing;
  SearchAliasError? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _edit(String target, [String? alias]) {
    _name.text = alias ?? '';
    _name.selection = TextSelection.collapsed(offset: _name.text.length);
    setState(() {
      _editing = (target: target, alias: alias);
      _error = null;
    });
  }

  void _cancel() => setState(() {
    _editing = null;
    _error = null;
  });

  void _save() {
    final editing = _editing;
    if (editing == null) return;
    final aliases = ref.read(searchAliasesProvider);
    final error = validateSearchAlias(
      _name.text,
      aliases,
      editing: editing.alias,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    ref.read(uiSettingsProvider.notifier).setSearchAliases({
      for (final entry in aliases.entries)
        if (entry.key != editing.alias) entry.key: entry.value,
      _name.text.toLowerCase(): editing.target,
    });
    _cancel();
  }

  void _remove(String alias) {
    final next = {...ref.read(searchAliasesProvider)}..remove(alias);
    ref.read(uiSettingsProvider.notifier).setSearchAliases(next);
    if (_editing?.alias == alias) _cancel();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final copy = t.searchAliases;
    final aliases = ref.watch(searchAliasesProvider);
    final theme = TsundokuTheme.of(context);
    final categories = {
      'game': t.types.game,
      'anime': t.navigation.anime,
      'manga': t.types.manga,
      'book': t.types.book,
      'movie': t.types.movie,
      'tvshow': t.types.tvshow,
    };
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(copy.title, style: Theme.of(context).textTheme.titleMedium),
          Text(copy.description, style: TextStyle(color: theme.textMuted)),
          Text(
            copy.examples,
            style: TextStyle(
              fontFamily: 'Inter',
              fontFeatures: const [FontFeature.tabularFigures()],
              color: theme.textSecondary,
            ),
          ),
          _group(copy.categories, categories, aliases, t),
          _group(copy.sources, searchSourceLabels, aliases, t),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TsundokuButton(
              variant: ButtonVariant.outline,
              size: ButtonSize.sm,
              onPressed: () {
                ref
                    .read(uiSettingsProvider.notifier)
                    .setSearchAliases(defaultSearchAliases);
                _cancel();
              },
              child: Text(copy.reset),
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(
    String title,
    Map<String, String> targets,
    Map<String, String> aliases,
    Translations t,
  ) => ExpansionTile(
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    tilePadding: EdgeInsets.zero,
    shape: const Border(),
    collapsedShape: const Border(),
    children: [
      for (final target in targets.entries)
        _targetRow(
          target.key,
          target.value,
          aliases.keys.where((alias) => aliases[alias] == target.key),
          t,
        ),
    ],
  );

  Widget _targetRow(
    String target,
    String label,
    Iterable<String> aliases,
    Translations t,
  ) {
    final theme = TsundokuTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              SizedBox(
                width: 108,
                child: Text(label, overflow: TextOverflow.ellipsis),
              ),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final alias in aliases)
                      InputChip(
                        key: ValueKey('search-alias-$alias'),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Text(alias, overflow: TextOverflow.ellipsis),
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onPressed: () => _edit(target, alias),
                        onDeleted: () => _remove(alias),
                        deleteButtonTooltipMessage: t.searchAliases.remove(
                          alias: alias,
                        ),
                        deleteIcon: const Icon(LucideIcons.x, size: 12),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.searchAliases.add(target: label),
                onPressed: () => _edit(target),
                icon: const Icon(LucideIcons.plus, size: 16),
              ),
            ],
          ),
          if (_editing?.target == target) ...[
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TsundokuTextField(
                    key: ValueKey('search-alias-edit-$target'),
                    controller: _name,
                    autofocus: true,
                    placeholder: t.searchAliases.placeholder,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _save(),
                  ),
                ),
                IconButton(
                  tooltip: t.common.cancel,
                  onPressed: _cancel,
                  icon: const Icon(LucideIcons.x, size: 16),
                ),
                IconButton(
                  tooltip: t.common.save,
                  onPressed: _save,
                  icon: const Icon(LucideIcons.check, size: 16),
                ),
              ],
            ),
            if (_error case final error?)
              Text(
                error == SearchAliasError.duplicate
                    ? t.searchAliases.duplicate
                    : t.searchAliases.invalid,
                style: TextStyle(color: theme.dangerText, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}
