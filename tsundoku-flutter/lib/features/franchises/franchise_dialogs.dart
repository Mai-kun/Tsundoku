import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/franchises.dart';
import '../../shared/api/server_connections.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/text_field.dart';
import '../../shared/ui/tsundoku_image.dart';
import '../../widgets/media-detail/detail_formatters.dart'
    show isAnime, statusLabel;

Future<String?> showManualFranchiseDialog(
  BuildContext context,
  MediaItem item,
) {
  if (item.franchiseId != null) return Future.value(null);
  return showDialog<String>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _ManualFranchiseDialog(item: item),
  );
}

Future<bool> showEditFranchiseDialog(
  BuildContext context,
  FranchiseDetails details, {
  VoidCallback? onUngrouped,
}) async {
  final result = await showDialog<_EditResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _EditFranchiseDialog(details: details),
  );
  if (result == _EditResult.ungrouped && context.mounted) onUngrouped?.call();
  return result == _EditResult.saved;
}

enum _EditResult { saved, ungrouped }

String _category(MediaItem item) => isAnime(item) ? 'anime' : item.type.wire;

typedef _Choice = ({String id, String title, int? number, MediaItem? item});

_Choice _itemChoice(MediaItem item) =>
    (id: item.id, title: item.title, number: item.releaseYear, item: item);

List<MediaItem> _ungrouped(
  List<MediaItem> library,
  String category,
  Set<String> excluded,
) => [
  for (final item in library)
    if (!item.isGroup &&
        item.franchiseId == null &&
        _category(item) == category &&
        !excluded.contains(item.id))
      item,
];

final _titleWord = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);

List<String> _words(String? value) => _titleWord
    .allMatches(value?.toLowerCase() ?? '')
    .map((match) => match[0]!)
    .toList();

int _commonPrefixLength(List<String> first, List<String> second) {
  var length = 0;
  while (length < first.length &&
      length < second.length &&
      first[length] == second[length]) {
    length++;
  }
  return length;
}

typedef _RelatedKey = ({String source, String id});

_RelatedKey? _relatedKey(Object? source, Object? id) {
  if (source is! String || source.trim().isEmpty || id == null) return null;
  return (source: source.trim().toLowerCase(), id: id.toString());
}

class _CachedRelations {
  final _keys = <_RelatedKey>{};
  final _titles = <String>{};

  _CachedRelations([MediaDetail? detail]) {
    final json = detail?.relatedMediaJson;
    if (json == null || json.isEmpty) return;
    final Object? rows;
    try {
      rows = jsonDecode(json);
    } on FormatException {
      return;
    }
    if (rows is! List) return;
    for (final row in rows.whereType<Map<String, Object?>>()) {
      final nested = row['media'] ?? row['Media'];
      final media = nested is Map<String, Object?> ? nested : row;
      final key = _relatedKey(
        media['externalSource'] ??
            media['ExternalSource'] ??
            detail?.relatedSource,
        media['externalId'] ?? media['ExternalId'] ?? media['id'],
      );
      if (key != null) _keys.add(key);
      for (final field in const [
        'title',
        'Title',
        'originalTitle',
        'OriginalTitle',
        'romajiTitle',
        'RomajiTitle',
      ]) {
        final title = media[field];
        if (title is String && title.trim().isNotEmpty) {
          _titles.add(_words(title).join(' '));
        }
      }
    }
  }

  bool contains(MediaItem item) =>
      _keys.contains(_relatedKey(item.externalSource, item.externalId)) ||
      _titles.contains(_words(item.title).join(' ')) ||
      _titles.contains(_words(item.romajiTitle).join(' '));
}

typedef _ManualFranchiseDraft = ({
  bool existing,
  String title,
  bool titleEdited,
  String itemSearch,
  String groupSearch,
  String? groupId,
  Map<String, MediaItem> members,
});

final _manualFranchiseDrafts = Provider<Map<String, _ManualFranchiseDraft>>((
  ref,
) {
  ref.watch(serverSessionEpochProvider);
  return {};
});

class _ManualFranchiseDialog extends ConsumerStatefulWidget {
  final MediaItem item;

  const _ManualFranchiseDialog({required this.item});

  @override
  ConsumerState<_ManualFranchiseDialog> createState() =>
      _ManualFranchiseDialogState();
}

class _ManualFranchiseDialogState
    extends ConsumerState<_ManualFranchiseDialog> {
  late final _api = ref.read(apiClientProvider);
  late final _drafts = ref.read(_manualFranchiseDrafts);
  late final _draft = _drafts[widget.item.id];
  late var _library = _loadLibrary();
  late final _title = TextEditingController(text: _draft?.title);
  late final _itemSearch = TextEditingController(text: _draft?.itemSearch);
  late final _groupSearch = TextEditingController(text: _draft?.groupSearch);
  late final _selected = <String, MediaItem>{...?_draft?.members};
  late final _seedWords = _words(widget.item.title);
  late final _seedAuthor = _words(widget.item.author).join(' ');
  var _related = _CachedRelations();
  late String? _groupId = _draft?.groupId;
  String? _error;
  late bool _existing = _draft?.existing ?? false;
  bool _saving = false;
  bool _libraryReady = false;
  late bool _titleEdited = _draft?.titleEdited ?? false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item is MediaDetail) {
      _related = _CachedRelations(item);
    } else {
      _loadCachedRelations();
    }
  }

  Future<void> _loadCachedRelations() async {
    try {
      final detail = await _api.getMediaItem(widget.item.id);
      if (mounted) setState(() => _related = _CachedRelations(detail));
    } on Exception {
      // The title picker remains usable when the optional detail cache is unavailable.
    }
  }

  Future<List<MediaItem>> _loadLibrary() async {
    final items = await _api.getAllMediaMembers();
    if (!mounted) return items;

    final category = _category(widget.item);
    setState(() {
      if (_selected.isNotEmpty) {
        final available = {
          for (final item in _ungrouped(items, category, {widget.item.id}))
            item.id: item,
        };
        _selected.removeWhere((id, _) => !available.containsKey(id));
        _selected.updateAll((id, _) => available[id]!);
        _updateAutomaticTitle();
      }
      if (_groupId != null &&
          !items.any(
            (item) =>
                item.franchiseId == _groupId && _category(item) == category,
          )) {
        _groupId = null;
      }
      _libraryReady = true;
    });
    return items;
  }

  void _saveDraftOnDismiss(Object? result) {
    final id = widget.item.id;
    if (result != null) {
      _drafts.remove(id);
      return;
    }

    _drafts[id] = (
      existing: _existing,
      title: _title.text,
      titleEdited: _titleEdited,
      itemSearch: _itemSearch.text,
      groupSearch: _groupSearch.text,
      groupId: _groupId,
      members: Map.of(_selected),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _itemSearch.dispose();
    _groupSearch.dispose();
    super.dispose();
  }

  void _switchMode(bool existing) {
    setState(() {
      _existing = existing;
      _error = null;
    });
  }

  int _recommendationRank(MediaItem item) {
    if (_related.contains(item)) return 3;
    final words = _words(item.title);
    final prefix = _commonPrefixLength(_seedWords, words);
    if (_seedAuthor.isNotEmpty &&
        _seedAuthor == _words(item.author).join(' ') &&
        (prefix > 0 ||
            words.any(
              (word) => word.length >= 4 && _seedWords.contains(word),
            ))) {
      return 2;
    }
    final shortBase =
        prefix == 1 &&
        (_seedWords.length == 1 || words.length == 1) &&
        words.first.length >= 4;
    return prefix >= 2 || shortBase ? 1 : 0;
  }

  void _updateAutomaticTitle() {
    if (_titleEdited) return;
    var length = _selected.isEmpty ? 0 : _seedWords.length;
    for (final item in _selected.values) {
      final prefix = _commonPrefixLength(_seedWords, _words(item.title));
      if (prefix < length) length = prefix;
      if (length == 0) break;
    }
    final seedTitle = widget.item.title.trim();
    _title.text = length == 0
        ? ''
        : seedTitle.substring(
            0,
            _titleWord.allMatches(seedTitle).elementAt(length - 1).end,
          );
  }

  void _toggleMember(MediaItem item) {
    setState(() {
      if (_selected.remove(item.id) == null) _selected[item.id] = item;
      _updateAutomaticTitle();
    });
  }

  List<_Choice> _groups(List<MediaItem> library) {
    final titles = <String, _Choice>{};
    for (final item in library) {
      final id = item.franchiseId;
      if (id == null || _category(item) != _category(widget.item)) continue;
      final entry = titles[id];
      titles[id] = (
        id: id,
        title: entry?.title ?? item.franchiseName ?? item.title,
        number: (entry?.number ?? 0) + 1,
        item: null,
      );
    }
    return titles.values.toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final title = _title.text.trim();
    try {
      final String id;
      if (_existing) {
        id = _groupId!;
        await _api.updateFranchise(id, {
          'addMemberIds': [widget.item.id],
        });
      } else {
        id = await _api.createFranchise([
          widget.item.id,
          ..._selected.keys,
        ], title: title.isEmpty ? null : title);
      }
      if (mounted) Navigator.of(context).pop(id);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = errorMessage(error, ref.read(i18nProvider));
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final labels = t.franchiseDialog;
    final theme = TsundokuTheme.of(context);
    final enabled =
        _libraryReady && (_existing ? _groupId != null : _selected.isNotEmpty);
    final search = _existing ? _groupSearch : _itemSearch;
    final selected = _selected.values.toList(growable: false);
    return _DialogFrame(
      title: labels.manualTitle,
      subtitle: widget.item.title,
      busy: _saving,
      error: _error,
      onDismissed: _saveDraftOnDismiss,
      leading: Tooltip(
        message: t.common.close,
        child: TsundokuButton(
          variant: ButtonVariant.ghost,
          size: ButtonSize.sm,
          iconOnly: true,
          disabled: _saving,
          onPressed: () => Navigator.of(context).pop(),
          child: const Icon(LucideIcons.x, size: 18),
        ),
      ),
      width: 600,
      height: 640,
      actions: [
        TsundokuButton(
          variant: ButtonVariant.primary,
          disabled: !enabled,
          loading: _saving,
          onPressed: enabled ? _save : null,
          child: Text(
            _existing
                ? labels.addToGroup
                : labels.createGroupWithCount(count: _selected.length + 1),
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            expandedInsets: EdgeInsets.zero,
            showSelectedIcon: false,
            style: ButtonStyle(
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 6),
              ),
              side: WidgetStatePropertyAll(
                BorderSide(color: theme.borderSubtle),
              ),
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? Color.alphaBlend(
                        theme.accent.withValues(alpha: .16),
                        theme.bgSurface,
                      )
                    : theme.bgSurface,
              ),
              foregroundColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.selected)
                    ? theme.textPrimary
                    : theme.textMuted,
              ),
            ),
            segments: [
              ButtonSegment(
                value: false,
                label: Text(labels.newGroup, textAlign: TextAlign.center),
              ),
              ButtonSegment(
                value: true,
                label: Text(labels.existingGroup, textAlign: TextAlign.center),
              ),
            ],
            selected: {_existing},
            onSelectionChanged: _saving
                ? null
                : (selected) => _switchMode(selected.single),
          ),
          const SizedBox(height: 12),
          if (!_existing) ...[
            TsundokuTextField(
              controller: _title,
              enabled: !_saving,
              placeholder: labels.groupTitle,
              onChanged: (_) => _titleEdited = true,
            ),
            const SizedBox(height: 8),
          ],
          _SearchField(
            controller: search,
            placeholder: _existing ? labels.searchGroups : labels.searchItems,
            enabled: !_saving,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (!_existing && _selected.isNotEmpty) ...[
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: selected.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final item = selected[index];
                  return InputChip(
                    key: ValueKey(item.id),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(item.title, overflow: TextOverflow.ellipsis),
                    ),
                    labelStyle: const TextStyle(fontSize: 12),
                    deleteButtonTooltipMessage: labels.removeMember,
                    onDeleted: _saving ? null : () => _toggleMember(item),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
          Expanded(
            child: _ChoiceList(
              future: _library,
              query: search.text,
              single: _existing,
              enabled: !_saving,
              emptyText: _existing ? labels.noGroups : labels.noItems,
              recommendationRank: _existing ? null : _recommendationRank,
              isSelected: (id) =>
                  _existing ? _groupId == id : _selected.containsKey(id),
              choices: (items) => _existing
                  ? _groups(items)
                  : [
                      for (final item in _ungrouped(
                        items,
                        _category(widget.item),
                        {widget.item.id},
                      ))
                        _itemChoice(item),
                    ],
              onRetry: () => setState(() => _library = _loadLibrary()),
              onSelect: (choice) {
                if (_existing) {
                  setState(() => _groupId = choice.id);
                } else {
                  _toggleMember(choice.item!);
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EditFranchiseDialog extends ConsumerStatefulWidget {
  final FranchiseDetails details;

  const _EditFranchiseDialog({required this.details});

  @override
  ConsumerState<_EditFranchiseDialog> createState() =>
      _EditFranchiseDialogState();
}

class _EditFranchiseDialogState extends ConsumerState<_EditFranchiseDialog> {
  late final _api = ref.read(apiClientProvider);
  late final _originalTitle =
      widget.details.customTitle ?? widget.details.summary.title;
  late final _title = TextEditingController(text: _originalTitle);
  late final _originalIds = widget.details.members
      .map((item) => item.id)
      .toList();
  late final _members = widget.details.members.toList();
  final _removed = <String>{};
  String? _error;
  bool _saving = false;

  List<String> get _memberIds => [
    for (final item in _members)
      if (!_removed.contains(item.id)) item.id,
  ];
  bool get _tooFew {
    final count = _members.length - _removed.length;
    return count < 2 && count < _originalIds.length;
  }

  bool get _changed =>
      _title.text.trim() != _originalTitle ||
      !listEquals(_originalIds, _memberIds);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickMembers() async {
    final selected = await showDialog<List<MediaItem>>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _MemberPicker(
        api: _api,
        category: widget.details.summary.mediaType,
        excluded: _members.map((item) => item.id).toSet(),
      ),
    );
    if (mounted && selected != null) {
      setState(() => _members.addAll(selected));
    }
  }

  // Keep the removed rows in their slots when other members move past them.
  void _reorder(int from, int to) {
    if (_saving || _removed.contains(_members[from].id)) return;
    setState(() {
      final moving = _members[from];
      final step = to > from ? 1 : -1;
      var slot = from;
      for (var i = from + step; i != to + step; i += step) {
        if (_removed.contains(_members[i].id)) continue;
        _members[slot] = _members[i];
        slot = i;
      }
      _members[slot] = moving;
    });
  }

  Future<void> _persist({bool ungroup = false}) async {
    if (_saving) return;
    final id = widget.details.summary.franchiseId;
    final title = _title.text.trim();
    final orderedIds = _memberIds;
    final oldMembers = _originalIds.toSet();
    final newMembers = orderedIds.toSet();
    final removed = oldMembers.difference(newMembers).toList();
    final added = newMembers.difference(oldMembers).toList();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (ungroup) {
        await _api.deleteFranchise(id);
      } else {
        await _api.updateFranchise(id, {
          if (title != _originalTitle)
            'customTitle': title.isEmpty ? null : title,
          if (!listEquals(_originalIds, orderedIds)) 'memberIds': orderedIds,
          if (removed.isNotEmpty) 'removeMemberIds': removed,
          if (added.isNotEmpty) 'addMemberIds': added,
        });
      }
      if (mounted) {
        Navigator.of(context)
            .pop(ungroup ? _EditResult.ungrouped : _EditResult.saved);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = errorMessage(error, ref.read(i18nProvider));
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final labels = t.franchiseDialog;
    final theme = TsundokuTheme.of(context);
    return _DialogFrame(
      title: labels.editTitle,
      busy: _saving,
      error: _error,
      actions: [
        _CancelButton(disabled: _saving),
        if (_tooFew)
          TsundokuButton(
            variant: ButtonVariant.danger,
            loading: _saving,
            onPressed: () => _persist(ungroup: true),
            child: Text(labels.ungroup),
          )
        else
          TsundokuButton(
            variant: ButtonVariant.primary,
            disabled: !_changed,
            loading: _saving,
            onPressed: _changed ? _persist : null,
            child: Text(t.common.save),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TsundokuTextField(
            controller: _title,
            placeholder: labels.groupTitle,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TsundokuButton(
              variant: ButtonVariant.outline,
              size: ButtonSize.sm,
              disabled: _saving,
              onPressed: _pickMembers,
              child: Text(labels.addMembers),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ReorderableListView.builder(
              itemCount: _members.length,
              buildDefaultDragHandles: false,
              onReorderItem: _reorder,
              itemBuilder: (context, index) {
                final item = _members[index];
                if (_removed.contains(item.id)) {
                  return ListTile(
                    key: ValueKey(item.id),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      item.title,
                      style: TextStyle(color: theme.textMuted),
                    ),
                    subtitle: Text(t.jobsFlow.removed),
                    trailing: TextButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() => _removed.remove(item.id)),
                      child: Text(t.jobsFlow.restore),
                    ),
                  );
                }
                return DecoratedBox(
                  key: ValueKey(item.id),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: theme.borderSubtle),
                    ),
                  ),
                  child: ListTile(
                    visualDensity: VisualDensity.compact,
                    contentPadding: EdgeInsets.zero,
                    leading: ReorderableDragStartListener(
                      index: index,
                      enabled: !_saving,
                      child: Tooltip(
                        message: labels.reorderMember,
                        child: Icon(
                          LucideIcons.gripVertical,
                          size: 18,
                          color: theme.textMuted,
                        ),
                      ),
                    ),
                    title: Text(item.title),
                    trailing: IconButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() => _removed.add(item.id)),
                      tooltip: labels.removeMember,
                      icon: const Icon(LucideIcons.x, size: 18),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_tooFew) ...[
            const SizedBox(height: 8),
            Text(
              labels.fewMembers,
              style: TextStyle(color: theme.warningText, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _MemberPicker extends ConsumerStatefulWidget {
  final TsundokuApi api;
  final String category;
  final Set<String> excluded;

  const _MemberPicker({
    required this.api,
    required this.category,
    required this.excluded,
  });

  @override
  ConsumerState<_MemberPicker> createState() => _MemberPickerState();
}

class _MemberPickerState extends ConsumerState<_MemberPicker> {
  late var _library = widget.api.getAllMediaMembers();
  final _selection = <String, MediaItem>{};
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final labels = t.franchiseDialog;
    return _DialogFrame(
      title: labels.addMembers,
      actions: [
        const _CancelButton(),
        TsundokuButton(
          variant: ButtonVariant.primary,
          disabled: _selection.isEmpty,
          onPressed: () =>
              Navigator.of(context).pop(_selection.values.toList()),
          child: Text(t.common.add),
        ),
      ],
      child: Column(
        children: [
          _SearchField(
            controller: _search,
            placeholder: labels.searchItems,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _ChoiceList(
              future: _library,
              query: _search.text,
              emptyText: labels.noItems,
              isSelected: _selection.containsKey,
              choices: (items) => [
                for (final item in _ungrouped(
                  items,
                  widget.category,
                  widget.excluded,
                ))
                  _itemChoice(item),
              ],
              onRetry: () =>
                  setState(() => _library = widget.api.getAllMediaMembers()),
              onSelect: (choice) => setState(() {
                if (_selection.remove(choice.id) == null) {
                  _selection[choice.id] = choice.item!;
                }
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChoiceList extends ConsumerWidget {
  final Future<List<MediaItem>> future;
  final String query;
  final String emptyText;
  final bool single;
  final bool enabled;
  final bool Function(String id) isSelected;
  final List<_Choice> Function(List<MediaItem>) choices;
  final int Function(MediaItem)? recommendationRank;
  final ValueChanged<_Choice> onSelect;
  final VoidCallback onRetry;

  const _ChoiceList({
    required this.future,
    required this.query,
    required this.emptyText,
    required this.isSelected,
    required this.choices,
    required this.onSelect,
    required this.onRetry,
    this.single = false,
    this.enabled = true,
    this.recommendationRank,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = TsundokuTheme.of(context);
    final t = ref.watch(tProvider);
    return FutureBuilder<List<MediaItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(child: Text(t.common.loading));
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  errorMessage(snapshot.error!, ref.watch(i18nProvider)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                TsundokuButton(onPressed: onRetry, child: Text(t.common.retry)),
              ],
            ),
          );
        }
        final search = query.trim().toLowerCase();
        final rows = choices(snapshot.data ?? [])
            .where((row) => row.title.toLowerCase().contains(search))
            .toList();
        if (rows.isEmpty) return Center(child: Text(emptyText));
        final rank = recommendationRank;
        if (rank != null) {
          final suggested = <({int score, _Choice choice})>[];
          final others = <_Choice>[];
          for (final choice in rows) {
            final score = rank(choice.item!);
            if (score > 0) {
              suggested.add((score: score, choice: choice));
            } else {
              others.add(choice);
            }
          }
          suggested.sort((a, b) {
            final byScore = b.score.compareTo(a.score);
            if (byScore != 0) return byScore;
            return a.choice.title.toLowerCase().compareTo(
              b.choice.title.toLowerCase(),
            );
          });
          return CustomScrollView(
            slivers: [
              if (suggested.isNotEmpty) ...[
                _sectionHeading(context, t.franchiseDialog.recommendedMatches),
                SliverList.builder(
                  itemCount: suggested.length,
                  itemBuilder: (_, index) =>
                      _mediaRow(context, suggested[index].choice, t),
                ),
              ],
              if (others.isNotEmpty) ...[
                if (suggested.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Divider(height: 17, color: theme.borderSubtle),
                  ),
                _sectionHeading(context, t.franchiseDialog.allTitles),
                SliverList.builder(
                  itemCount: others.length,
                  itemBuilder: (_, index) =>
                      _mediaRow(context, others[index], t),
                ),
              ],
            ],
          );
        }
        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final row = rows[index];
            final checked = isSelected(row.id);
            return ListTile(
              dense: true,
              enabled: enabled,
              selected: checked,
              selectedTileColor: theme.bgHover,
              onTap: enabled ? () => onSelect(row) : null,
              leading: Icon(
                single
                    ? (checked ? LucideIcons.circleCheck : LucideIcons.circle)
                    : (checked ? LucideIcons.squareCheck : LucideIcons.square),
                size: 18,
              ),
              title: Text(row.title),
              trailing: row.number == null
                  ? null
                  : Text(
                      row.number.toString(),
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
            );
          },
        );
      },
    );
  }

  Widget _sectionHeading(BuildContext context, String label) =>
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: TsundokuTheme.of(context).textSecondary),
          ),
        ),
      );

  Widget _mediaRow(BuildContext context, _Choice row, Translations t) {
    final item = row.item!;
    final theme = TsundokuTheme.of(context);
    final checked = isSelected(row.id);
    final unit = switch (item.type) {
      MediaType.book when (item.totalPages ?? 0) > 0 => t.card.pagesTotal(
        total: item.totalPages!,
      ),
      MediaType.book || MediaType.manga when (item.totalChapters ?? 0) > 0 =>
        t.card.chaptersTotal(total: item.totalChapters!),
      MediaType.book || MediaType.manga when (item.totalVolumes ?? 0) > 0 =>
        '${item.totalVolumes} ${t.detail.volumesLabel.toLowerCase()}',
      MediaType.book
          when item.format != 'light_novel' && item.format != 'web_novel' =>
        t.detail.pagesLabel,
      MediaType.book || MediaType.manga => t.detail.chaptersLabel,
      MediaType.tvshow when (item.totalEpisodesCount ?? 0) > 0 =>
        t.card.episodesTotal(total: item.totalEpisodesCount!),
      MediaType.tvshow => t.detail.episodesLabel,
      MediaType.game when (item.hoursPlayed ?? 0) > 0 => t.card.hours(
        hours: item.hoursPlayed!,
      ),
      MediaType.game => t.franchise.hours,
      MediaType.movie when (item.durationMinutes ?? 0) > 0 => t.card.movie(
        minutes: item.durationMinutes!,
      ),
      MediaType.movie => t.detail.durationLabel,
    };
    final metadata = [
      if (item.releaseYear != null) '${item.releaseYear}',
      unit,
      statusLabel(item.status, t),
    ].join(' · ');
    final cover = item.coverUrl;
    return ListTile(
      key: ValueKey(row.id),
      dense: true,
      minTileHeight: 54,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      enabled: enabled,
      selected: checked,
      selectedTileColor: theme.bgHover,
      onTap: enabled ? () => onSelect(row) : null,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          width: 32,
          height: 44,
          child: cover == null || cover.isEmpty
              ? ColoredBox(
                  color: theme.bgSurface,
                  child: Icon(
                    LucideIcons.image,
                    size: 15,
                    color: theme.textMuted,
                  ),
                )
              : TsundokuImage(src: cover, blurred: item.isCoverBlurred),
        ),
      ),
      title: Text(row.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        metadata,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: theme.textMuted,
          fontSize: 12,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      trailing: Icon(
        checked ? LucideIcons.squareCheck : LucideIcons.square,
        size: 18,
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String placeholder;
  final bool enabled;
  final VoidCallback onChanged;

  const _SearchField({
    required this.controller,
    required this.placeholder,
    required this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => TsundokuTextField(
    controller: controller,
    placeholder: placeholder,
    enabled: enabled,
    prefixIcon: const Icon(LucideIcons.search, size: 16),
    onChanged: (_) => onChanged(),
  );
}

class _CancelButton extends ConsumerWidget {
  final bool disabled;

  const _CancelButton({this.disabled = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TsundokuButton(
    variant: ButtonVariant.ghost,
    disabled: disabled,
    onPressed: () => Navigator.of(context).pop(),
    child: Text(ref.watch(tProvider).common.cancel),
  );
}

class _DialogFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget child;
  final List<Widget> actions;
  final ValueChanged<Object?>? onDismissed;
  final String? error;
  final bool busy;
  final double width;
  final double height;

  const _DialogFrame({
    required this.title,
    required this.child,
    required this.actions,
    this.subtitle,
    this.leading,
    this.onDismissed,
    this.error,
    this.busy = false,
    this.width = 540,
    this.height = 490,
  });

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) onDismissed?.call(result);
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        elevation: 0,
        backgroundColor: theme.bgCard,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: theme.borderSubtle),
          borderRadius: BorderRadius.circular(12),
        ),
        child: SizedBox(
          width: width,
          height: height,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    ?leading,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleLarge,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: theme.textMuted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(child: child),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(color: theme.dangerText),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
