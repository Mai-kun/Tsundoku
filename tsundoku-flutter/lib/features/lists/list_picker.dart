library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/dtos.dart';
import '../../shared/ui/modal.dart';
import '../../shared/ui/tsundoku_scroll.dart';
import '../../shared/ui/toast.dart';
import 'create_list_modal.dart' show customListColor, customListForeground;

/// Adds individual titles and returns confirmed memberships. The server
/// acknowledges an existing link and a newly created one in the same way.
Future<Set<String>> pickListForSelection(
  BuildContext context, {
  required Set<String> mediaIds,
  required bool Function() isCurrent,
}) async {
  final confirmed = <String>{};
  await showDialog<void>(
    context: context,
    builder: (_) => _SelectionPicker(
      mediaIds: mediaIds,
      isCurrent: isCurrent,
      confirmed: confirmed,
    ),
  );
  return confirmed;
}

class _SelectionPicker extends ConsumerStatefulWidget {
  const _SelectionPicker({
    required this.mediaIds,
    required this.isCurrent,
    required this.confirmed,
  });

  final Set<String> mediaIds;
  final bool Function() isCurrent;
  final Set<String> confirmed;

  @override
  ConsumerState<_SelectionPicker> createState() => _SelectionPickerState();
}

class _SelectionPickerState extends ConsumerState<_SelectionPicker> {
  List<CustomListSummary>? _lists;
  CustomListSummary? _target;
  Object? _error;
  bool _running = false;
  bool _stopping = false;
  final _unconfirmed = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!widget.isCurrent()) return;
    if (_error != null) setState(() => _error = null);
    try {
      final lists = await ref.read(apiClientProvider).getLists();
      if (!mounted) return;
      setState(() => _lists = lists.where((list) => !list.isSmart).toList());
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _add(CustomListSummary list) async {
    if (_running || list.isSmart) return;
    if (!widget.isCurrent()) {
      setState(() {});
      return;
    }
    final api = ref.read(apiClientProvider);
    setState(() {
      _target = list;
      _running = true;
      _stopping = false;
      _error = null;
    });
    // Serialize writes so stopping only needs to drain one request. A retry
    // skips all confirmed IDs, including those confirmed before cancellation.
    for (final id in widget.mediaIds) {
      if (_stopping || !widget.isCurrent()) break;
      if (widget.confirmed.contains(id)) continue;
      try {
        await api.addMediaToList(list.id, id);
        if (!mounted) return;
        widget.confirmed.add(id);
        _unconfirmed.remove(id);
      } catch (error) {
        if (!mounted) return;
        _unconfirmed.add(id);
        _error ??= error;
      }
      setState(() {});
    }
    setState(() => _running = false);
  }

  void _stop() => setState(() => _stopping = true);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final total = widget.mediaIds.length;
    final count = widget.confirmed.length;
    final pending = total - count - _unconfirmed.length;
    final current = widget.isCurrent();
    final target = _target;
    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _running) _stop();
      },
      child: Dialog(
        backgroundColor: th.bgCard,
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 440,
          child: TsundokuSmoothScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    target == null ? t.selectFlow.choose : t.selectFlow.add,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (target != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      t.selectFlow.confirmed(
                        name: target.name,
                        count: count,
                        total: total,
                      ),
                    ),
                  ),
                  if (_unconfirmed.isNotEmpty)
                    Text(t.selectFlow.unconfirmed(count: _unconfirmed.length)),
                  if (pending > 0 && !_running)
                    Text(t.selectFlow.pending(count: pending)),
                ],
                if (!current)
                  Text(t.selectFlow.changed)
                else if (target == null) ...[
                  Text(t.selectFlow.selected(count: total)),
                  if (_lists case final lists?)
                    if (lists.isEmpty)
                      Text(t.selectFlow.empty)
                    else
                      for (final list in lists)
                        OutlinedButton(
                          key: ValueKey('selection-list-${list.id}'),
                          onPressed: () => _add(list),
                          child: Text(list.name),
                        )
                  else if (_error == null)
                    Text(t.common.loading),
                ],
                if (current && !_running && _error != null)
                  Text(
                    errorMessage(_error!, ref.watch(i18nProvider)),
                    style: TextStyle(color: th.dangerText),
                  ),
                if (_running)
                  TextButton(
                    key: const ValueKey('selection-stop'),
                    onPressed: _stopping ? null : _stop,
                    child: Text(
                      _stopping ? t.selectFlow.stopping : t.selectFlow.stop,
                    ),
                  )
                else
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        key: const ValueKey('selection-close'),
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          target == null ? t.common.cancel : t.common.close,
                        ),
                      ),
                      if (current &&
                          (target == null ? _error != null : count < total))
                        FilledButton(
                          key: const ValueKey('selection-retry'),
                          onPressed: target == null
                              ? _load
                              : () => _add(target),
                          child: Text(t.common.retry),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ListPicker extends ConsumerStatefulWidget {
  final String mediaId;
  final bool isOpen;
  final VoidCallback? onClose;
  final VoidCallback? onChanged;

  /// The app supplies the action that opens the list creation dialog.
  final VoidCallback? onCreateList;

  /// Show the standalone trigger only when the caller provides no close callback.
  final bool showTrigger;

  const ListPicker({
    super.key,
    required this.mediaId,
    this.isOpen = false,
    this.onClose,
    this.onChanged,
    this.onCreateList,
    this.showTrigger = true,
  });

  @override
  ConsumerState<ListPicker> createState() => ListPickerState();
}

class ListPickerState extends ConsumerState<ListPicker> {
  bool _open = false;
  bool _loading = false;
  List<CustomListSummary> _lists = const <CustomListSummary>[];
  List<String> _included = const <String>[];
  List<String> _busyIds = const <String>[];

  @override
  void initState() {
    super.initState();
    // $effect: isOpen → showPicker.
    if (widget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showPicker());
      });
    }
  }

  @override
  void didUpdateWidget(ListPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      unawaited(_showPicker());
    }
  }

  void _handleClose() {
    setState(() => _open = false);
    widget.onClose?.call();
  }

  Future<void> _showPicker() async {
    setState(() {
      _open = true;
      _loading = true;
    });
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    final api = ref.read(apiClientProvider);
    try {
      final results = await Future.wait([
        api.getLists(),
        api.getListsForMedia(widget.mediaId),
      ]);
      if (!mounted) return;
      setState(() {
        _lists = results[0] as List<CustomListSummary>;
        _included = results[1] as List<String>;
      });
    } catch (error) {
      if (!mounted) return;
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(CustomListSummary list) async {
    if (list.isSmart || _busyIds.contains(list.id)) return;
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    final api = ref.read(apiClientProvider);

    final wasIncluded = _included.contains(list.id);
    final prevLists = _lists;
    setState(() {
      _included = wasIncluded
          ? _included.where((id) => id != list.id).toList()
          : [..._included, list.id];
      // Optimistically update the displayed item count badge for the toggled list.
      _lists = [
        for (final l in _lists)
          if (l.id == list.id)
            CustomListSummary(
              id: l.id,
              name: l.name,
              description: l.description,
              icon: l.icon,
              color: l.color,
              itemsCount: (l.itemsCount + (wasIncluded ? -1 : 1)).clamp(
                0,
                1 << 30,
              ),
              updatedAt: l.updatedAt,
              previewCovers: l.previewCovers,
              isSmart: l.isSmart,
              smartQueryJson: l.smartQueryJson,
            )
          else
            l,
      ];
      _busyIds = [..._busyIds, list.id];
    });
    try {
      if (wasIncluded) {
        await api.removeMediaFromList(list.id, widget.mediaId);
      } else {
        await api.addMediaToList(list.id, widget.mediaId);
      }
      if (mounted) widget.onChanged?.call();
      if (!mounted) return;
      showToast(
        ref,
        ToastOptions(
          title: wasIncluded
              ? t.views.listRemoved(name: list.name)
              : t.views.listAdded(name: list.name),
          description: t.toast.descCreated,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _lists = prevLists;
        _included = wasIncluded
            ? [..._included, list.id]
            : _included.where((id) => id != list.id).toList();
      });
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busyIds = _busyIds.where((id) => id != list.id).toList();
        });
      }
    }
  }

  /// Reload list membership after a new list is saved.
  Future<void> refreshLists() async {
    final t = ref.read(tProvider);
    final locale = ref.read(i18nProvider);
    try {
      final lists = await ref.read(apiClientProvider).getLists();
      if (!mounted) return;
      setState(() => _lists = lists);
    } catch (error) {
      if (!mounted) return;
      showToast(
        ref,
        ToastOptions(
          title: t.toast.actionFailed,
          description: errorMessage(error, locale),
          type: ToastType.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final modal = TsundokuModal(
      isOpen: _open,
      onClose: _handleClose,
      size: ModalSize.md,
      contentPadding: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(th.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Workspace.related,
              children: [
                Text(t.views.listPickerTitle, style: Theme.of(context).textTheme.titleLarge),
                TextButton.icon(
                  icon: const Icon(LucideIcons.plus),
                  label: Text(t.views.listNew),
                  onPressed: widget.onCreateList,
                ),
              ],
            ),
            if (!_loading && _lists.any((list) => list.isSmart))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  t.views.smartMembershipHint,
                  style: TextStyle(fontSize: 13, color: th.textMuted),
                ),
              ),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  t.common.loading,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: th.textMuted,
                  ),
                ),
              )
            else if (_lists.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  t.views.listPickerEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: th.textMuted),
                ),
              )
            else if (_lists.any((list) => !list.isSmart))
              Flexible(
                child: Container(
                  margin: const EdgeInsets.only(top: 16),
                  constraints: const BoxConstraints(
                    maxHeight: 360,
                  ),
                  child: TsundokuSmoothScrollView(
                    child: Column(
                      children: [
                        for (final list in _lists.where((l) => !l.isSmart))
                          _ListRow(
                            list: list,
                            included: _included.contains(list.id),
                            busy: _busyIds.contains(list.id),
                            t: t,
                            onToggle: () => unawaited(_toggle(list)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    // The standalone picker begins with a trigger rather than an open dialog.
    if (!widget.showTrigger || widget.onClose != null) {
      return modal;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          icon: const Icon(LucideIcons.list),
          label: Text(t.views.listAddTo),
          onPressed: () => unawaited(_showPicker()),
        ),
        modal,
      ],
    );
  }
}

class _ListRow extends StatelessWidget {
  final CustomListSummary list;
  final bool included;
  final bool busy;
  final Translations t;
  final VoidCallback onToggle;

  const _ListRow({
    required this.list,
    required this.included,
    required this.busy,
    required this.t,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final color = customListColor(list.color);
    return CheckboxListTile(
      value: included,
      onChanged: busy ? null : (_) => onToggle(),
      contentPadding: EdgeInsets.zero,
      secondary: CircleAvatar(
        radius: Workspace.inset,
        backgroundColor: color,
        foregroundColor: customListForeground(color),
        child: const Icon(LucideIcons.list, size: Workspace.iconSmall),
      ),
      title: Text(list.name),
      subtitle: Text(t.views.listTitles(count: list.itemsCount)),
    );
  }
}
