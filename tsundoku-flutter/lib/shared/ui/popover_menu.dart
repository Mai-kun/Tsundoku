/// Anchors a popover to its trigger, flipping or clamping it at viewport
/// edges. Hover mode defers closing to allow moving the pointer into the
/// menu.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tsundoku_theme.dart';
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

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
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

  void _show() {
    _cancelPendingClose();
    PopoverCoordinator.instance.registerOpen(context, _hide);
    setState(() => _isOpen = true);
    _portalController.show();
    _animController.forward(from: 0.0);
  }

  void _hide() {
    PopoverCoordinator.instance.unregister(_hide);
    if (!mounted) return;
    if (_isOpen || _portalController.isShowing) {
      _animController.reset();
      setState(() => _isOpen = false);
      if (_portalController.isShowing) _portalController.hide();
    }
  }

  void _select(T value) {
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
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final triggerContext = PopoverTriggerContext(isOpen: _isOpen);

    Widget trigger;
    if (widget.openOnHover) {
      trigger = KeyedSubtree(
        key: _triggerKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            _cancelPendingClose();
            if (!_isOpen) _show();
          },
          onExit: (_) => _scheduleClose(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: widget.trigger(context, triggerContext),
          ),
        ),
      );
    } else {
      trigger = KeyedSubtree(
        key: _triggerKey,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: widget.trigger(context, triggerContext),
          ),
        ),
      );
    }

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (menuContext) {
        final triggerRect = _triggerRect(menuContext);
        final width = widget.matchTriggerWidth
            ? (triggerRect?.width ?? 140.0)
            : null;

        final menu = Material(
          color: const Color(
            0xFF151922,
          ), // bg-[#151922] strictly matching Svelte --bg-overlay
          elevation: 12,
          shadowColor: const Color(0x80000000),
          borderOnForeground: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TsundokuPalette.radiusSelector),
            side: const BorderSide(color: Color(0x14FFFFFF)), // border-white/10
          ),
          child: Container(
            padding: const EdgeInsets.all(4), // p-1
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
                        optionClass: widget.optionClass,
                        optionBuilder: widget.optionBuilder,
                      ),
                    if (widget.footer != null)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.fromLTRB(
                          6,
                          6,
                          6,
                          4,
                        ), // pt-1.5 pb-1 px-1.5
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0x14FFFFFF)),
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

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.escape): _hide,
          },
          child: Focus(
            autofocus: !widget.openOnHover,
            skipTraversal: true,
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
  final String optionClass;
  final Widget Function(BuildContext, PopoverOptionContext<T>)? optionBuilder;

  const _MenuOptionButton({
    required this.option,
    required this.selected,
    required this.onSelect,
    required this.optionClass,
    this.optionBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    if (optionBuilder != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onSelect(option.value),
          borderRadius: BorderRadius.circular(4),
          hoverColor: th.bgHover,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ), // px-3 py-1.5
            child: optionBuilder!(
              context,
              PopoverOptionContext<T>(option: option, selected: selected),
            ),
          ),
        ),
      );
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onSelect(option.value),
        borderRadius: BorderRadius.circular(2), // rounded-sm = 2px
        hoverColor: th.bgHover,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ), // px-3 py-2
          child: Row(
            children: [
              if (option.leading != null) ...[
                Icon(
                  option.leading,
                  size: 14,
                  color: selected ? th.accentSoft : th.textMuted,
                ),
                const SizedBox(width: 8), // gap-2
              ],
              Expanded(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14, // text-sm = 14px
                    fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
                    color: selected ? th.accentSoft : th.textMuted,
                  ),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check,
                  size: 14,
                  color: th.accentSoft,
                ), // Check size={14}
            ],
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

    return AbsorbPointer(
      absorbing: disabled, // Consume taps while the trigger is disabled.
      child: TsundokuPopoverMenu<T>(
        id: id,
        options: options,
        selected: value,
        onSelect: onChange,
        label: label ?? selectedLabel,
        placement: PopoverPlacement.bottomStart,
        matchTriggerWidth: matchTriggerWidth,
        // The outer gesture detector opens the menu. The visual button must not
        // consume taps.
        trigger: (context, ctx) => IgnorePointer(
          // Keep the button outside the gesture arena. The absorbing wrapper
          // handles disabled state.
          child: TextButton(
            onPressed: null,
            style: TextButton.styleFrom(
              foregroundColor: Colors.transparent,
              backgroundColor: const Color(0xFF1C202B), // bg-[#1c202b]
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8), // rounded-lg = 8px
                side: const BorderSide(
                  color: Color(0x1AFFFFFF),
                ), // border-white/10
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
              fixedSize: width != null
                  ? Size(width!, height ?? 40)
                  : Size.fromHeight(height ?? 40),
              minimumSize: width != null
                  ? Size(width!, height ?? 40)
                  : Size.fromHeight(height ?? 40),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selectedLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFFF3F4F6),
                    ), // text-ink text-sm
                  ),
                ),
                const Icon(
                  Icons.expand_more,
                  size: 14,
                  color: Color(0xFF9CA3AF),
                ), // ChevronDown text-muted
              ],
            ),
          ),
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
