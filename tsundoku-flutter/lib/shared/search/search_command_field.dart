import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';
import '../ui/badge.dart';
import '../ui/text_field.dart';
import '../utils/ui_settings.dart';
import 'search_commands.dart';

class SearchCommandField extends ConsumerStatefulWidget {
  const SearchCommandField({
    super.key,
    required this.controller,
    required this.placeholder,
    required this.onChanged,
    this.onSubmitted,
    this.onCommandDraft,
    this.onCommandSettings,
    this.focusNode,
    this.suffix,
    this.autofocus = false,
    this.clearable = false,
  });

  final TextEditingController controller;
  final String placeholder;
  final ValueChanged<SearchCommand> onChanged;
  final ValueChanged<SearchCommand>? onSubmitted;
  final VoidCallback? onCommandDraft;
  final VoidCallback? onCommandSettings;
  final FocusNode? focusNode;
  final Widget? suffix;
  final bool autofocus;
  final bool clearable;

  @override
  ConsumerState<SearchCommandField> createState() => _SearchCommandFieldState();
}

class _SearchCommandFieldState extends ConsumerState<SearchCommandField> {
  final _anchor = LayerLink();
  final _portal = OverlayPortalController();
  final _internalFocus = FocusNode();
  final _optionsScroll = ScrollController();
  late FocusNode _focus = widget.focusNode ?? _internalFocus;
  bool _dismissed = false;
  int _highlighted = 0;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  @override
  void didUpdateWidget(SearchCommandField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      _focus.removeListener(_focusChanged);
      _focus = widget.focusNode ?? _internalFocus;
      _focus.addListener(_focusChanged);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _internalFocus.dispose();
    _optionsScroll.dispose();
    super.dispose();
  }

  void _focusChanged() {
    setState(() => _dismissed = false);
  }

  ({String token, String query})? _draft(TextEditingValue value) {
    final text = value.text.trimLeft();
    if (!text.startsWith(r'\') && !text.startsWith('/')) return null;
    final end = text.indexOf(RegExp(r'\s'));
    if (end < 0) return (token: text, query: '');
    final caret =
        value.selection.extentOffset - (value.text.length - text.length);
    if (caret > end || caret < 0) return null;
    return (
      token: text.substring(0, end),
      query: text.substring(end).trimLeft(),
    );
  }

  List<String> _suggestions(String token, Map<String, String> aliases) {
    final segments = token.substring(1).toLowerCase().split('-');
    final lead = segments.first;
    final prefix = token[0];
    if (segments.length == 1) {
      return [
        if (aliases.containsKey(lead)) '$prefix$lead',
        for (final alias in aliases.keys)
          if (alias != lead && alias.startsWith(lead)) '$prefix$alias',
      ];
    }
    if (segments.length != 2 || !aliases.containsKey(lead)) return const [];
    final category = searchCategoryTargets.contains(aliases[lead]);
    final tail = segments.last;
    return [
      if (aliases.containsKey(tail) &&
          searchCategoryTargets.contains(aliases[tail]) != category)
        '$prefix$lead-$tail',
      for (final entry in aliases.entries)
        if (entry.key != tail &&
            entry.key.startsWith(tail) &&
            searchCategoryTargets.contains(entry.value) != category)
          '$prefix$lead-${entry.key}',
    ];
  }

  void _emit(String text, {bool submit = false}) {
    final command = parseSearchCommand(text, ref.read(searchAliasesProvider));
    if (command.prefix != null) {
      widget.controller.value = TextEditingValue(
        text: command.query,
        selection: TextSelection.collapsed(offset: command.query.length),
      );
    }
    final callback = submit
        ? widget.onSubmitted ?? widget.onChanged
        : widget.onChanged;
    callback(command.prefix == null ? SearchCommand(query: text) : command);
  }

  void _onChanged(String text) {
    setState(() {
      _dismissed = false;
      _highlighted = 0;
    });
    final draft = _draft(widget.controller.value);
    if (draft != null &&
        (_suggestions(
              draft.token,
              ref.read(searchAliasesProvider),
            ).isNotEmpty ||
            draft.token.length == 1)) {
      widget.onCommandDraft?.call();
      return;
    }
    _emit(text);
  }

  void _useSuggestion(String suggestion, String query) {
    _emit('$suggestion $query', submit: true);
    if (mounted) _focus.requestFocus();
  }

  void _showHint() {
    if (_portal.isShowing) {
      setState(() => _dismissed = true);
      return;
    }
    _focus.requestFocus();
    final existing = widget.controller.text;
    if (_draft(widget.controller.value) == null) {
      widget.controller.value = TextEditingValue(
        text: existing.isEmpty ? r'\' : '\\ $existing',
        selection: const TextSelection.collapsed(offset: 1),
      );
    }
    setState(() {
      _dismissed = false;
      _highlighted = 0;
    });
  }

  KeyEventResult _handleKey(
    KeyEvent event,
    List<String> options,
    String query,
  ) {
    if (!_portal.isShowing || event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _dismissed = true);
      return KeyEventResult.handled;
    }
    if (options.isEmpty ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isShiftPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      setState(() => _highlighted = (_highlighted + step) % options.length);
      if (_optionsScroll.hasClients) {
        final top = _highlighted * 34.0;
        final position = _optionsScroll.position;
        if (top < position.pixels ||
            top + 34 > position.pixels + position.viewportDimension) {
          _optionsScroll.jumpTo(
            top.clamp(0, position.maxScrollExtent).toDouble(),
          );
        }
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.tab) {
      _useSuggestion(options[_highlighted.clamp(0, options.length - 1)], query);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final t = ref.watch(tProvider);
    final aliases = ref.watch(searchAliasesProvider);
    return ValueListenableBuilder(
      valueListenable: widget.controller,
      builder: (context, value, _) {
        final draft = _draft(value);
        final show = draft != null && _focus.hasFocus && !_dismissed;
        if (show != _portal.isShowing) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final visible =
                _draft(widget.controller.value) != null &&
                _focus.hasFocus &&
                !_dismissed;
            if (visible && !_portal.isShowing) _portal.show();
            if (!visible && _portal.isShowing) _portal.hide();
          });
        }
        final options = show
            ? _suggestions(draft.token, aliases)
            : const <String>[];
        return Focus(
          canRequestFocus: false,
          onKeyEvent: (_, event) =>
              _handleKey(event, options, draft?.query ?? ''),
          child: CompositedTransformTarget(
            link: _anchor,
            child: OverlayPortal(
              controller: _portal,
              overlayLocation: OverlayChildLocation.rootOverlay,
              overlayChildBuilder: (context) => Positioned(
                width: 280,
                child: CompositedTransformFollower(
                  link: _anchor,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.bottomRight,
                  followerAnchor: Alignment.topRight,
                  offset: const Offset(0, 5),
                  child: TextFieldTapRegion(
                    child: Material(
                      color: th.bgElevated,
                      elevation: 8,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        side: BorderSide(color: th.borderSubtle),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (options.isNotEmpty)
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 204),
                              child: ListView.builder(
                                controller: _optionsScroll,
                                padding: EdgeInsets.zero,
                                shrinkWrap: true,
                                itemExtent: 34,
                                itemCount: options.length,
                                itemBuilder: (context, index) {
                                  final name = options[index];
                                  final command = parseSearchCommand(
                                    name,
                                    aliases,
                                  );
                                  return InkWell(
                                    canRequestFocus: false,
                                    onTap: () => _useSuggestion(
                                      name,
                                      draft?.query ?? '',
                                    ),
                                    child: ColoredBox(
                                      color: index == _highlighted
                                          ? th.accent.withValues(alpha: .13)
                                          : Colors.transparent,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _targetLabels(
                                                  t,
                                                  command.mediaType,
                                                  command.source,
                                                ).join(' · '),
                                                textAlign: TextAlign.end,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: th.textMuted,
                                                ),
                                              ),
                                            ),
                                          ],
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
                              child: TextButton.icon(
                                onPressed: widget.onCommandSettings,
                                icon: const Icon(
                                  LucideIcons.settings2,
                                  size: 13,
                                ),
                                label: Text(t.searchModal.commandSettings),
                                style: TextButton.styleFrom(
                                  textStyle: const TextStyle(fontSize: 11),
                                  minimumSize: const Size(0, 30),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child: TsundokuTextField(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                placeholder: widget.placeholder,
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 16,
                  color: th.textMuted,
                ),
                suffix: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ?widget.suffix,
                    if (widget.clearable && value.text.isNotEmpty)
                      _button(
                        tooltip: t.settingsModal.sections.clearSearch,
                        onPressed: () {
                          widget.controller.clear();
                          _emit('');
                        },
                        child: Icon(
                          LucideIcons.x,
                          size: 14,
                          color: th.textMuted,
                        ),
                      ),
                    _button(
                      tooltip: t.searchModal.commandHint,
                      onPressed: _showHint,
                      child: Text(
                        r'\',
                        style: TextStyle(fontSize: 14, color: th.textMuted),
                      ),
                    ),
                  ],
                ),
                onChanged: _onChanged,
                onSubmitted: (text) => _emit(text, submit: true),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _button({
    required String tooltip,
    required VoidCallback onPressed,
    required Widget child,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    padding: EdgeInsets.zero,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 22, height: 24),
    icon: child,
  );
}

String searchCategoryLabel(Translations t, String category) =>
    t['navigation.$category'] as String;

Iterable<String> _targetLabels(
  Translations t,
  String? category,
  String? source,
) sync* {
  if (category != null) yield searchCategoryLabel(t, category);
  if (source != null) yield searchSourceLabels[source] ?? source;
}

class SearchFilterChips extends ConsumerWidget {
  const SearchFilterChips({
    super.key,
    this.category,
    this.source,
    this.sourceLabel,
    required this.onRemoveCategory,
    required this.onRemoveSource,
  });

  final String? category;
  final String? source;
  final String? sourceLabel;
  final VoidCallback onRemoveCategory;
  final VoidCallback onRemoveSource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    Widget chip(String key, String label, VoidCallback remove) => TsundokuBadge(
      key: ValueKey(key),
      tone: BadgeTone.accent,
      borderRadius: 16,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 2),
          IconButton(
            tooltip: t.searchModal.removeFilter(name: label),
            onPressed: remove,
            icon: Icon(LucideIcons.x, color: th.accentSoft, size: 13),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 22, height: 20),
          ),
        ],
      ),
    );

    return Wrap(
      spacing: 6,
      runSpacing: 5,
      children: [
        if (category case final category?)
          chip(
            'search-category-filter',
            searchCategoryLabel(t, category),
            onRemoveCategory,
          ),
        if (source case final source?)
          chip(
            'search-source-filter',
            sourceLabel ?? searchSourceLabels[source.toLowerCase()] ?? source,
            onRemoveSource,
          ),
      ],
    );
  }
}
