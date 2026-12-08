/// 1:1 port of `mediatracker-ui/src/widgets/layout/Sidebar.svelte`.
///
/// Навигация: десктоп (lg ≥1024) — колонка (бренд, главная навигация с
/// вынесенными категориями сразу после родительского пункта, инструменты
/// внизу); мобайл — рельса иконок + Menu-кнопка с всплывающими инструментами.
/// Подсветка активного пункта: bg-accent-bright/15 + text-[#a5b4fc]; slide-
/// анимация crossfade 220ms cubic-bezier(0.2,0,0,1) → AnimatedContainer.
/// Конфиг вынесенных категорий лениво грузится при монтировании.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/api/navigation_categories.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart';
import '../../shared/ui/segmented_control.dart';

/// `lg:`-граница Tailwind (Svelte-классы перестраивают разметку по ней).
const double _lgBreakpoint = 1024;

/// Кривая slide-индикатора (CSS cubic-bezier(0.2, 0, 0, 1) / easeOutCubic).
const Curve _indicatorCurve = Curves.easeOutCubic;
const Duration _indicatorDuration = Duration(milliseconds: 220);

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

  final GlobalKey _desktopStackKey = GlobalKey();
  final GlobalKey _mobileStackKey = GlobalKey();
  final GlobalKey _mobileToolsStackKey = GlobalKey();

  final Map<AppView, GlobalKey> _desktopItemKeys = <AppView, GlobalKey>{};
  final Map<AppView, GlobalKey> _mobileItemKeys = <AppView, GlobalKey>{};
  final Map<AppView, GlobalKey> _mobileToolsItemKeys = <AppView, GlobalKey>{};

  Rect? _desktopIndicatorRect;
  Rect? _mobileIndicatorRect;
  Rect? _mobileToolsIndicatorRect;
  Size? _lastDesktopSize;
  Size? _lastMobileSize;
  bool _measureScheduled = false;

  GlobalKey _keyFor(Map<AppView, GlobalKey> map, AppView view) =>
      map.putIfAbsent(view, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    // Конфигурация вынесенных категорий лениво тянется при монтировании
    // сайдбара ($effect → loadNavigationCategories).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(navigationCategoriesProvider.notifier)
          .loadNavigationCategories();
      _measureAllIndicators();
    });
  }

  @override
  void didUpdateWidget(covariant Sidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeView != widget.activeView) {
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (mounted) _measureAllIndicators();
    });
  }

  Rect? _computeRect(GlobalKey stackKey, Map<AppView, GlobalKey> itemKeys) {
    final itemKey = itemKeys[widget.activeView];
    if (itemKey == null) return null;
    final stackBox =
        stackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox = itemKey.currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null ||
        !stackBox.hasSize ||
        !stackBox.attached ||
        itemBox == null ||
        !itemBox.hasSize ||
        !itemBox.attached) {
      return null;
    }
    return itemBox.localToGlobal(Offset.zero, ancestor: stackBox) &
        itemBox.size;
  }

  void _measureAllIndicators() {
    final nextDesktop = _computeRect(_desktopStackKey, _desktopItemKeys);
    final nextMobile = _computeRect(_mobileStackKey, _mobileItemKeys);
    final nextTools = _toolsOpen
        ? _computeRect(_mobileToolsStackKey, _mobileToolsItemKeys)
        : null;

    if (nextDesktop != _desktopIndicatorRect ||
        nextMobile != _mobileIndicatorRect ||
        nextTools != _mobileToolsIndicatorRect) {
      setState(() {
        _desktopIndicatorRect = nextDesktop;
        _mobileIndicatorRect = nextMobile;
        _mobileToolsIndicatorRect = nextTools;
      });
    }
  }

  void _navigate(AppView view) {
    setState(() => _toolsOpen = false);
    if (_toolsPortal.isShowing) _toolsPortal.hide();
    widget.onNavigate(view);
  }

  /// Вынесенные категории сразу после родительского пункта.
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
    final isDesktop = MediaQuery.sizeOf(context).width >= _lgBreakpoint;
    final promotedByParent = _promotedAfterBase();
    final confirmedCategoryIds =
        ref.watch(navigationCategoriesProvider).map((category) => category.id).toSet();

    // ---------- Главная навигация (icons-only на мобайле, с лейблами на lg) ----------
    List<Widget> mainNavChildren(
      bool desktop,
      Map<AppView, GlobalKey> itemKeys,
    ) {
      final children = <Widget>[];
      void nav(AppView view, String label, IconData icon) {
        children.add(_NavItem(
          itemKey: _keyFor(itemKeys, view),
          view: view,
          label: label,
          icon: icon,
          iconSize: 18,
          desktop: desktop,
          active: widget.activeView == view,
          th: th,
          onNavigate: _navigate,
        ));
      }

      void promoted(String parent) {
        for (final sub
            in promotedByParent[parent] ?? const <PromotedSubcategory>[]) {
          children.add(_NavItem(
            itemKey: _keyFor(itemKeys, sub.id),
            view: sub.id,
            label: sub.label,
            icon: promotedIcon(sub.icon),
            iconSize: 18,
            desktop: desktop,
            active: widget.activeView == sub.id,
            enabled: confirmedCategoryIds.contains(sub.id),
            th: th,
            onNavigate: _navigate,
          ));
        }
      }

      nav(AppViews.home, t.navigation.home, LucideIcons.home);
      nav(MediaType.tvshow.wire, t.navigation.tvshow, LucideIcons.tv);
      promoted('tvshow'); // promotedParentType — lowercase
      nav('movie', t.navigation.movie, LucideIcons.film);
      promoted('movie');
      nav('anime', t.navigation.anime, LucideIcons.clapperboard);
      nav('manga', t.navigation.manga, LucideIcons.library);
      promoted('manga');
      nav('game', t.navigation.game, LucideIcons.gamepad2);
      promoted('game');
      nav('book', t.navigation.book, LucideIcons.bookOpen);
      promoted('book');
      return children;
    }

    // ---------- Инструменты ----------
    Widget toolsItem(
      AppView view,
      String label,
      IconData icon, {
      required Map<AppView, GlobalKey> itemKeys,
      double py = 8,
    }) {
      return _NavItem(
        itemKey: _keyFor(itemKeys, view),
        view: view,
        label: label,
        icon: icon,
        iconSize: 17,
        desktop: true,
        active: widget.activeView == view,
        th: th,
        onNavigate: _navigate,
        py: py,
      );
    }

    final List<Widget> toolsItems = [
      // Добавить медиа — действие, не view (onCreate).
      _NavItem(
        view: '',
        label: t.navigation.create,
        icon: LucideIcons.plus,
        iconSize: 17,
        desktop: true,
        active: false,
        th: th,
        onNavigate: (_) => widget.onCreate(),
      ),
      toolsItem(AppViews.stats, t.navigation.stats, LucideIcons.barChart3,
          itemKeys: _desktopItemKeys),
      toolsItem(AppViews.lists, t.navigation.lists, LucideIcons.list,
          itemKeys: _desktopItemKeys),
      toolsItem(AppViews.history, t.navigation.history, LucideIcons.history,
          itemKeys: _desktopItemKeys),
      toolsItem(
          AppViews.calendar, t.navigation.calendar, LucideIcons.calendarDays,
          itemKeys: _desktopItemKeys),
      toolsItem(AppViews.goals, t.navigation.goals, LucideIcons.trophy,
          itemKeys: _desktopItemKeys),
      toolsItem(AppViews.settings, t.navigation.settings, LucideIcons.settings,
          itemKeys: _desktopItemKeys),
    ];

    final Widget toolsColumn = Column(
      children: [
        for (int i = 0; i < toolsItems.length; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          toolsItems[i],
        ],
      ],
    );

    final Widget toolsLabel = TsundokuSectionHeader(
      t.navigation.toolsLabel,
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8), // px-3 pb-2
    );

    if (isDesktop) {
      final navItems = mainNavChildren(true, _desktopItemKeys);
      return LayoutBuilder(
        builder: (context, constraints) {
          if (_lastDesktopSize != constraints.biggest) {
            _lastDesktopSize = constraints.biggest;
            _scheduleMeasure();
          }
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Stack(
                  key: _desktopStackKey,
                  children: [
                    if (_desktopIndicatorRect != null)
                      AnimatedPositioned(
                        duration: _indicatorDuration,
                        curve: _indicatorCurve,
                        left: _desktopIndicatorRect!.left,
                        top: _desktopIndicatorRect!.top,
                        width: _desktopIndicatorRect!.width,
                        height: _desktopIndicatorRect!.height,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: th.accentBright.withAlpha(38), // bg-accent-bright/15
                              borderRadius: BorderRadius.circular(6), // rounded-md
                            ),
                          ),
                        ),
                      ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                              left: 12, right: 12, bottom: 24), // px-3 pb-7
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tsundoku',
                                style: TextStyle(
                                  fontSize: 14, // text-sm
                                  fontWeight: FontWeight.w700, // font-bold
                                  letterSpacing: -0.025 * 14, // tracking-tight
                                  color: th.textPrimary, // text-ink
                                ),
                              ),
                              const SizedBox(height: 4), // mt-1
                              Text(
                                t.navigation.brand.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.18 * 10, // tracking-[0.18em]
                                  color: th.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (int i = 0; i < navItems.length; i++) ...[
                          if (i > 0) const SizedBox(height: 4),
                          navItems[i],
                        ],
                        const Spacer(),
                        Container(
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: th.borderSubtle), // border-border
                            ),
                          ),
                          padding: const EdgeInsets.only(top: 16), // pt-4
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              toolsLabel,
                              toolsColumn,
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    // ---------- Мобильная рельса + всплывающие инструменты ----------
    // Поповер рендерится в Overlay (1-в-1 с absolute bottom-full: тапы за
    // пределами родительских границ в Flutter возможны только в оверлее).
    return OverlayPortal(
      controller: _toolsPortal,
      overlayChildBuilder: (overlayContext) {
        if (!_toolsOpen) return const SizedBox.shrink();
        final railBox =
            _railKey.currentContext?.findRenderObject() as RenderBox?;
        final railTop = railBox?.localToGlobal(Offset.zero).dy ?? 0;
        final screenH = MediaQuery.sizeOf(overlayContext).height;
        return Positioned(
          left: 8, // inset-x-2
          right: 8,
          bottom: screenH - railTop + 8, // bottom-full mb-2
          child: Container(
              padding: const EdgeInsets.all(8), // p-2
              decoration: BoxDecoration(
                color: th.bgElevated, // bg-elevated
                borderRadius: BorderRadius.circular(8), // rounded-lg
                border: Border.all(color: Colors.white.withAlpha(20)), // white/[0.08]
                boxShadow: const [
                  // shadow-2xl shadow-black/60
                  BoxShadow(
                    color: Color(0x99000000),
                    offset: Offset(0, 25),
                    blurRadius: 50,
                    spreadRadius: -12,
                  ),
                ],
              ),
              child: Stack(
                key: _mobileToolsStackKey,
                children: [
                  if (_mobileToolsIndicatorRect != null)
                    AnimatedPositioned(
                      duration: _indicatorDuration,
                      curve: _indicatorCurve,
                      left: _mobileToolsIndicatorRect!.left,
                      top: _mobileToolsIndicatorRect!.top,
                      width: _mobileToolsIndicatorRect!.width,
                      height: _mobileToolsIndicatorRect!.height,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: th.accentBright.withAlpha(38),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TsundokuSectionHeader(
                        t.navigation.toolsLabel,
                        padding: const EdgeInsets.only(left: 12, right: 12, top: 4, bottom: 4),
                      ),
                      // py-2.5 = 10px у мобильных tools-пунктов.
                      _NavItem(
                        view: '',
                        label: t.navigation.create,
                        icon: LucideIcons.plus,
                        iconSize: 18,
                        desktop: true,
                        active: false,
                        th: th,
                        onNavigate: (_) {
                          setState(() => _toolsOpen = false);
                          if (_toolsPortal.isShowing) _toolsPortal.hide();
                          widget.onCreate();
                        },
                        py: 10,
                      ),
                      toolsItem(AppViews.stats, t.navigation.stats,
                          LucideIcons.barChart3,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                      toolsItem(AppViews.lists, t.navigation.lists,
                          LucideIcons.list,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                      toolsItem(AppViews.history, t.navigation.history,
                          LucideIcons.history,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                      toolsItem(AppViews.calendar, t.navigation.calendar,
                          LucideIcons.calendarDays,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                      toolsItem(AppViews.goals, t.navigation.goals,
                          LucideIcons.trophy,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                      toolsItem(AppViews.settings, t.navigation.settings,
                          LucideIcons.settings,
                          itemKeys: _mobileToolsItemKeys, py: 10),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (_lastMobileSize != constraints.biggest) {
            _lastMobileSize = constraints.biggest;
            _scheduleMeasure();
          }
          return Stack(
            key: _mobileStackKey,
            children: [
              if (_mobileIndicatorRect != null)
                AnimatedPositioned(
                  duration: _indicatorDuration,
                  curve: _indicatorCurve,
                  left: _mobileIndicatorRect!.left,
                  top: _mobileIndicatorRect!.top,
                  width: _mobileIndicatorRect!.width,
                  height: _mobileIndicatorRect!.height,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: th.accentBright.withAlpha(38),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
              Row(
                key: _railKey,
                mainAxisAlignment: MainAxisAlignment.spaceAround, // justify-around
                children: mainNavChildren(false, _mobileItemKeys) + [_mobileToolsButton(th)],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _mobileToolsButton(TsundokuTheme th) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _toolsOpen = !_toolsOpen);
          if (_toolsOpen) {
            _toolsPortal.show();
            _scheduleMeasure();
          } else if (_toolsPortal.isShowing) {
            _toolsPortal.hide();
          }
        },
        child: Semantics(
          label: ref.watch(tProvider).navigation.toolsLabel,
          button: true,
          child: Container(
            width: 40, // h-10 w-10
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: Colors.transparent,
            ),
            child: Icon(
              LucideIcons.menu, // Menu size={18}
              size: 18,
              color: th.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

/// Пункт навигации: h-10, rounded-md; активный — bg-accent-bright/15 +
/// text-[#a5b4fc] (text и иконка), неактивный — text-muted,
/// hover:bg-card/60 + hover:text-ink.
class _NavItem extends StatefulWidget {
  final GlobalKey? itemKey;
  final AppView view;
  final String label;
  final IconData icon;
  final double iconSize;
  final bool desktop;
  final bool active;
  final bool enabled;
  final TsundokuTheme th;
  final void Function(AppView view) onNavigate;
  final double py;

  const _NavItem({
    this.itemKey,
    required this.view,
    required this.label,
    required this.icon,
    required this.iconSize,
    required this.desktop,
    required this.active,
    this.enabled = true,
    required this.th,
    required this.onNavigate,
    this.py = 8, // py-2
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant _NavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _hovered) {
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final th = widget.th;
    final active = widget.active;
    final hovered = _hovered && !active;

    // itemClass: активный — #a5b4fc (фон задаёт скользящий индикатор Stack'а),
    // неактивный — text-muted, hover — bg-card/60 + text-ink строго через MouseRegion.
    final color = active
        ? const Color(0xFFA5B4FC) // text-[#a5b4fc]
        : hovered
            ? th.textPrimary // hover:text-ink
            : th.textMuted; // text-muted
    final bg = hovered
        ? th.bgCard.withAlpha(153) // hover:bg-card/60
        : Colors.transparent;

    return Padding(
      padding: widget.desktop
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 4),
      child: MouseRegion(
        cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: widget.enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? () => widget.onNavigate(widget.view) : null,
          child: AnimatedContainer(
            key: widget.itemKey,
            duration: _indicatorDuration,
            curve: _indicatorCurve,
            height: 40, // h-10
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6), // rounded-md
            ),
            padding: EdgeInsets.symmetric(
              horizontal: 12, // lg:px-3
              vertical: widget.py,
            ),
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: color),
              duration: _indicatorDuration,
              curve: _indicatorCurve,
              builder: (context, animColor, _) {
                final fg = animColor ?? color;
                return Row(
                  children: [
                    Icon(widget.icon, size: widget.iconSize, color: fg),
                    if (widget.desktop) ...[
                      const SizedBox(width: 12), // lg:gap-3
                      Expanded(
                        child: SelectionContainer.disabled(
                          child: Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis, // truncate
                            style: TextStyle(
                              fontSize: 14, // text-sm
                              fontWeight: FontWeight.w500, // font-medium
                              color: fg,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
