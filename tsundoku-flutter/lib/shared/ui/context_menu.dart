/// Global context menu. It flips at viewport edges, places submenus on the
/// available side, supports hold-to-delete, and closes on escape, scroll, or
/// an outside press.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../i18n/index.dart';
import '../theme/tsundoku_tokens.dart';
import 'context_menu_controller.dart';
import 'hold_to_delete.dart';
import 'tsundoku_scroll.dart';

/// Maps configured icon names to their Lucide icons.
const Map<String, IconData> contextMenuIcons = <String, IconData>{
  'edit': LucideIcons.pencil,
  'layers': LucideIcons.layers,
  'status': LucideIcons.listChecks,
  'list': LucideIcons.list,
  'copy': LucideIcons.copy,
  'delete': LucideIcons.trash2,
  'search': LucideIcons.search,
  'logs': LucideIcons.fileText,
  'browser': LucideIcons.externalLink,
  'settings': LucideIcons.settings,
  'power': LucideIcons.power,
  'exit': LucideIcons.power,
  'download': LucideIcons.download,
  'folder': LucideIcons.folderOpen,
  'globe': LucideIcons.globe,
  'image': LucideIcons.image,
  'link': LucideIcons.link2,
  'refresh': LucideIcons.refreshCw,
  'dices': LucideIcons.dices,
  'eye': LucideIcons.eye,
  'eye-off': LucideIcons.eyeOff,
  'star': LucideIcons.star,
};

IconData? getContextMenuIcon(String? name) =>
    name == null ? null : contextMenuIcons[name];

/// Global overlay controlled by [contextMenuStoreProvider].
class ContextMenu extends ConsumerStatefulWidget {
  const ContextMenu({super.key});

  @override
  ConsumerState<ContextMenu> createState() => _ContextMenuState();
}

class _ContextMenuState extends ConsumerState<ContextMenu>
    with SingleTickerProviderStateMixin {
  ({MenuItem item, Rect anchor})? _submenu;
  OverlayEntry? _overlayEntry;

  late final AnimationController _animController = AnimationController(
    vsync: this,
    duration: Workspace.quick,
  );
  late final Animation<double> _fadeAnim = CurvedAnimation(
    parent: _animController,
    curve: Workspace.curve,
  );
  late final Animation<double> _scaleAnim = Tween<double>(
    begin: 0.95,
    end: 1.0,
  ).animate(_fadeAnim);
  late final Animation<Offset> _slideAnim = Tween<Offset>(
    begin: const Offset(0, -0.025),
    end: Offset.zero,
  ).animate(_fadeAnim);

  // Read the active menu item when the hold completes so the controller never
  // acts on a stale item.
  MenuItem? _heldItem;
  String? _heldItemId;
  String? _hintItemId;
  late final HoldToDeleteController _menuHold = HoldToDeleteController(
    HoldToDeleteOptions(
      onComplete: () {
        final held = _heldItem;
        _heldItem = null;
        _heldItemId = null;
        final active = ref.read(contextMenuStoreProvider);
        if (!active.isOpen || !identical(active.items, _lastItems)) return;
        held?.action?.call();
        _closeMenu();
      },
      onShortPress: () {
        _hintItemId = _heldItemId;
      },
      isEnabled: () => _heldItem?.disabled != true,
    ),
  );

  List<MenuItem> _lastItems = const <MenuItem>[];
  bool _wasOpen = false;
  final _panelFocusNode = FocusScopeNode();
  FocusNode? _previousFocus;

  @override
  void dispose() {
    _removeOverlayEntry();
    _animController.dispose();
    _menuHold.dispose();
    _panelFocusNode.dispose();
    super.dispose();
  }

  void _removeOverlayEntry() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _syncOverlayEntry() {
    if (!mounted) return;
    final state = ref.read(contextMenuStoreProvider);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || !state.isOpen) {
      _removeOverlayEntry();
      return;
    }
    if (_overlayEntry == null) {
      final container = ProviderScope.containerOf(context, listen: false);
      _overlayEntry = OverlayEntry(
        builder: (_) => UncontrolledProviderScope(
          container: container,
          child: Material(
            type: MaterialType.transparency,
            child: Consumer(
              builder: (overlayContext, overlayRef, _) {
                final liveState = overlayRef.watch(contextMenuStoreProvider);
                if (!liveState.isOpen) return const SizedBox.shrink();
                return _buildMenuOverlay(overlayContext, liveState);
              },
            ),
          ),
        ),
      );
      overlay.insert(_overlayEntry!);
    } else {
      _overlayEntry!.markNeedsBuild();
    }
  }

  void _resetForOpen() {
    if (!_panelFocusNode.hasFocus) {
      _previousFocus = FocusManager.instance.primaryFocus;
    }
    _menuHold.dispose();
    _animController.reset();
    _heldItem = null;
    _heldItemId = null;
    _hintItemId = null;
    _submenu = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncOverlayEntry();
      if (ref.read(contextMenuStoreProvider).isOpen) {
        if (TsundokuTheme.of(context).reducedMotion) {
          _animController.value = 1;
        } else {
          _animController.forward(from: 0);
        }
        // The overlay is inserted above an already focused route. Autofocus
        // alone cannot move focus from the invoking card into this scope.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              ref.read(contextMenuStoreProvider).isOpen &&
              _panelFocusNode.parent != null) {
            _panelFocusNode.requestFocus();
          }
        });
      }
    });
  }

  void _closeMenu() {
    _menuHold.dispose();
    ref.read(contextMenuStoreProvider.notifier).close();
  }

  Widget _buildMenuOverlay(BuildContext context, ContextMenuState state) {
    final t = ref.watch(tProvider);
    final submenu = _submenu;

    Widget panel(List<MenuItem> items) => _MenuPanel(
      items: items,
      deletingLabel: t.holdToDelete.deleting,
      hintLabel: t.holdToDelete.hint,
      expandedSubmenu: submenu?.item.id,
      onSubmenuToggle: (item, triggerContext) {
        final overlay = context.findRenderObject()! as RenderBox;
        final trigger = triggerContext.findRenderObject()! as RenderBox;
        final origin = trigger.localToGlobal(Offset.zero, ancestor: overlay);
        setState(() {
          _submenu = submenu?.item.id == item.id
              ? null
              : (item: item, anchor: origin & trigger.size);
        });
        _overlayEntry?.markNeedsBuild();
      },
      onClose: _closeMenu,
      heldItemId: _heldItemId,
      hintItemId: _hintItemId,
      menuHold: _menuHold,
      onHoldStart: (item) {
        if (_menuHold.holding || item.disabled) return;
        setState(() {
          _heldItem = item;
          _heldItemId = item.id;
        });
        _overlayEntry?.markNeedsBuild();
        _menuHold.press();
      },
      onHoldRelease: _menuHold.release,
    );

    return TsundokuScrollBarrier(
      child: FocusScope(
        node: _panelFocusNode,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            final previous = _previousFocus;
            _closeMenu();
            if (previous != null && previous.parent != null) {
              previous.requestFocus();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: ListenableBuilder(
          listenable: _menuHold.changes,
          builder: (context, _) => Stack(
            children: [
              // Close when the pointer starts outside the menu.
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => _closeMenu(),
                child: const SizedBox.expand(),
              ),
              Positioned.fill(
                child: CustomSingleChildLayout(
                  delegate: _ContextMenuLayoutDelegate(
                    tapPosition: Offset(state.x, state.y),
                  ),
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: SlideTransition(
                      position: _slideAnim,
                      child: ScaleTransition(
                        scale: _scaleAnim,
                        alignment: Alignment.topLeft,
                        child: panel(state.items),
                      ),
                    ),
                  ),
                ),
              ),
              if (submenu != null)
                Positioned.fill(
                  child: CustomSingleChildLayout(
                    delegate: _ContextMenuLayoutDelegate(
                      tapPosition: Offset.zero,
                      anchor: submenu.anchor,
                    ),
                    child: panel(submenu.item.children!),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(contextMenuStoreProvider);
    final hasOverlay = Overlay.maybeOf(context, rootOverlay: true) != null;

    if (state.isOpen && (!_wasOpen || !identical(state.items, _lastItems))) {
      _lastItems = state.items;
      _resetForOpen();
    } else if (!state.isOpen && _overlayEntry != null) {
      _previousFocus = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !ref.read(contextMenuStoreProvider).isOpen) {
          _removeOverlayEntry();
        }
      });
    } else if (state.isOpen && hasOverlay) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverlayEntry());
    }
    _wasOpen = state.isOpen;

    if (!state.isOpen || hasOverlay) return const SizedBox.shrink();
    return _buildMenuOverlay(context, state);
  }
}

class _ContextMenuLayoutDelegate extends SingleChildLayoutDelegate {
  final Offset tapPosition;
  final Rect? anchor;

  const _ContextMenuLayoutDelegate({required this.tapPosition, this.anchor});

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.max(0.0, constraints.maxWidth - 28.0),
      maxHeight: math.max(0.0, constraints.maxHeight - 28.0),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final anchor = this.anchor;
    if (anchor != null) {
      const gap = Workspace.related;
      const margin = Workspace.field;
      final right = anchor.right + gap;
      final left = anchor.left - gap - childSize.width;
      var x = anchor.left;
      var y = anchor.top - Workspace.tight - Workspace.hairline;
      if (right + childSize.width <= size.width - margin) {
        x = right;
      } else if (left >= margin) {
        x = left;
      } else {
        y = anchor.bottom + gap;
        if (y + childSize.height > size.height - margin) {
          y = anchor.top - gap - childSize.height;
        }
      }
      return Offset(
        x.clamp(
          margin,
          math.max(margin, size.width - childSize.width - margin),
        ),
        y.clamp(
          margin,
          math.max(margin, size.height - childSize.height - margin),
        ),
      );
    }

    var dx = tapPosition.dx;
    if (dx + childSize.width + 16 > size.width) {
      dx = tapPosition.dx - childSize.width;
    }
    dx = dx.clamp(12.0, math.max(12.0, size.width - childSize.width - 16.0));

    var dy = tapPosition.dy;
    if (dy + childSize.height + 16 > size.height) {
      dy = tapPosition.dy - childSize.height;
    }
    dy = dy.clamp(12.0, math.max(12.0, size.height - childSize.height - 16.0));

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _ContextMenuLayoutDelegate oldDelegate) =>
      oldDelegate.tapPosition != tapPosition || oldDelegate.anchor != anchor;
}

/// Renders menu items, submenus, and hold feedback.
class _MenuPanel extends StatelessWidget {
  final List<MenuItem> items;
  final String deletingLabel;
  final String hintLabel;
  final String? expandedSubmenu;
  final void Function(MenuItem item, BuildContext triggerContext)
  onSubmenuToggle;
  final VoidCallback onClose;
  final String? heldItemId;
  final String? hintItemId;
  final HoldToDeleteController menuHold;
  final void Function(MenuItem item) onHoldStart;
  final void Function() onHoldRelease;

  const _MenuPanel({
    required this.items,
    required this.deletingLabel,
    required this.hintLabel,
    required this.expandedSubmenu,
    required this.onSubmenuToggle,
    required this.onClose,
    required this.heldItemId,
    required this.hintItemId,
    required this.menuHold,
    required this.onHoldStart,
    required this.onHoldRelease,
  });

  double _computePanelWidth(BuildContext context) {
    const double minWidth = 248.0;
    const double maxWidth = 340.0;
    const double horizontalChrome =
        2 * (Workspace.tight + Workspace.field + Workspace.hairline);
    const double buffer = Workspace.related;

    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final textStyle = Theme.of(context).textTheme.labelMedium;

    double maxNeeded = minWidth;
    void measureItem(MenuItem item) {
      if (item.kind == 'separator') return;
      final label = item.label ?? '';
      if (label.isEmpty) return;
      final painter = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        maxLines: 1,
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final iconSpace = item.icon != null
          ? Workspace.iconSmall + Workspace.related
          : 0.0;
      final chevronSpace = (item.children?.isNotEmpty ?? false)
          ? Workspace.iconSmall
          : 0.0;
      final needed =
          painter.width + iconSpace + chevronSpace + horizontalChrome + buffer;
      painter.dispose();
      if (needed > maxNeeded) {
        maxNeeded = needed;
      }
    }

    for (final item in items) {
      measureItem(item);
    }
    return maxNeeded.clamp(minWidth, maxWidth);
  }

  @override
  Widget build(BuildContext context) {
    final panelWidth = _computePanelWidth(context);
    final th = TsundokuTheme.of(context);
    return Container(
      // Use the shared context menu palette and geometry.
      width: panelWidth,
      padding: const EdgeInsets.all(Workspace.tight),
      decoration: BoxDecoration(
        color: th.bgOverlay,
        border: Border.all(color: th.borderSubtle),
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
      ),
      constraints: const BoxConstraints(minWidth: 248, maxWidth: 340),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (items.any((item) => item.kind == 'choice'))
              Padding(
                padding: const EdgeInsets.all(Workspace.tight),
                child: Wrap(
                  spacing: Workspace.related,
                  runSpacing: Workspace.related,
                  children: [
                    for (final item in items.where(
                      (item) => item.kind == 'choice',
                    ))
                      _buildChoice(context, item),
                  ],
                ),
              ),
            for (final item in items)
              if (item.kind == 'separator')
                const _Separator()
              else if (item.kind != 'choice')
                _buildItem(item),
          ],
        ),
      ),
    );
  }

  Widget _buildChoice(BuildContext context, MenuItem item) {
    return ChoiceChip(
      selected: item.selected,
      label: Text(item.label ?? ''),
      onSelected: item.disabled
          ? null
          : (_) {
              item.action?.call();
              onClose();
            },
    );
  }

  Widget _buildItem(MenuItem item) {
    final icon = getContextMenuIcon(item.icon);
    final isSubmenu = (item.children?.isNotEmpty ?? false);
    final isExpanded = isSubmenu && expandedSubmenu == item.id;
    final isDanger = item.kind == 'danger';

    if (isSubmenu) {
      return Builder(
        builder: (context) => _MenuItemButton(
          label: item.label ?? '',
          icon: icon,
          danger: isDanger,
          disabled: item.disabled,
          active: isExpanded,
          showChevron: true,
          onTap: () => onSubmenuToggle(item, context),
        ),
      );
    }

    if (item.holdToDelete) {
      return _HoldToDeleteMenuItem(
        item: item,
        icon: icon,
        isDanger: isDanger,
        isHeld: heldItemId == item.id,
        showHint: hintItemId == item.id && menuHold.hintVisible,
        progress: heldItemId == item.id ? menuHold.progress : 0,
        holding: menuHold.holding,
        onHoldStart: () => onHoldStart(item),
        onHoldRelease: onHoldRelease,
        deletingLabel: deletingLabel,
        hintLabel: hintLabel,
      );
    }

    return _MenuItemButton(
      label: item.label ?? '',
      icon: icon,
      danger: isDanger,
      disabled: item.disabled,
      onTap: () {
        item.action?.call();
        onClose();
      },
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.symmetric(
        horizontal: Workspace.related,
        vertical: Workspace.tight,
      ),
      color: TsundokuTheme.of(context).borderSubtle,
    );
  }
}

class _MenuItemButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool danger;
  final bool disabled;
  final bool active;
  final bool showChevron;
  final VoidCallback? onTap;

  const _MenuItemButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.danger = false,
    this.disabled = false,
    this.active = false,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    return Semantics(
      button: true,
      enabled: !disabled,
      expanded: showChevron ? active : null,
      child: Material(
        color: active ? theme.roles.selected : Colors.transparent,
        animationDuration: Duration.zero,
        borderRadius: BorderRadius.circular(Workspace.radius),
        child: InkWell(
          onTap: disabled ? null : onTap,
          hoverColor: theme.bgHover,
          splashFactory: NoSplash.splashFactory,
          borderRadius: BorderRadius.circular(Workspace.radius),
          child: _MenuRowContent(
            label: label,
            icon: icon,
            danger: danger,
            disabled: disabled,
            showChevron: showChevron,
          ),
        ),
      ),
    );
  }
}

/// Tap and hold actions share geometry, but only the hold controller may
/// confirm a destructive hold. Never turn its listener into a tap action.
class _MenuRowContent extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool danger;
  final bool disabled;
  final bool showChevron;

  const _MenuRowContent({
    required this.label,
    required this.icon,
    required this.danger,
    required this.disabled,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final color = disabled
        ? theme.textMuted
        : danger
        ? theme.dangerText
        : theme.textPrimary;
    return Container(
      constraints: BoxConstraints(
        minHeight: math.max(theme.target(context), theme.rowHeight),
      ),
      padding: const EdgeInsets.symmetric(
        vertical: Workspace.tight,
        horizontal: Workspace.field,
      ),
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: Workspace.iconSmall,
              color: danger ? color : theme.textMuted,
            ),
            const SizedBox(width: Workspace.related),
          ],
          Expanded(
            child: _EllipsisTooltipText(
              label: label,
              style: Theme.of(context).textTheme.labelMedium!
                  .copyWith(color: color),
            ),
          ),
          if (showChevron)
            Icon(
              Icons.chevron_right,
              size: Workspace.iconSmall,
              color: theme.textMuted,
            ),
        ],
      ),
    );
  }
}

class _HoldToDeleteMenuItem extends StatelessWidget {
  final MenuItem item;
  final IconData? icon;
  final bool isDanger;
  final bool isHeld;
  final bool showHint;
  final double progress;
  final bool holding;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldRelease;
  final String deletingLabel;
  final String hintLabel;

  const _HoldToDeleteMenuItem({
    required this.item,
    required this.icon,
    required this.isDanger,
    required this.isHeld,
    required this.showHint,
    required this.progress,
    required this.holding,
    required this.deletingLabel,
    required this.hintLabel,
    required this.onHoldStart,
    required this.onHoldRelease,
  });

  @override
  Widget build(BuildContext context) {
    final label = isHeld && holding
        ? deletingLabel
        : showHint
        ? hintLabel
        : item.label ?? '';
    final theme = TsundokuTheme.of(context);
    return Semantics(
      enabled: !item.disabled,
      button: true,
      hint: hintLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Workspace.radius),
        child: Stack(
          children: [
            // Keep the fill in the tree to preserve the pointer and listener
            // slots.
            Positioned.fill(
              child: IgnorePointer(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (isHeld ? progress : 0.0).clamp(0.0, 1.0),
                  child: Container(color: theme.danger.withValues(alpha: .18)),
                ),
              ),
            ),
            MouseRegion(
              cursor: item.disabled
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.click,
              onExit: (_) => onHoldRelease(),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: item.disabled ? null : (_) => onHoldStart(),
                onPointerUp: item.disabled ? null : (_) => onHoldRelease(),
                onPointerCancel: item.disabled ? null : (_) => onHoldRelease(),
                child: Focus(
                  canRequestFocus: !item.disabled,
                  onFocusChange: (focused) {
                    if (!focused && isHeld) onHoldRelease();
                  },
                  onKeyEvent: (_, event) {
                    if (item.disabled ||
                        (event.logicalKey != LogicalKeyboardKey.enter &&
                            event.logicalKey != LogicalKeyboardKey.space)) {
                      return KeyEventResult.ignored;
                    }
                    if (event is KeyDownEvent) onHoldStart();
                    if (event is KeyUpEvent) onHoldRelease();
                    return KeyEventResult.handled;
                  },
                  child: Builder(
                    builder: (context) => DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Workspace.radius),
                        border: Focus.of(context).hasPrimaryFocus
                            ? Border.all(
                                color: theme.roles.ring,
                                width: Workspace.focusWidth,
                              )
                            : null,
                      ),
                      child: _MenuRowContent(
                        icon: icon,
                        label: label,
                        danger: isDanger,
                        disabled: item.disabled,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Keep short labels quiet. On large type, wrap instead of requiring hover.
class _EllipsisTooltipText extends StatelessWidget {
  final String label;
  final TextStyle style;

  const _EllipsisTooltipText({required this.label, required this.style});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(14) > 18) {
      return Text(label, style: style);
    }
    final textWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );

    if (label.isEmpty) return textWidget;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) return textWidget;
        final resolvedStyle = DefaultTextStyle.of(context).style.merge(style);
        final painter = TextPainter(
          text: TextSpan(text: label, style: resolvedStyle),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);

        final truncated = painter.didExceedMaxLines;
        painter.dispose();
        if (!truncated || Overlay.maybeOf(context) == null) {
          return textWidget;
        }
        return Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 1500),
          child: textWidget,
        );
      },
    );
  }
}
