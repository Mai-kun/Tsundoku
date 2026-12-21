library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/navigation_categories.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/popover_menu.dart';

class Sidebar extends ConsumerStatefulWidget {
  final AppView activeView;
  final void Function(AppView view) onNavigate;
  final VoidCallback onCreate;

  const Sidebar({
    super.key,
    required this.activeView,
    required this.onNavigate,
    required this.onCreate,
  });

  @override
  ConsumerState<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<Sidebar> {
  bool _toolsOpen = false;
  final OverlayPortalController _toolsPortal = OverlayPortalController();
  final GlobalKey _railKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(navigationCategoriesProvider.notifier)
          .loadNavigationCategories();
    });
  }

  @override
  void dispose() {
    PopoverCoordinator.instance.unregister(_hideTools);
    super.dispose();
  }

  void _hideTools() {
    PopoverCoordinator.instance.unregister(_hideTools);
    if (_toolsOpen) setState(() => _toolsOpen = false);
    if (_toolsPortal.isShowing) _toolsPortal.hide();
  }

  void _navigate(AppView view) {
    _hideTools();
    widget.onNavigate(view);
  }

  Map<String, List<PromotedSubcategory>> _promotedAfterBase() {
    final byParent = <String, List<PromotedSubcategory>>{};
    for (final sub in ref.watch(navigationCategoriesPreviewProvider)) {
      final parent = promotedParentType(sub);
      byParent.putIfAbsent(parent, () => <PromotedSubcategory>[]).add(sub);
    }
    return byParent;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final isDesktop = MediaQuery.sizeOf(context).width >= Workspace.desktop;
    final promotedByParent = _promotedAfterBase();
    final confirmedCategoryIds = ref
        .watch(navigationCategoriesProvider)
        .map((category) => category.id)
        .toSet();

    final destinations = <Widget>[];
    void nav(AppView view, String label, IconData icon, {bool enabled = true}) {
      destinations.add(
        _NavItem(
          key: ValueKey(view),
          label: label,
          icon: icon,
          enabled: enabled,
          active: widget.activeView == view,
          showLabel: isDesktop,
          onTap: () => _navigate(view),
        ),
      );
    }

    void promoted(String parent) {
      for (final sub
          in promotedByParent[parent] ?? const <PromotedSubcategory>[]) {
        nav(
          sub.id,
          sub.label,
          promotedIcon(sub.icon),
          enabled: confirmedCategoryIds.contains(sub.id),
        );
      }
    }

    final n = t.navigation;
    nav(AppViews.home, n.home, LucideIcons.home);
    nav(MediaType.tvshow.wire, n.tvshow, LucideIcons.tv);
    promoted('tvshow');
    nav('movie', n.movie, LucideIcons.film);
    promoted('movie');
    nav('anime', n.anime, LucideIcons.clapperboard);
    nav('manga', n.manga, LucideIcons.library);
    promoted('manga');
    nav('game', n.game, LucideIcons.gamepad2);
    promoted('game');
    nav('book', n.book, LucideIcons.bookOpen);
    promoted('book');

    final tools = [
      (AppViews.stats, n.stats, LucideIcons.barChart3),
      (AppViews.lists, n.lists, LucideIcons.list),
      (AppViews.history, n.history, LucideIcons.history),
      (AppViews.calendar, n.calendar, LucideIcons.calendarDays),
      (AppViews.goals, n.goals, LucideIcons.trophy),
      (AppViews.settings, n.settings, LucideIcons.settings),
    ];
    final type = Theme.of(context).textTheme;
    final toolGroup = Column(
      spacing: Workspace.tight,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Workspace.field,
            vertical: Workspace.tight,
          ),
          child: Semantics(
            header: true,
            child: Text(
              n.toolsLabel,
              style: type.labelMedium?.copyWith(color: th.roles.sideMuted),
            ),
          ),
        ),
        _NavItem(
          label: n.create,
          icon: LucideIcons.plus,
          active: false,
          onTap: () {
            _hideTools();
            widget.onCreate();
          },
        ),
        for (final (view, label, icon) in tools)
          _NavItem(
            key: ValueKey(view),
            label: label,
            icon: icon,
            active: widget.activeView == view,
            onTap: () => _navigate(view),
          ),
      ],
    );

    if (isDesktop) {
      if (_toolsOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _railKey.currentContext == null) _hideTools();
        });
      }
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Workspace.field,
                Workspace.related,
                Workspace.field,
                Workspace.group,
              ),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.library,
                    size: Workspace.icon,
                    color: th.roles.sideInk,
                  ),
                  const SizedBox(width: Workspace.field),
                  Flexible(
                    child: Text(
                      n.appName,
                      style: type.titleLarge?.copyWith(
                        color: th.roles.sideText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Column(spacing: Workspace.tight, children: destinations),
            const SizedBox(height: Workspace.group),
            toolGroup,
          ],
        ),
      );
    }

    // Keep Tools pinned while the destinations, including promoted categories,
    // scroll independently. The selected destination reveals itself on change.
    return OverlayPortal(
      controller: _toolsPortal,
      overlayChildBuilder: (overlayContext) {
        if (!_toolsOpen) return const SizedBox.shrink();
        final railBox =
            _railKey.currentContext?.findRenderObject() as RenderBox?;
        if (railBox == null || !railBox.hasSize) return const SizedBox.shrink();
        final railTop = railBox.localToGlobal(Offset.zero).dy;
        final screen = MediaQuery.of(overlayContext);
        return Positioned(
          left: Workspace.related + screen.padding.left,
          right: Workspace.related + screen.padding.right,
          bottom: screen.size.height - railTop + Workspace.related,
          child: Material(
            color: th.roles.side,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Workspace.panelRadius),
              side: BorderSide(color: th.borderSubtle),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (railTop - screen.padding.top - Workspace.inset)
                    .clamp(0.0, screen.size.height)
                    .toDouble(),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Workspace.related),
                child: toolGroup,
              ),
            ),
          ),
        );
      },
      child: Row(
        key: _railKey,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: destinations,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: Workspace.related),
          _NavItem(
            key: const ValueKey("tools-menu"),
            label: n.toolsLabel,
            icon: LucideIcons.menu,
            showLabel: false,
            active:
                _toolsOpen || tools.any((item) => item.$1 == widget.activeView),
            onTap: () {
              if (_toolsOpen) {
                _hideTools();
                return;
              }
              PopoverCoordinator.instance.registerOpen(context, _hideTools);
              setState(() => _toolsOpen = true);
              _toolsPortal.show();
            },
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool showLabel;
  final bool active;
  final bool enabled;
  final VoidCallback onTap;
  const _NavItem({
    super.key,
    required this.label,
    required this.icon,
    this.showLabel = true,
    required this.active,
    this.enabled = true,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _focused = false;
  bool _hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(covariant _NavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active) return;
      final scrollable = Scrollable.maybeOf(context);
      if (scrollable == null) return;
      final position = scrollable.position;
      final child = context.findRenderObject();
      if (child == null || !child.attached || !position.hasContentDimensions) {
        return;
      }
      position.ensureVisible(
        child,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
      position.ensureVisible(
        child,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final r = th.roles;
    final ink = widget.active
        ? r.sideInk
        : widget.enabled
        ? r.sideText
        : r.sideMuted;
    final mobile = MediaQuery.sizeOf(context).width < Workspace.desktop;
    final height = mobile || th.target(context) >= Workspace.touch
        ? Workspace.touch
        : th.rowHeight;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Workspace.radius),
      side: _focused
          ? BorderSide(color: r.sideFocus, width: Workspace.focusWidth)
          : BorderSide.none,
    );
    return Semantics(
      button: true,
      selected: widget.active,
      enabled: widget.enabled,
      label: widget.label,
      child: Material(
        shape: shape,
        animationDuration: Duration.zero,
        color: widget.active
            ? r.sidePick
            : _hovered
            ? Color.lerp(r.side, r.sidePick, .5)
            : r.side,
        child: InkWell(
          mouseCursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onTap: widget.enabled ? widget.onTap : null,
          onHover: (hover) => setState(() => _hovered = hover),
          onFocusChange: (focus) => setState(() => _focused = focus),
          customBorder: shape,
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          splashFactory: NoSplash.splashFactory,
          child: ExcludeSemantics(
            child: Stack(
              alignment: Alignment.center,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: height,
                    minWidth: height,
                  ),
                  child: Padding(
                    padding: widget.showLabel
                        ? const EdgeInsets.symmetric(
                            horizontal: Workspace.field,
                            vertical: Workspace.tight,
                          )
                        : EdgeInsets.zero,
                    child: Row(
                      mainAxisSize: widget.showLabel
                          ? MainAxisSize.max
                          : MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(widget.icon, size: Workspace.icon, color: ink),
                        if (widget.showLabel) ...[
                          const SizedBox(width: Workspace.field),
                          Expanded(
                            child: Text(
                              widget.label,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: ink,
                                    fontWeight: widget.active
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (widget.active)
                  Positioned(
                    left: widget.showLabel ? Workspace.tight : null,
                    bottom: widget.showLabel ? null : Workspace.tight,
                    child: SizedBox(
                      key: const ValueKey('navigation-marker'),
                      width: widget.showLabel
                          ? Workspace.focusWidth
                          : Workspace.inset,
                      height: widget.showLabel
                          ? Workspace.inset
                          : Workspace.focusWidth,
                      child: ColoredBox(color: r.sideInk),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
