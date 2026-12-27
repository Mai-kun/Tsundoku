/// Anchors a popover to its trigger, flipping or clamping it at viewport
/// edges. Hover mode defers closing to allow moving the pointer into the
/// menu.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_tokens.dart';
import 'tsundoku_scroll.dart';

/// Selectable popover option.
class PopoverOption<T> {
  final T value;
  final String label;

  /// Optional leading icon for the option row.
  final IconData? leading;

  const PopoverOption({required this.value, required this.label, this.leading});
}

/// `"bottom" | "bottom-start" | "bottom-end" | "top"`.
enum PopoverPlacement { bottom, bottomStart, bottomEnd, top }

/// State passed to the trigger builder.
class PopoverTriggerContext {
  final bool isOpen;
  const PopoverTriggerContext({required this.isOpen});
}

/// State passed to the option builder.
class PopoverOptionContext<T> {
  final PopoverOption<T> option;
  final bool selected;
  const PopoverOptionContext({required this.option, required this.selected});
}

/// State passed to the footer builder.
class PopoverFooterContext {
  final void Function() close;
  const PopoverFooterContext({required this.close});
}

/// Global coordinator ensuring only one popover is open at any time.
/// Like the browser native [popover] behavior, opening any popover
/// automatically dismisses any previously active popover.
class PopoverCoordinator {
  PopoverCoordinator._();
  static final PopoverCoordinator instance = PopoverCoordinator._();

  VoidCallback? _activeDismiss;
  ModalRoute<dynamic>? _route;
  LocalHistoryEntry? _entry;

  /// Registers an opened popover. If another popover is currently open,
  /// its dismiss callback is invoked immediately.
  void registerOpen(BuildContext context, VoidCallback dismiss) {
    if (_activeDismiss == dismiss) return;
    closeAll();
    _activeDismiss = dismiss;
    final route = ModalRoute.of(context);
    _route = route;
    if (route == null) return;
    // Let Back dismiss the menu on its own route, including inside dialogs
    // and on Home where the next Back should bubble to the platform.
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        if (_activeDismiss == dismiss) closeAll();
      },
    );
    _entry = entry;
    route.addLocalHistoryEntry(entry);
  }

  /// Unregisters the dismiss callback if it was active.
  void unregister(VoidCallback dismiss) {
    if (_activeDismiss == dismiss) {
      _activeDismiss = null;
      _route = null;
      final entry = _entry;
      _entry = null;
      entry?.remove();
    }
  }

  // The shell can veto route pops when it owns navigation history.
  // Leave a menu behind a newer dialog alone until its route is current.
  bool dismissIfCurrent() {
    if (_route?.isCurrent != true) return false;
    closeAll();
    return true;
  }

  /// Closes the currently active popover if any.
  void closeAll() {
    final active = _activeDismiss;
    if (active == null) return;
    unregister(active);
    active();
  }
}

const double _edge = 8;
const double _gapBelowTrigger = 8;

/// Anchored menu with a custom trigger builder.
/// [PopoverTriggerContext.isOpen] reflects visibility.
class TsundokuPopoverMenu<T> extends StatefulWidget {
  final String id;
  final List<PopoverOption<T>> options;
  final T selected;
  final void Function(T value) onSelect;
  final Widget Function(BuildContext context, PopoverTriggerContext ctx)
  trigger;
  final PopoverPlacement placement;
  final bool matchTriggerWidth;

  /// Open on hover and close after [closeDelay] ms.
  final bool openOnHover;
  final int closeDelay;
  final String label;
  final String optionClass;
  final Widget Function(BuildContext, PopoverFooterContext)? footer;

  /// Overrides the option row. A null builder uses the standard row.
  final Widget Function(BuildContext, PopoverOptionContext<T>)? optionBuilder;
  final bool initiallyOpen;
  final bool enabled;

  const TsundokuPopoverMenu({
    super.key,
    required this.id,
    required this.options,
    required this.selected,
    required this.onSelect,
    required this.trigger,
    this.placement = PopoverPlacement.bottomStart,
    this.matchTriggerWidth = false,
    this.openOnHover = false,
    this.closeDelay = 180,
    required this.label,
    this.optionClass = '',
    this.footer,
    this.optionBuilder,
    this.initiallyOpen = false,
    this.enabled = true,
  });

  @override
  State<TsundokuPopoverMenu<T>> createState() => _TsundokuPopoverMenuState<T>();
}

class _TsundokuPopoverMenuState<T> extends State<TsundokuPopoverMenu<T>>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portalController = OverlayPortalController();
  final GlobalKey _triggerKey = GlobalKey();
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;
  Rect? _lastKnownTriggerRect;
  Timer? _closeTimer;
  bool _isOpen = false;
  final _triggerFocus = FocusNode();
  final _menuFocus = FocusScopeNode();
  FocusNode? _focusedChild;
  bool _focused = false;
  bool _openedByHover = false;

  @override
  void didUpdateWidget(covariant TsundokuPopoverMenu<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !widget.enabled) _hide();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isOpen && TsundokuTheme.of(context).reducedMotion) {
      _animController.value = 1;
    }
  }

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: Workspace.quick,
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Workspace.curve,
    );
    _scaleAnim = Tween<double>(begin: 0.96, end: 1.0).animate(_fadeAnim);
    if (widget.initiallyOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _show();
      });
    }
  }

  void _toggle() {
    if (_isOpen) {
      _hide();
    } else {
      _show();
    }
  }

  void _show({bool hover = false}) {
    if (!widget.enabled) return;
    _openedByHover = hover;
    _focusedChild = _triggerFocus.hasFocus && !_triggerFocus.hasPrimaryFocus
        ? FocusManager.instance.primaryFocus
        : null;
    _cancelPendingClose();
    PopoverCoordinator.instance.registerOpen(context, _hide);
    setState(() => _isOpen = true);
    _portalController.show();
    if (TsundokuTheme.of(context).reducedMotion) {
      _animController.value = 1;
    } else {
      _animController.forward();
    }
    if (!hover) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isOpen && _menuFocus.parent != null) {
          _menuFocus.requestFocus();
        }
      });
    }
  }

  void _hide() {
    _cancelPendingClose();
    PopoverCoordinator.instance.unregister(_hide);
    if (!mounted) return;
    if (_isOpen) {
      if (!_openedByHover &&
          _menuFocus.hasFocus &&
          _triggerFocus.canRequestFocus &&
          ModalRoute.of(context)?.isCurrent != false) {
        final child = _focusedChild;
        if (child != null &&
            _triggerFocus.descendants.contains(child) &&
            child.canRequestFocus) {
          child.requestFocus();
        } else {
          _triggerFocus.requestFocus();
        }
      }
      _focusedChild = null;
      setState(() => _isOpen = false);
      void finish() {
        if (mounted && !_isOpen && _portalController.isShowing) {
          _portalController.hide();
        }
      }

      if (TsundokuTheme.of(context).reducedMotion ||
          _animController.isDismissed) {
        _animController.reset();
        finish();
      } else {
        _animController.reverse().then((_) => finish());
      }
    }
  }

  void _select(T value) {
    if (!widget.enabled) return;
    widget.onSelect(value);
    // A single-value select closes right after picking.
    if (!_isOpen) return;
    _hide();
  }

  Rect? _triggerRect(BuildContext context) {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.attached) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      _lastKnownTriggerRect = rect;
      return rect;
    }
    return _lastKnownTriggerRect;
  }

  /* Hover mode: the cursor has to cross the gap between trigger and menu, so
     the close is deferred and cancelled again as soon as the menu is entered. */
  void _scheduleClose() {
    if (!widget.openOnHover) return;
    _cancelPendingClose();
    _closeTimer = Timer(Duration(milliseconds: widget.closeDelay), _hide);
  }

  void _cancelPendingClose() {
    _closeTimer?.cancel();
    _closeTimer = null;
  }

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_hide);
    _cancelPendingClose();
    _triggerFocus.dispose();
    _menuFocus.dispose();
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final triggerContext = PopoverTriggerContext(isOpen: _isOpen);

    final theme = TsundokuTheme.of(context);
    final trigger = Semantics(
      key: _triggerKey,
      button: true,
      expanded: _isOpen,
      enabled: widget.enabled,
      label: widget.label,
      excludeSemantics: true,
      focused: _focused,
      focusable: widget.enabled,
      onTap: widget.enabled ? _toggle : null,
      child: MouseRegion(
        cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: widget.openOnHover && widget.enabled
            ? (_) {
                _cancelPendingClose();
                if (!_isOpen) _show(hover: true);
              }
            : null,
        onExit: widget.openOnHover ? (_) => _scheduleClose() : null,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            focusNode: _triggerFocus,
            canRequestFocus: widget.enabled,
            onFocusChange: (focus) => setState(() => _focused = focus),
            onTap: widget.enabled ? _toggle : null,
            borderRadius: BorderRadius.circular(Workspace.radius),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Workspace.radius),
                border: _focused
                    ? Border.all(
                        color: theme.roles.ring,
                        width: Workspace.focusWidth,
                      )
                    : null,
              ),
              // Keep a single Tab stop while allowing an explicit focus
              // request from a custom trigger, including after dismissal.
              child: Focus(
                canRequestFocus: false,
                descendantsAreFocusable: widget.enabled,
                descendantsAreTraversable: false,
                child: widget.trigger(context, triggerContext),
              ),
            ),
          ),
        ),
      ),
    );

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (menuContext) {
        final triggerRect = _triggerRect(menuContext);
        final width = widget.matchTriggerWidth
            ? (triggerRect?.width ?? 140.0)
            : null;

        final menu = Material(
          color: theme.bgOverlay,
          surfaceTintColor: Colors.transparent,
          elevation: 3,
          animationDuration: Duration.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Workspace.panelRadius),
            side: BorderSide(color: theme.borderSubtle),
          ),
          child: Container(
            padding: const EdgeInsets.all(Workspace.tight),
            constraints: BoxConstraints(
              minWidth: widget.matchTriggerWidth
                  ? (triggerRect?.width ?? 110)
                  : 110,
              maxWidth:
                  width ?? 240, // compact 110-240px instead of bloated width
            ),
            child: IntrinsicWidth(
              child: TsundokuSmoothScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in widget.options)
                      _MenuOptionButton<T>(
                        option: option,
                        selected: option.value == widget.selected,
                        onSelect: _select,

                        optionBuilder: widget.optionBuilder,
                      ),
                    if (widget.footer != null)
                      Container(
                        margin: const EdgeInsets.only(top: Workspace.tight),
                        padding: const EdgeInsets.all(Workspace.related),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(color: theme.borderSubtle),
                          ),
                        ),
                        child: widget.footer!(
                          menuContext,
                          PopoverFooterContext(close: _hide),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        final scaleAlignment = switch (widget.placement) {
          PopoverPlacement.top => Alignment.bottomCenter,
          PopoverPlacement.bottomEnd => Alignment.topRight,
          PopoverPlacement.bottom => Alignment.topCenter,
          PopoverPlacement.bottomStart => Alignment.topLeft,
        };
        final slideAnim = Tween<Offset>(
          begin: Offset(
            0,
            widget.placement == PopoverPlacement.top ? 0.03 : -0.03,
          ),
          end: Offset.zero,
        ).animate(_fadeAnim);

        return ExcludeSemantics(
          excluding: !_isOpen,
          child: IgnorePointer(
            ignoring: !_isOpen,
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.escape): _hide,
              },
              child: FocusScope(
                node: _menuFocus,
                canRequestFocus: _isOpen,
                descendantsAreFocusable: _isOpen,
                autofocus: _isOpen && !_openedByHover,
                child: TapRegion(
                  groupId: widget.id,
                  onTapOutside: (_) => _hide(),
                  child: CustomSingleChildLayout(
                    delegate: _PopoverLayoutDelegate(
                      triggerRect: triggerRect,
                      placement: widget.placement,
                      matchTriggerWidth: widget.matchTriggerWidth,
                    ),
                    child: FadeTransition(
                      opacity: _fadeAnim,
                      child: SlideTransition(
                        position: slideAnim,
                        child: ScaleTransition(
                          scale: _scaleAnim,
                          alignment: scaleAlignment,
                          child: MouseRegion(
                            onEnter: (_) {
                              if (widget.openOnHover) _cancelPendingClose();
                            },
                            onExit: (_) {
                              if (widget.openOnHover) _scheduleClose();
                            },
                            child: TsundokuScrollBarrier(child: menu),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: TapRegion(groupId: widget.id, child: trigger),
    );
  }
}

class _MenuOptionButton<T> extends StatelessWidget {
  final PopoverOption<T> option;
  final bool selected;
  final void Function(T value) onSelect;
  final Widget Function(BuildContext, PopoverOptionContext<T>)? optionBuilder;

  const _MenuOptionButton({
    required this.option,
    required this.selected,
    required this.onSelect,
    this.optionBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final content = optionBuilder?.call(
      context,
      PopoverOptionContext<T>(option: option, selected: selected),
    );
    final ink = selected ? th.roles.link : th.textPrimary;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? th.roles.selected : Colors.transparent,
        animationDuration: Duration.zero,
        borderRadius: BorderRadius.circular(Workspace.radius),
        child: InkWell(
          onTap: () => onSelect(option.value),
          borderRadius: BorderRadius.circular(Workspace.radius),
          hoverColor: th.bgHover,
          child: Container(
            constraints: BoxConstraints(
              minHeight: th
                  .target(context)
                  .clamp(th.rowHeight, double.infinity),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: Workspace.field,
              vertical: Workspace.tight,
            ),
            child:
                content ??
                Row(
                  children: [
                    if (option.leading != null) ...[
                      Icon(
                        option.leading,
                        size: Workspace.iconSmall,
                        color: ink,
                      ),
                      const SizedBox(width: Workspace.related),
                    ],
                    Expanded(
                      child: Text(
                        option.label,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: ink,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check, size: Workspace.iconSmall, color: ink),
                  ],
                ),
          ),
        ),
      ),
    );
  }
}

/// Single-value select backed by a popover.
class TsundokuSelect<T> extends StatelessWidget {
  final String id;
  final List<PopoverOption<T>> options;
  final T value;
  final void Function(T value) onChange;
  final String placeholder;
  final bool disabled;

  /// Trigger accessibility label. Defaults to the selected option's label.
  final String? label;
  final bool matchTriggerWidth;
  final double? width;
  final double? height;

  const TsundokuSelect({
    super.key,
    required this.id,
    required this.options,
    required this.value,
    required this.onChange,
    this.placeholder = '',
    this.disabled = false,
    this.label,
    this.matchTriggerWidth = true,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final selectedLabel =
        options
            .where((o) => o.value == value)
            .map((o) => o.label)
            .firstOrNull ??
        placeholder;

    final th = TsundokuTheme.of(context);
    final minHeight = th.target(context);
    return TsundokuPopoverMenu<T>(
      id: id,
      enabled: !disabled,
      options: options,
      selected: value,
      onSelect: onChange,
      label: label == null || label == selectedLabel
          ? selectedLabel
          : '$label, $selectedLabel',
      matchTriggerWidth: matchTriggerWidth,
      trigger: (context, ctx) => AnimatedContainer(
        duration: th.motion(Workspace.quick),
        curve: Workspace.curve,
        width: width,
        constraints: BoxConstraints(
          minHeight: (height ?? minHeight).clamp(minHeight, double.infinity),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: Workspace.field,
          vertical: Workspace.tight,
        ),
        decoration: BoxDecoration(
          color: disabled
              ? th.roles.subdued
              : ctx.isOpen
              ? th.roles.selected
              : th.bgCard,
          borderRadius: BorderRadius.circular(Workspace.radius),
          border: Border.all(color: th.borderSubtle),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                selectedLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: disabled ? th.textMuted : th.textPrimary),
              ),
            ),
            Icon(Icons.expand_more, size: Workspace.icon, color: th.textMuted),
          ],
        ),
      ),
    );
  }
}

/// Measures the popover menu first and places it relative to [triggerRect]
/// using its actual laid-out [childSize] so `bottomEnd`, `bottom`, and `top`
/// placements align without overflowing the viewport.
class _PopoverLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect? triggerRect;
  final PopoverPlacement placement;
  final bool matchTriggerWidth;

  const _PopoverLayoutDelegate({
    required this.triggerRect,
    required this.placement,
    required this.matchTriggerWidth,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxW = (constraints.maxWidth - 2 * _edge).clamp(
      0.0,
      constraints.maxWidth,
    );
    final maxH = (constraints.maxHeight - 2 * _edge).clamp(
      0.0,
      constraints.maxHeight,
    );
    if (matchTriggerWidth && triggerRect != null) {
      final w = triggerRect!.width.clamp(0.0, maxW);
      return BoxConstraints(minWidth: w, maxWidth: w, maxHeight: maxH);
    }
    return BoxConstraints(maxWidth: maxW, maxHeight: maxH);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final width = childSize.width;
    final height = childSize.height;

    if (triggerRect == null ||
        (triggerRect!.width == 0 && triggerRect!.height == 0)) {
      final fallbackLeft = ((size.width - width) / 2).clamp(
        _edge,
        (size.width - width - _edge).clamp(_edge, double.infinity),
      );
      final fallbackTop = (56.0 + _gapBelowTrigger).clamp(
        _edge,
        (size.height - height - _edge).clamp(_edge, double.infinity),
      );
      return Offset(fallbackLeft, fallbackTop);
    }

    final rect = triggerRect!;
    var left = switch (placement) {
      PopoverPlacement.bottomEnd => rect.right - width,
      PopoverPlacement.bottom => rect.left + rect.width / 2 - width / 2,
      _ => rect.left,
    };
    left = left.clamp(
      _edge,
      (size.width - width - _edge).clamp(_edge, double.infinity),
    );

    var top = rect.bottom + _gapBelowTrigger;
    if (placement == PopoverPlacement.top ||
        (top + height > size.height - _edge &&
            rect.top - height - _gapBelowTrigger > _edge)) {
      top = rect.top - height - _gapBelowTrigger;
    } else if (top + height > size.height - _edge) {
      top = size.height - height - _edge;
    }
    top = top.clamp(
      _edge,
      (size.height - height - _edge).clamp(_edge, double.infinity),
    );

    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_PopoverLayoutDelegate oldDelegate) {
    return triggerRect != oldDelegate.triggerRect ||
        placement != oldDelegate.placement ||
        matchTriggerWidth != oldDelegate.matchTriggerWidth;
  }
}
