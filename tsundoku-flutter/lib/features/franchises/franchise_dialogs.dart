import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/api/franchises.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/text_field.dart';
import '../../widgets/media-detail/detail_formatters.dart' show isAnime;

Future<String?> showManualFranchiseDialog(
  BuildContext context,
  MediaItem item,
) {
  if (item.franchiseId != null) return Future.value(null);
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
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
    if (item.franchiseId == null &&
        _category(item) == category &&
        !excluded.contains(item.id))
      item,
];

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
  late var _library = _api.getAllMediaMembers();
  final _title = TextEditingController();
  final _search = TextEditingController();
  final _selected = <String>{};
  String? _groupId;
  String? _error;
  bool _existing = false;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _search.dispose();
    super.dispose();
  }

  void _switchMode(bool existing) {
    setState(() {
      _existing = existing;
      _search.clear();
      _error = null;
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
          ..._selected,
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
    final enabled = _existing ? _groupId != null : _selected.isNotEmpty;
    return _DialogFrame(
      title: labels.manualTitle,
      subtitle: widget.item.title,
      busy: _saving,
      error: _error,
      actions: [
        _CancelButton(disabled: _saving),
        TsundokuButton(
          variant: ButtonVariant.primary,
          disabled: !enabled,
          loading: _saving,
          onPressed: enabled ? _save : null,
          child: Text(_existing ? labels.addToGroup : labels.createGroup),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TsundokuButton(
                variant: _existing
                    ? ButtonVariant.ghost
                    : ButtonVariant.secondary,
                disabled: _saving,
                onPressed: () => _switchMode(false),
                child: Text(labels.newGroup),
              ),
              TsundokuButton(
                variant: _existing
                    ? ButtonVariant.secondary
                    : ButtonVariant.ghost,
                disabled: _saving,
                onPressed: () => _switchMode(true),
                child: Text(labels.existingGroup),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_existing) ...[
            TsundokuTextField(
              controller: _title,
              enabled: !_saving,
              placeholder: labels.groupTitle,
            ),
            const SizedBox(height: 8),
          ],
          _SearchField(
            controller: _search,
            placeholder: _existing ? labels.searchGroups : labels.searchItems,
            enabled: !_saving,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _ChoiceList(
              future: _library,
              query: _search.text,
              single: _existing,
              enabled: !_saving,
              emptyText: _existing ? labels.noGroups : labels.noItems,
              isSelected: (id) =>
                  _existing ? _groupId == id : _selected.contains(id),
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
              onRetry: () =>
                  setState(() => _library = _api.getAllMediaMembers()),
              onSelect: (choice) => setState(() {
                final id = choice.id;
                if (_existing) {
                  _groupId = id;
                } else if (!_selected.add(id)) {
                  _selected.remove(id);
                }
              }),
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
  String? _error;
  bool _saving = false;

  List<String> get _memberIds => _members.map((item) => item.id).toList();
  bool get _tooFew =>
      _members.length < 2 && _members.length < _originalIds.length;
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
      barrierDismissible: false,
      builder: (_) => _MemberPicker(
        api: _api,
        category: widget.details.summary.mediaType,
        excluded: _memberIds.toSet(),
      ),
    );
    if (mounted && selected != null) {
      setState(() => _members.addAll(selected));
    }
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
              onReorderItem: (from, to) => setState(() {
                _members.insert(to, _members.removeAt(from));
              }),
              itemBuilder: (context, index) {
                final item = _members[index];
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
                          : () => setState(() => _members.removeAt(index)),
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
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = TsundokuTheme.of(context);
    return FutureBuilder<List<MediaItem>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(child: Text(ref.watch(tProvider).common.loading));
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
                TsundokuButton(
                  onPressed: onRetry,
                  child: Text(ref.watch(tProvider).common.retry),
                ),
              ],
            ),
          );
        }
        final search = query.trim().toLowerCase();
        final rows = choices(snapshot.data ?? [])
            .where((row) => row.title.toLowerCase().contains(search))
            .toList();
        if (rows.isEmpty) return Center(child: Text(emptyText));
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
  final Widget child;
  final List<Widget> actions;
  final String? error;
  final bool busy;

  const _DialogFrame({
    required this.title,
    required this.child,
    required this.actions,
    this.subtitle,
    this.error,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        elevation: 0,
        backgroundColor: theme.bgCard,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: theme.borderSubtle),
          borderRadius: BorderRadius.circular(12),
        ),
        child: SizedBox(
          width: 540,
          height: 490,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
