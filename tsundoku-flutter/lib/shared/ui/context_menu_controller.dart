/// 1:1 port of `mediatracker-ui/src/shared/ui/contextMenu.svelte.ts`.
///
/// Svelte writable-сторы → Riverpod Notifier'ы. openContextMenu/closeContextMenu
/// и ListPicker-модал (activeListPickerMediaId) — та же семантика.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/index.dart';
import '../platform/platform.dart';
import 'toast.dart';

/// Context menu item. For separator `kind: 'separator'` label and action are
/// optional.
class MenuItem {
  final String id;
  final String? label;
  final String? icon;
  /// `"default" | "separator" | "danger"`.
  final String kind;
  final bool disabled;
  final void Function()? action;
  final List<MenuItem>? children;
  final String? mediaId;
  /// Requires a 1-second hold instead of a click; the menu stays open until it
  /// completes.
  final bool holdToDelete;

  const MenuItem({
    required this.id,
    this.label,
    this.icon,
    this.kind = 'default',
    this.disabled = false,
    this.action,
    this.children,
    this.mediaId,
    this.holdToDelete = false,
  });

  const MenuItem.separator()
      : this(id: 'sep', kind: 'separator');
}

@immutable
class ContextMenuState {
  final bool isOpen;
  final double x;
  final double y;
  final List<MenuItem> items;

  const ContextMenuState({
    this.isOpen = false,
    this.x = 0,
    this.y = 0,
    this.items = const <MenuItem>[],
  });
}

typedef AppMenuItemsBuilder = List<MenuItem> Function();

class ContextMenuController extends Notifier<ContextMenuState> {
  AppMenuItemsBuilder? _appMenuItemsBuilder;

  @override
  ContextMenuState build() => const ContextMenuState();

  void setAppMenuItemsBuilder(AppMenuItemsBuilder? builder) {
    _appMenuItemsBuilder = builder;
  }

  List<MenuItem> buildAppMenuItems() =>
      _appMenuItemsBuilder?.call() ?? const <MenuItem>[];

  void open(double x, double y, List<MenuItem> items) {
    state = ContextMenuState(isOpen: true, x: x, y: y, items: items);
  }

  void close() {
    state = const ContextMenuState();
  }
}

/// `export const contextMenuStore = createContextMenuStore();`
final contextMenuStoreProvider =
    NotifierProvider<ContextMenuController, ContextMenuState>(
        ContextMenuController.new);

/// Open context menu at (x, y) coordinates.
///
/// WidgetRef: хелперы вызываются из виджетов (1-в-1 с Svelte-компонентами),
/// внутри — только ref.read.
void openContextMenu(WidgetRef ref, double x, double y, List<MenuItem> items) {
  ref.read(contextMenuStoreProvider.notifier).open(x, y, items);
}

/// Opens the global app context menu, prepending link actions when
/// [targetUrl] is provided.
void openAppContextMenu(
  WidgetRef ref,
  Offset position, {
  String? targetUrl,
}) {
  final controller = ref.read(contextMenuStoreProvider.notifier);
  final appItems = controller.buildAppMenuItems();
  final trimmedUrl = targetUrl?.trim();
  if (trimmedUrl == null || trimmedUrl.isEmpty) {
    if (appItems.isEmpty) return;
    controller.open(position.dx, position.dy, appItems);
    return;
  }

  final t = ref.read(tProvider);
  controller.open(position.dx, position.dy, <MenuItem>[
    MenuItem(
      id: 'copy-link',
      label: t.contextMenu.copyLink,
      icon: 'copy',
      action: () {
        unawaited(Clipboard.setData(ClipboardData(text: trimmedUrl)));
        showToast(
          ref,
          ToastOptions(
            title: t.contextMenu.linkCopied,
            description: t.toast.descCopied,
          ),
        );
      },
    ),
    MenuItem(
      id: 'open-link-in-browser',
      label: t.contextMenu.openLinkInBrowser,
      icon: 'browser',
      action: () => unawaited(platformService.openExternalUrl(trimmedUrl)),
    ),
    if (appItems.isNotEmpty) const MenuItem.separator(),
    ...appItems,
  ]);
}

/// Wraps a link widget so secondary-clicking it opens the app context menu
/// with "Copy link" and "Open link in browser" at the top.
class LinkContextArea extends ConsumerWidget {
  final String? url;
  final Widget child;

  const LinkContextArea({
    super.key,
    required this.url,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trimmed = url?.trim();
    if (trimmed == null || trimmed.isEmpty) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapUp: (details) =>
          openAppContextMenu(ref, details.globalPosition, targetUrl: trimmed),
      child: child,
    );
  }
}

/// Close context menu.
void closeContextMenu(WidgetRef ref) {
  ref.read(contextMenuStoreProvider.notifier).close();
}

/// Media ID for the ListPicker add-to-list modal.
class ActiveListPickerMediaIdController extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? mediaId) => state = mediaId;
}

final activeListPickerMediaIdProvider =
    NotifierProvider<ActiveListPickerMediaIdController, String?>(
        ActiveListPickerMediaIdController.new);

void openListPicker(WidgetRef ref, String mediaId) {
  ref.read(activeListPickerMediaIdProvider.notifier).set(mediaId);
}

void closeListPicker(WidgetRef ref) {
  ref.read(activeListPickerMediaIdProvider.notifier).set(null);
}
