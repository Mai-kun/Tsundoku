/// 1:1 port of `mediatracker-ui/src/features/settings/SettingsModal.svelte`.
///
/// Основной вид настроек:
/// - Левая боковая панель с навигацией по 10 вкладкам (источники, поиск, бэкап,
///   импорт, темп чтения, обновление, хранилище, внешний вид, десктоп, API-токены).
/// - Мобильный адаптивный режим с горизонтальной панелью вкладок (< 700px).
/// - Полная интеграция всех 10 вкладок без заглушек.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../features/settings/tabs/appearance_tab.dart';
import '../features/settings/tabs/api_tokens_tab.dart';
import '../features/settings/tabs/backup_tab.dart';
import '../features/settings/tabs/desktop_tab.dart';
import '../features/settings/tabs/import_tab.dart';
import '../features/settings/tabs/reading_tab.dart';
import '../features/settings/tabs/search_tab.dart';
import '../features/settings/tabs/sources_tab.dart';
import '../features/settings/tabs/storage_tab.dart';
import '../features/settings/tabs/update_tab.dart';
import '../shared/i18n/index.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/ui/tsundoku_scroll.dart';

enum SettingsTab {
  sources('sources'),
  search('search'),
  backup('backup'),
  importTab('import'),
  reading('reading'),
  update('update'),
  storage('storage'),
  appearance('appearance'),
  desktop('desktop'),
  apiTokens('apiTokens');

  final String wire;
  const SettingsTab(this.wire);

  static SettingsTab fromWire(String wire) {
    return SettingsTab.values.firstWhere(
      (t) => t.wire == wire,
      orElse: () => SettingsTab.sources,
    );
  }
}

class SettingsView extends ConsumerStatefulWidget {
  final SettingsTab initialTab;
  final ValueChanged<SettingsTab>? onTabChanged;
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final ValueChanged<String>? onNavigateToMedia;
  final void Function(String sourceId, String? type)? onTestSearch;
  final Widget Function(
    BuildContext context,
    SettingsTab activeTab,
    VoidCallback onImportCompleted,
    ValueChanged<String>? onNavigateToList,
    void Function(String sourceId, String? type)? onTestSearch,
  )? panelBuilder;

  const SettingsView({
    super.key,
    this.initialTab = SettingsTab.sources,
    this.onTabChanged,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onNavigateToMedia,
    this.onTestSearch,
    this.panelBuilder,
  });

  @override
  ConsumerState<SettingsView> createState() => SettingsViewState();
}

class SettingsViewState extends ConsumerState<SettingsView> {
  late SettingsTab _activeTab;
  final Set<SettingsTab> _mountedTabs = <SettingsTab>{};
  final SmoothScrollController _sidebarScroll = createTsundokuScrollController();
  final GlobalKey _sidebarStackKey = GlobalKey();
  final Map<SettingsTab, GlobalKey> _tabKeys = <SettingsTab, GlobalKey>{};
  Rect? _activeTabRect;
  Size? _lastSidebarSize;
  bool _measureScheduled = false;

  GlobalKey _keyForTab(SettingsTab tab) =>
      _tabKeys.putIfAbsent(tab, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _mountedTabs.add(_activeTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureActiveTab();
    });
  }

  @override
  void dispose() {
    _sidebarScroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      _activeTab = widget.initialTab;
      _mountedTabs.add(_activeTab);
      _scheduleMeasure();
    }
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (mounted) _measureActiveTab();
    });
  }

  void _measureActiveTab() {
    final stackBox =
        _sidebarStackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox = _tabKeys[_activeTab]?.currentContext?.findRenderObject()
        as RenderBox?;
    if (stackBox == null ||
        !stackBox.hasSize ||
        !stackBox.attached ||
        itemBox == null ||
        !itemBox.hasSize ||
        !itemBox.attached) {
      return;
    }
    final nextRect =
        itemBox.localToGlobal(Offset.zero, ancestor: stackBox) & itemBox.size;
    if (nextRect != _activeTabRect) {
      setState(() => _activeTabRect = nextRect);
    }
  }

  SettingsTab get activeTab => _activeTab;

  void setTab(SettingsTab tab) {
    if (_activeTab == tab) return;
    setState(() {
      _activeTab = tab;
      _mountedTabs.add(tab);
    });
    _scheduleMeasure();
    widget.onTabChanged?.call(tab);
  }

  String _tabLabel(SettingsTab tab, Translations t) {
    switch (tab) {
      case SettingsTab.sources:
        return t.settingsModal.tabs.sources;
      case SettingsTab.search:
        return t.settingsModal.tabs.search;
      case SettingsTab.backup:
        return t.settingsModal.tabs.backup;
      case SettingsTab.importTab:
        return t.settingsModal.tabs.import;
      case SettingsTab.reading:
        return t.settingsModal.tabs.reading;
      case SettingsTab.update:
        return t.settingsModal.tabs.update;
      case SettingsTab.storage:
        return t.settingsModal.tabs.storage;
      case SettingsTab.appearance:
        return t.settingsModal.tabs.appearance;
      case SettingsTab.desktop:
        return t.settingsModal.tabs.desktop;
      case SettingsTab.apiTokens:
        return t.settingsModal.tabs.apiTokens;
    }
  }

  IconData _tabIcon(SettingsTab tab) {
    switch (tab) {
      case SettingsTab.sources:
        return LucideIcons.server;
      case SettingsTab.search:
        return LucideIcons.search;
      case SettingsTab.backup:
        return LucideIcons.rotateCcw;
      case SettingsTab.importTab:
        return LucideIcons.folderInput;
      case SettingsTab.reading:
        return LucideIcons.bookOpen;
      case SettingsTab.update:
        return LucideIcons.refreshCw;
      case SettingsTab.storage:
        return LucideIcons.database;
      case SettingsTab.appearance:
        return LucideIcons.palette;
      case SettingsTab.desktop:
        return LucideIcons.appWindow;
      case SettingsTab.apiTokens:
        return LucideIcons.keyRound;
    }
  }

  /// Keep visited tabs mounted lazily behind Offstage+TickerMode so tab switches stay instant.
  Widget _buildTabContentArea() {
    final tabs = _mountedTabs.toList(growable: false);
    final activeIdx = tabs.indexOf(_activeTab).clamp(0, tabs.length - 1);
    return Container(
      color: const Color(0x66151A26), // bg-[#151a26]/40
      alignment: Alignment.topLeft,
      child: IndexedStack(
        index: activeIdx,
        sizing: StackFit.expand,
        children: [
          for (final tab in tabs)
            TickerMode(
              enabled: tab == _activeTab,
              child: RepaintBoundary(
                child: TsundokuSmoothScrollScope(
                  key: ValueKey(tab),
                  child: _buildTabContent(tab),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabContent(SettingsTab tab) {
    switch (tab) {
      case SettingsTab.sources:
        return SourcesTab(onTestSearch: widget.onTestSearch);
      case SettingsTab.search:
        return const SearchTab();
      case SettingsTab.backup:
        return const BackupTab();
      case SettingsTab.importTab:
        return ImportTab(
          onImportCompleted: widget.onImportCompleted,
          onNavigateToList: widget.onNavigateToList,
          onNavigateToMedia: widget.onNavigateToMedia,
        );
      case SettingsTab.reading:
        return const ReadingTab();
      case SettingsTab.update:
        return const UpdateTab();
      case SettingsTab.storage:
        return const StorageTab();
      case SettingsTab.appearance:
        return const AppearanceTab();
      case SettingsTab.desktop:
        return const DesktopTab();
      case SettingsTab.apiTokens:
        return const ApiTokensTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final tokens = TsundokuTheme.of(context);

    if (widget.panelBuilder != null) {
      return widget.panelBuilder!(
        context,
        _activeTab,
        widget.onImportCompleted ?? () {},
        widget.onNavigateToList,
        widget.onTestSearch,
      );
    }

    const visibleTabs = SettingsTab.values;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;

        if (isMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mobile horizontal tab rail
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: visibleTabs.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final tab = visibleTabs[index];
                    final isActive = tab == _activeTab;

                    return ChoiceChip(
                      selected: isActive,
                      avatar: Icon(
                        _tabIcon(tab),
                        size: 14,
                        color: isActive ? Colors.white : tokens.textMuted,
                      ),
                      label: Text(
                        _tabLabel(tab, t),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                          color: isActive ? Colors.white : tokens.textMuted,
                        ),
                      ),
                      selectedColor: tokens.accent,
                      backgroundColor: tokens.bgSurface,
                      side: BorderSide(
                        color: isActive ? tokens.accent : Colors.white.withAlpha(20),
                      ),
                      onSelected: (selected) {
                        if (selected) setTab(tab);
                      },
                    );
                  },
                ),
              ),

              const Divider(color: Color(0x14FFFFFF), height: 1),

              // Content area
              Expanded(
                child: _buildTabContentArea(),
              ),
            ],
          );
        }

        // Desktop two-column layout (sidebar + content)
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left sidebar tab navigation (w-64 border-r border-white/5 bg-[#12151c]/40 p-3)
            Container(
              width: 256, // w-64
              decoration: const BoxDecoration(
                color: Color(0x6612151C), // bg-[#12151c]/40
                border: Border(
                  right: BorderSide(color: Color(0x0DFFFFFF)), // border-white/5
                ),
              ),
              child: TsundokuSmoothScrollView(
                controller: _sidebarScroll,
                padding: const EdgeInsets.all(12), // p-3
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (_lastSidebarSize != constraints.biggest) {
                      _lastSidebarSize = constraints.biggest;
                      _scheduleMeasure();
                    }
                    return Stack(
                      key: _sidebarStackKey,
                      children: [
                        if (_activeTabRect != null)
                          AnimatedPositioned(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            left: _activeTabRect!.left,
                            top: _activeTabRect!.top,
                            width: _activeTabRect!.width,
                            height: _activeTabRect!.height,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: tokens.accentBright.withAlpha(38), // bg-accent-bright/15
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: tokens.accentBright.withAlpha(77), // border-accent-bright/30
                                  ),
                                ),
                              ),
                            ),
                          ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < visibleTabs.length; i++) ...[
                              if (i > 0) const SizedBox(height: 6), // space-y-1.5
                              _SettingsNavItem(
                                itemKey: _keyForTab(visibleTabs[i]),
                                label: _tabLabel(visibleTabs[i], t),
                                icon: _tabIcon(visibleTabs[i]),
                                active: visibleTabs[i] == _activeTab,
                                tokens: tokens,
                                onTap: () => setTab(visibleTabs[i]),
                              ),
                            ],
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),

            // Right content area
            Expanded(
              child: _buildTabContentArea(),
            ),
          ],
        );
      },
    );
  }
}

class _SettingsNavItem extends StatefulWidget {
  final GlobalKey itemKey;
  final String label;
  final IconData icon;
  final bool active;
  final TsundokuTheme tokens;
  final VoidCallback onTap;

  const _SettingsNavItem({
    required this.itemKey,
    required this.label,
    required this.icon,
    required this.active,
    required this.tokens,
    required this.onTap,
  });

  @override
  State<_SettingsNavItem> createState() => _SettingsNavItemState();
}

class _SettingsNavItemState extends State<_SettingsNavItem> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant _SettingsNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && _hovered) {
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final active = widget.active;
    final hovered = _hovered && !active;

    final fgColor = active
        ? tokens.accentSoft
        : hovered
            ? tokens.textPrimary
            : tokens.textMuted;
    final bgColor =
        hovered ? tokens.bgCard.withAlpha(153) : Colors.transparent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          key: widget.itemKey,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), // px-3.5
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
          ),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: fgColor),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, animColor, _) {
              final c = animColor ?? fgColor;
              return Row(
                children: [
                  Icon(widget.icon, size: 16, color: c),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                        color: c,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
