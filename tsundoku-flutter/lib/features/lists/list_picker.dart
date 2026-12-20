/// 1:1 port of `mediatracker-ui/src/features/lists/ListPicker.svelte`.
///
/// List membership picker with optimistic toggles and rollback when a write fails.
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
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.views.listPickerTitle,
                    style: TextStyle(
                      fontSize: 18, // text-lg
                      fontWeight: FontWeight.w700, // font-bold
                      color: th.textPrimary, // text-ink
                    ),
                  ),
                ),
                _CreateListButton(
                  label: t.views.listNew,
                  th: th,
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
                padding: const EdgeInsets.symmetric(vertical: 32), // py-8
                child: Text(
                  t.common.loading,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14, // text-sm
                    color: th.textMuted, // text-muted
                  ),
                ),
              )
            else if (_lists.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32), // py-8
                child: Text(
                  t.views.listPickerEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: th.textMuted),
                ),
              )
            else if (_lists.any((list) => !list.isSmart))
              Flexible(
                child: Container(
                  margin: const EdgeInsets.only(top: 16), // mt-4
                  constraints: const BoxConstraints(
                    maxHeight: 360,
                  ), // max-h-[60vh] @ 900px
                  child: TsundokuSmoothScrollView(
                    child: Column(
                      children: [
                        for (final list in _lists.where((l) => !l.isSmart))
                          _ListRow(
                            list: list,
                            included: _included.contains(list.id),
                            busy: _busyIds.contains(list.id),
                            th: th,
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
        _TriggerButton(
          label: t.views.listAddTo,
          th: th,
          onPressed: () => unawaited(_showPicker()),
        ),
        modal,
      ],
    );
  }
}

class _TriggerButton extends StatelessWidget {
  final String label;
  final TsundokuTheme th;
  final VoidCallback onPressed;

  const _TriggerButton({
    required this.label,
    required this.th,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ), // px-3 py-2.5
          decoration: BoxDecoration(
            color: th.bgSurface.withAlpha(128), // bg-surface/50
            borderRadius: BorderRadius.circular(8), // rounded-lg
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.list, // List size={15}
                size: 15,
                color: th.accentSoft, // --color-accent-soft
              ),
              const SizedBox(width: 10), // gap-2.5
              Text(
                label,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w500, // font-medium
                  color: th.textMuted, // ink-dim ≈ muted
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateListButton extends StatefulWidget {
  final String label;
  final TsundokuTheme th;
  final VoidCallback? onPressed;

  const _CreateListButton({
    required this.label,
    required this.th,
    required this.onPressed,
  });

  @override
  State<_CreateListButton> createState() => _CreateListButtonState();
}

class _CreateListButtonState extends State<_CreateListButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 6,
          ), // px-2.5 py-1.5
          decoration: BoxDecoration(
            color: _hovered ? Theme.of(context).hoverColor : Colors.transparent,
            borderRadius: BorderRadius.circular(8), // rounded-lg
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.plus, // Plus size={14}
                size: 14,
                color: widget.th.accentSoft, // text-accent-soft
              ),
              const SizedBox(width: 6), // gap-1.5
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w600, // font-semibold
                  color: widget.th.accentSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  final CustomListSummary list;
  final bool included;
  final bool busy;
  final TsundokuTheme th;
  final Translations t;
  final VoidCallback onToggle;

  const _ListRow({
    required this.list,
    required this.included,
    required this.busy,
    required this.th,
    required this.t,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: busy ? null : onToggle,
        child: Opacity(
          opacity: busy ? 0.6 : 1,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ), // px-3 py-3
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8), // rounded-lg
            ),
            child: Row(
              children: [
                Container(
                  width: 16, // h-4 w-4
                  height: 16,
                  decoration: BoxDecoration(
                    color: included
                        ? const Color(0xFF6366F1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: included
                          ? const Color(0xFF6366F1)
                          : Colors.white.withAlpha(77),
                    ),
                  ),
                  child: included
                      ? const Icon(
                          LucideIcons.check,
                          size: 11,
                          color: Colors.white,
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 12), // gap-3
                Container(
                  width: 32, // h-8 w-8
                  height: 32,
                  decoration: BoxDecoration(
                    // background: list.color ?? var(--color-accent)
                    color: _parseColor(list.color) ?? th.accent,
                    borderRadius: BorderRadius.circular(8), // rounded-lg
                  ),
                  child: const Icon(
                    LucideIcons.list,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    list.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis, // truncate
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      fontWeight: FontWeight.w500, // font-medium
                      color: th.textPrimary, // text-ink
                    ),
                  ),
                ),
                Text(
                  t.views.listTitles(count: list.itemsCount),
                  style: TextStyle(
                    fontSize: 12, // text-xs
                    color: th.textMuted, // text-muted
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The API supplies list colors as hex strings.
  Color? _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length != 6) return null;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 | value);
  }
}
