import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/search/search_command_field.dart';
import '../../shared/search/search_commands.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/modal.dart';
import '../../shared/utils/ui_settings.dart';
import 'quick_search_result.dart';

class QuickSearchPalette extends ConsumerStatefulWidget {
  const QuickSearchPalette({
    super.key,
    required this.initial,
    required this.debounce,
    required this.onClose,
    this.onOpenItem,
    this.onOpenExternal,
    this.onCommandSettings,
  });

  final SearchCommand initial;
  final Duration debounce;
  final VoidCallback onClose;
  final ValueChanged<MediaItem>? onOpenItem;
  final ValueChanged<SearchCommand>? onOpenExternal;
  final VoidCallback? onCommandSettings;

  @override
  ConsumerState<QuickSearchPalette> createState() => _QuickSearchPaletteState();
}

class _QuickSearchPaletteState extends ConsumerState<QuickSearchPalette> {
  static const _commandHeight = 42.0;
  late final _controller = TextEditingController(text: widget.initial.query);
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late SearchCommand _search = widget.initial;
  List<MediaItem> _recent = const [];
  List<MediaItem> _matches = const [];
  Timer? _timer;
  int _revision = 0;
  int _index = 0;
  bool _loading = false;
  Object? _error;

  bool get _hasFilters => _search.mediaType != null || _search.source != null;
  bool get _showRecent => _search.query.trim().isEmpty && !_hasFilters;
  List<MediaItem> get _items => _showRecent ? _recent : _matches;

  @override
  void initState() {
    super.initState();
    unawaited(_loadRecent());
    if (!_showRecent) _update(_search, immediate: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final page = await ref
          .read(apiClientProvider)
          .getMediaWithCount(
            const MediaFilters(sortBy: SortBy.activityDate, limit: 5),
          );
      if (mounted) setState(() => _recent = page.items.take(5).toList());
    } catch (_) {
      // The library search stays available if the recent-items request fails.
    }
  }

  void _resetSelection() {
    setState(() => _index = 0);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _update(SearchCommand next, {bool immediate = false}) {
    _timer?.cancel();
    final revision = ++_revision;
    setState(() {
      _search = next;
      _matches = const [];
      _error = null;
      _loading = !_showRecent;
    });
    _resetSelection();
    if (_showRecent) return;
    if (immediate) {
      unawaited(_loadMatches(revision));
    } else {
      _timer = Timer(widget.debounce, () => _loadMatches(revision));
    }
  }

  Future<void> _loadMatches(int revision) async {
    final api = ref.read(apiClientProvider);
    final filters = MediaFilters(
      search: _search.query.trim(),
      type: MediaType.tryFromWire(_search.mediaType ?? ''),
      isAnime: _search.mediaType == 'anime' ? true : null,
      source: _search.source,
      sortBy: SortBy.searchRelevance,
      limit: 30,
    );
    try {
      final [groups, titles] = await Future.wait([
        api
            .getMediaWithCount(filters)
            .then((page) => page.items.where((item) => item.isGroup)),
        api.getMedia(filters),
      ]);
      if (!mounted || revision != _revision) return;
      setState(() {
        _matches = {
          for (final item in [...groups, ...titles]) item.id: item,
        }.values.toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _apply(SearchCommand command, {bool immediate = false}) => _update(
    SearchCommand(
      query: command.query,
      mediaType: command.mediaType ?? _search.mediaType,
      source: command.source ?? _search.source,
    ),
    immediate: immediate || command.prefix != null,
  );

  void _chooseCommand(String token, String query, Map<String, String> aliases) {
    final command = parseSearchCommand('$token $query', aliases);
    _controller.value = TextEditingValue(
      text: command.query,
      selection: TextSelection.collapsed(offset: command.query.length),
    );
    _apply(command, immediate: true);
    _focus.requestFocus();
  }

  void _move(int count, double height, int step) {
    setState(() => _index = (_index.clamp(0, count - 1) + step) % count);
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final top = _index * height;
    final bottom = top + height;
    final target = top < position.pixels
        ? top
        : bottom > position.pixels + position.viewportDimension
        ? bottom - position.viewportDimension
        : position.pixels;
    if (target != position.pixels) {
      unawaited(
        _scroll.animateTo(
          target.clamp(0, position.maxScrollExtent).toDouble(),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  KeyEventResult _handleKey(
    KeyEvent event, {
    required int count,
    required bool commands,
    required VoidCallback activate,
  }) {
    if (event is KeyUpEvent || !_focus.hasFocus || count == 0) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowDown:
        _move(
          count,
          commands ? _commandHeight : QuickSearchResult.height,
          event.logicalKey == LogicalKeyboardKey.arrowUp ? -1 : 1,
        );
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (event is KeyDownEvent) activate();
      case LogicalKeyboardKey.tab when commands:
        if (event is KeyDownEvent) activate();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final aliases = ref.watch(searchAliasesProvider);
    final theme = TsundokuTheme.of(context);
    return TsundokuModal(
      isOpen: true,
      onClose: widget.onClose,
      size: ModalSize.quickSearch,
      contentPadding: EdgeInsets.zero,
      child: ValueListenableBuilder(
        valueListenable: _controller,
        builder: (context, value, _) {
          final draft = searchCommandDraft(value);
          final commands = draft == null
              ? const <String>[]
              : searchCommandSuggestions(draft.token, aliases);
          final count = draft == null ? _items.length : commands.length;
          final index = count == 0 ? 0 : _index.clamp(0, count - 1);
          return Focus(
            canRequestFocus: false,
            onKeyEvent: (_, event) => _handleKey(
              event,
              count: count,
              commands: draft != null,
              activate: () {
                final selected = _index.clamp(0, count - 1);
                if (draft != null) {
                  _chooseCommand(commands[selected], draft.query, aliases);
                } else {
                  widget.onOpenItem?.call(_items[selected]);
                }
              },
            ),
            child: Column(
              key: const ValueKey('quick-search-palette'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.searchModal.quickSearchTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        onPressed: widget.onClose,
                        tooltip: t.searchModal.close,
                        icon: const Icon(LucideIcons.x, size: 18),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: SearchCommandField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: true,
                    inlineCommands: true,
                    clearable: true,
                    placeholder: t.library.searchPlaceholder,
                    onCommandDraft: _resetSelection,
                    onChanged: _apply,
                    onSubmitted: (command) => _apply(command, immediate: true),
                  ),
                ),
                if (_hasFilters)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SearchFilterChips(
                      category: _search.mediaType,
                      source: _search.source,
                      onRemoveCategory: () => _update(
                        SearchCommand(
                          query: _search.query,
                          source: _search.source,
                        ),
                        immediate: true,
                      ),
                      onRemoveSource: () => _update(
                        SearchCommand(
                          query: _search.query,
                          mediaType: _search.mediaType,
                        ),
                        immediate: true,
                      ),
                    ),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: draft != null
                      ? _commandList(
                          commands,
                          index,
                          draft.query,
                          aliases,
                          t,
                          theme,
                        )
                      : _resultList(index, t, locale, theme),
                ),
                const Divider(height: 1),
                _footer(t, theme),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _commandList(
    List<String> commands,
    int index,
    String query,
    Map<String, String> aliases,
    Translations t,
    TsundokuTheme theme,
  ) => Column(
    key: const ValueKey('quick-search-commands'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: commands.isEmpty
            ? Center(child: Text(t.searchModal.quickSearchNoCommands))
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemExtent: _commandHeight,
                itemCount: commands.length,
                itemBuilder: (_, i) {
                  final token = commands[i];
                  final command = parseSearchCommand(token, aliases);
                  return Semantics(
                    selected: i == index,
                    child: Material(
                      color: i == index
                          ? theme.accent.withValues(alpha: .13)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        canRequestFocus: false,
                        onTap: () => _chooseCommand(token, query, aliases),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            spacing: 8,
                            children: [
                              const Icon(LucideIcons.terminal, size: 15),
                              Expanded(
                                child: Text(
                                  token,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  searchCommandTargetLabels(
                                    t,
                                    command.mediaType,
                                    command.source,
                                  ).join(' · '),
                                  textAlign: TextAlign.end,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: theme.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
      if (widget.onCommandSettings != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TextButton.icon(
              onPressed: widget.onCommandSettings,
              icon: const Icon(LucideIcons.settings2, size: 14),
              label: Text(t.searchModal.commandSettings),
            ),
          ),
        ),
    ],
  );

  Widget _resultList(
    int index,
    Translations t,
    Locale locale,
    TsundokuTheme theme,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_showRecent)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  t.searchModal.quickSearchRecent,
                  style: TextStyle(color: theme.textMuted),
                ),
              ),
              ActionChip(
                avatar: const SearchSlashKey(),
                label: Text(t.searchModal.commandHint),
                onPressed: () {
                  _controller.value = const TextEditingValue(
                    text: '/',
                    selection: TextSelection.collapsed(offset: 1),
                  );
                  _resetSelection();
                  _focus.requestFocus();
                },
              ),
            ],
          ),
        ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error != null
                        ? errorMessage(_error!, locale)
                        : _showRecent
                        ? t.searchModal.emptyQueryTitle
                        : t.searchModal.emptyTitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.textMuted),
                  ),
                ),
              )
            : ListView.builder(
                key: const ValueKey('quick-search-results'),
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemExtent: QuickSearchResult.height,
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final item = _items[i];
                  return QuickSearchResult(
                    key: ValueKey('library-search-${item.id}'),
                    item: item,
                    query: _search.query,
                    active: i == index,
                    translations: t,
                    locale: locale,
                    onTap: widget.onOpenItem == null
                        ? null
                        : () => widget.onOpenItem!(item),
                  );
                },
              ),
      ),
    ],
  );

  Widget _footer(Translations t, TsundokuTheme theme) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(
          t.searchModal.quickSearchShortcuts,
          style: TextStyle(fontSize: 11, color: theme.textMuted),
        ),
        if (widget.onOpenExternal case final open?)
          TextButton.icon(
            onPressed: () => open(_search),
            icon: const Icon(LucideIcons.arrowUpRight, size: 14),
            label: Text(t.searchModal.quickSearchExternal),
          ),
      ],
    ),
  );
}
