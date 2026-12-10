import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/search/search_commands.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/segmented_control.dart';
import '../../../shared/ui/text_field.dart';
import '../../../shared/utils/ui_settings.dart';
import '../settings_layout.dart';

class SearchAliasesSection extends ConsumerStatefulWidget {
  const SearchAliasesSection({super.key});

  @override
  ConsumerState<SearchAliasesSection> createState() =>
      _SearchAliasesSectionState();
}

enum _AliasGroup { categories, sources }

class _SearchAliasesSectionState extends ConsumerState<SearchAliasesSection> {
  final _name = TextEditingController();
  final _editorFocus = FocusNode();
  _AliasGroup _group = _AliasGroup.categories;
  ({String target, String? alias})? _editing;
  SearchAliasError? _error;

  @override
  void dispose() {
    _name.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  void _edit(String target, [String? alias]) {
    _name.text = alias ?? '';
    _name.selection = TextSelection.collapsed(offset: _name.text.length);
    setState(() {
      _editing = (target: target, alias: alias);
      _error = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing?.target == target) _editorFocus.requestFocus();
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
    final autoExternal = ref.watch(
      uiSettingsProvider.select((state) => state.autoExternalSearch),
    );
    final theme = TsundokuTheme.of(context);
    final categories = {
      'game': (t.types.game, LucideIcons.gamepad2),
      'anime': (t.navigation.anime, LucideIcons.clapperboard),
      'manga': (t.types.manga, LucideIcons.bookOpen),
      'book': (t.types.book, LucideIcons.book),
      'movie': (t.types.movie, LucideIcons.film),
      'tvshow': (t.types.tvshow, LucideIcons.tv),
    };
    final isSources = _group == _AliasGroup.sources;
    final targets = isSources
        ? searchSourceLabels.map(
            (id, label) => MapEntry(id, (label, LucideIcons.database)),
          )
        : categories;
    // Pass the literal as data so Slang does not interpret it as an escape.
    const backslash = r'\';
    final captionStyle = TextStyle(fontSize: 12, color: theme.textMuted);

    return DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: 'Inter',
        fontFeatures: [FontFeature.tabularFigures()],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      copy.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.textPrimary,
                      ),
                    ),
                    Text(
                      copy.description(backslash: backslash),
                      style: captionStyle,
                    ),
                    Text(
                      copy.examples(backslash: backslash),
                      style: captionStyle,
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: copy.resetHint,
                child: TsundokuButton(
                  variant: ButtonVariant.secondary,
                  size: ButtonSize.sm,
                  onPressed: () {
                    ref
                        .read(uiSettingsProvider.notifier)
                        .setSearchAliases(defaultSearchAliases);
                    _cancel();
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 5,
                    children: [
                      const Icon(LucideIcons.rotateCcw, size: 14),
                      Text(copy.reset),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TsundokuSegmentedControl<_AliasGroup>(
              value: _group,
              itemHeight: 28,
              fontSize: 12,
              backgroundColor: Colors.transparent,
              activeColor: theme.bgHover,
              activeTextColor: theme.textPrimary,
              options: [
                SegmentedOption(
                  value: _AliasGroup.categories,
                  label: copy.categories(count: categories.length),
                ),
                SegmentedOption(
                  value: _AliasGroup.sources,
                  label: copy.sources(count: searchSourceLabels.length),
                ),
              ],
              onChanged: (group) {
                if (group == _group) return;
                setState(() => _group = group);
                _cancel();
              },
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = SettingsListRow.spacing;
              final width = isSources && constraints.maxWidth >= 646
                  ? (constraints.maxWidth - gap) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final MapEntry(key: id, value: (label, icon))
                      in targets.entries)
                    SizedBox(
                      key: ValueKey('search-alias-row-$id'),
                      width: width,
                      child: _targetRow(
                        id,
                        label,
                        icon,
                        aliases.keys.where((alias) => aliases[alias] == id),
                        t,
                        theme,
                      ),
                    ),
                ],
              );
            },
          ),
          SwitchListTile(
            key: const ValueKey('auto-external-search'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(copy.autoExternalSearch),
            value: autoExternal,
            onChanged: ref
                .read(uiSettingsProvider.notifier)
                .setAutoExternalSearch,
          ),
        ],
      ),
    );
  }

  Widget _targetRow(
    String target,
    String label,
    IconData icon,
    Iterable<String> aliases,
    Translations t,
    TsundokuTheme theme,
  ) {
    final editing = _editing?.target == target ? _editing : null;
    final addTooltip = t.searchAliases.add(target: label);
    return SettingsListRow(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          SizedBox(
            width: 116,
            height: 28,
            child: Row(
              spacing: 6,
              children: [
                Icon(icon, size: 15, color: theme.textMuted),
                Flexible(
                  child: Tooltip(
                    message: label,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final alias in aliases)
                      if (editing?.alias == alias)
                        _editor(target, t, theme)
                      else
                        InputChip(
                          key: ValueKey('search-alias-$alias'),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              alias,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: theme.textSecondary,
                          ),
                          padding: EdgeInsets.zero,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          side: BorderSide.none,
                          backgroundColor: theme.bgElevated,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onPressed: () => _edit(target, alias),
                          onDeleted: () => _remove(alias),
                          deleteButtonTooltipMessage: t.searchAliases.remove(
                            alias: alias,
                          ),
                          deleteIcon: const Icon(LucideIcons.x, size: 12),
                        ),
                    if (editing != null && editing.alias == null)
                      _editor(target, t, theme)
                    else
                      IconButton.filled(
                        key: ValueKey('search-alias-add-$target'),
                        tooltip: addTooltip,
                        onPressed: () => _edit(target),
                        icon: const Icon(LucideIcons.plus, size: 14),
                        style: IconButton.styleFrom(
                          backgroundColor: theme.bgElevated,
                          foregroundColor: theme.textMuted,
                          minimumSize: const Size.square(26),
                          maximumSize: const Size.square(26),
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                  ],
                ),
                if (editing != null && _error != null)
                  Text(
                    _error == SearchAliasError.duplicate
                        ? t.searchAliases.duplicate
                        : t.searchAliases.invalid,
                    style: TextStyle(color: theme.dangerText, fontSize: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _editor(String target, Translations t, TsundokuTheme theme) =>
      CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): _cancel,
          const SingleActivator(LogicalKeyboardKey.enter): _save,
          const SingleActivator(LogicalKeyboardKey.numpadEnter): _save,
        },
        child: TsundokuTextField(
          key: ValueKey('search-alias-edit-$target'),
          controller: _name,
          focusNode: _editorFocus,
          placeholder: t.searchAliases.placeholder,
          width: 136,
          height: 28,
          borderRadius: 6,
          focusedBorderColor: _error == null ? null : theme.danger,
          contentPadding: const EdgeInsetsDirectional.only(start: 8, end: 3),
          textInputAction: TextInputAction.done,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _save(),
          suffix: IconButton(
            tooltip: t.common.save,
            onPressed: _save,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 22, height: 24),
            icon: Icon(LucideIcons.check, size: 14, color: theme.accentSoft),
          ),
        ),
      );
}
