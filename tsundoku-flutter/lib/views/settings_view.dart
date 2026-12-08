import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../features/settings/settings_layout.dart';
import '../features/settings/tabs/api_tokens_tab.dart';
import '../features/settings/tabs/appearance_tab.dart';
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
  apiTokens('apiTokens'),
  network('network');

  const SettingsTab(this.wire);

  final String wire;

  static SettingsTab fromWire(String wire) => SettingsTab.values.firstWhere(
    (tab) => tab.wire == wire,
    orElse: () => SettingsTab.sources,
  );

  _SettingsSection get _section => switch (this) {
    appearance || reading => _SettingsSection.general,
    sources || search || network => _SettingsSection.sources,
    storage || importTab || backup => _SettingsSection.data,
    apiTokens => _SettingsSection.access,
    desktop || update => _SettingsSection.app,
  };

  SettingsTab get page => switch (this) {
    reading => appearance,
    update => desktop,
    network => sources,
    _ => this,
  };
}

enum _SettingsSection {
  general(LucideIcons.slidersHorizontal, [SettingsTab.appearance]),
  sources(LucideIcons.search, [
    SettingsTab.sources,
    SettingsTab.search,
    SettingsTab.network,
  ]),
  data(LucideIcons.database, [
    SettingsTab.storage,
    SettingsTab.importTab,
    SettingsTab.backup,
  ]),
  access(LucideIcons.arrowLeftRight, [SettingsTab.apiTokens]),
  app(LucideIcons.appWindow, [SettingsTab.desktop]);

  const _SettingsSection(this.icon, this.tabs);

  final IconData icon;
  final List<SettingsTab> tabs;

  (String, String) copy(bool ru) => switch (this) {
    general =>
      ru
          ? ('Общие', 'Язык, оформление, боковая панель и темп чтения.')
          : ('General', 'Language, appearance, sidebar, and reading pace.'),
    sources =>
      ru
          ? (
              'Источники и поиск',
              'Откуда приложение берёт данные и в каком порядке их ищет.',
            )
          : (
              'Sources and search',
              'Where the app gets its data and the order it searches in.',
            ),
    data =>
      ru
          ? (
              'Библиотека и данные',
              'Где хранится библиотека и как её перенести, сохранить или очистить.',
            )
          : (
              'Library and data',
              'Where your library lives and how to move, back up, or clear it.',
            ),
    access =>
      ru
          ? (
              'Серверы и доступ',
              'К какому серверу подключено приложение и кто может обращаться к нему извне.',
            )
          : (
              'Servers and access',
              'Which server the app connects to and who can access it remotely.',
            ),
    app =>
      ru
          ? ('Приложение', 'Поведение окна, подтверждения и обновления.')
          : ('Application', 'Window behavior, confirmations, and updates.'),
  };
}

class SettingsView extends ConsumerStatefulWidget {
  final SettingsTab initialTab;
  final ValueChanged<SettingsTab>? onTabChanged;
  final VoidCallback? onImportCompleted;
  final ValueChanged<String>? onNavigateToList;
  final ValueChanged<String>? onNavigateToMedia;
  final void Function(String sourceId, String? type)? onTestSearch;
  final VoidCallback? onClose;
  final Widget Function(
    BuildContext context,
    SettingsTab activeTab,
    VoidCallback onImportCompleted,
    ValueChanged<String>? onNavigateToList,
    void Function(String sourceId, String? type)? onTestSearch,
  )?
  panelBuilder;

  const SettingsView({
    super.key,
    this.initialTab = SettingsTab.appearance,
    this.onTabChanged,
    this.onImportCompleted,
    this.onNavigateToList,
    this.onNavigateToMedia,
    this.onTestSearch,
    this.onClose,
    this.panelBuilder,
  });

  @override
  ConsumerState<SettingsView> createState() => SettingsViewState();
}

class SettingsViewState extends ConsumerState<SettingsView>
    with TickerProviderStateMixin {
  static const _transitionDuration = Duration(milliseconds: 180);

  late final _paneTransition = AnimationController(
    vsync: this,
    duration: _transitionDuration,
    value: 1,
  );
  late final _paneOpacity = _paneTransition.drive(
    Tween<double>(begin: 0.55, end: 1).chain(CurveTween(curve: Curves.easeOut)),
  );
  late SettingsTab _activeTab;
  final _mountedPages = <SettingsTab>{};
  final _lastTab = <_SettingsSection, SettingsTab>{};
  final _headingKeys = <SettingsTab, GlobalKey>{};
  final _readingKey = GlobalKey();
  final _updateKey = GlobalKey();
  final _searchFocus = FocusNode();
  final _searchController = TextEditingController();
  final _panes = <SettingsTab, Widget>{};
  // Cached panes in the same section share the underline's animation.
  final _subtabControllers = <_SettingsSection, TabController>{};
  Duration? _subtabAnimationDuration;
  ({Translations t, bool narrow, TsundokuTheme theme})? _paneLayout;
  final _searchIndex = <SettingsTab, ({String title, String terms})>{};
  Translations? _indexedTranslations;
  String? _lastSearch;
  List<SettingsTab> _searchMatches = const [];
  SettingsTab _sourcesPane = SettingsTab.sources;

  SettingsTab get activeTab => _activeTab;

  @override
  void initState() {
    super.initState();
    _activate(widget.initialTab);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _transitionDuration;
    if (_subtabAnimationDuration == duration) return;
    _subtabAnimationDuration = duration;
    _disposeSubtabControllers();
    _panes.clear();
  }

  @override
  void didUpdateWidget(SettingsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onImportCompleted != oldWidget.onImportCompleted ||
        widget.onNavigateToList != oldWidget.onNavigateToList ||
        widget.onNavigateToMedia != oldWidget.onNavigateToMedia) {
      _panes.remove(SettingsTab.importTab);
    }
    if (widget.onTestSearch != oldWidget.onTestSearch) {
      _panes.remove(SettingsTab.sources);
    }
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != _activeTab) {
      final previous = _activeTab;
      _activate(widget.initialTab);
      _updatePaneTransition(previous);
    }
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _searchController.dispose();
    _paneTransition.dispose();
    _disposeSubtabControllers();
    super.dispose();
  }

  void _disposeSubtabControllers() {
    for (final controller in _subtabControllers.values) {
      controller.dispose();
    }
    _subtabControllers.clear();
  }

  void focusSearch() => _searchFocus.requestFocus();

  GlobalKey _headingFor(SettingsTab page) =>
      _headingKeys.putIfAbsent(page, GlobalKey.new);

  void _activate(SettingsTab tab, {bool fromSearch = false}) {
    _activeTab = tab;
    _mountedPages.add(tab.page);
    _lastTab[tab._section] = switch (tab) {
      SettingsTab.reading || SettingsTab.update => tab.page,
      _ => tab,
    };
    _subtabControllers[tab._section]?.animateTo(tab._section.tabs.indexOf(tab));
    if ((tab == SettingsTab.sources || tab == SettingsTab.network) &&
        tab != _sourcesPane) {
      _sourcesPane = tab;
      _panes.remove(SettingsTab.sources);
    }
    final target = switch (tab) {
      SettingsTab.reading => _readingKey,
      SettingsTab.update => _updateKey,
      SettingsTab.sources || SettingsTab.network => _headingFor(tab.page),
      _ => fromSearch ? _headingFor(tab.page) : null,
    };
    if (target != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = target.currentContext;
        if (context != null && _activeTab == tab) {
          Scrollable.ensureVisible(
            context,
            alignmentPolicy:
                !fromSearch &&
                    (tab == SettingsTab.sources || tab == SettingsTab.network)
                ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
                : ScrollPositionAlignmentPolicy.explicit,
          );
        }
      });
    }
  }

  void setTab(SettingsTab tab, {bool fromSearch = false}) {
    if (_activeTab == tab) {
      if (fromSearch) _activate(tab, fromSearch: true);
      return;
    }
    final previous = _activeTab;
    setState(() => _activate(tab, fromSearch: fromSearch));
    _updatePaneTransition(previous);
    widget.onTabChanged?.call(tab);
  }

  void _updatePaneTransition(SettingsTab previous) {
    if (previous._section == _activeTab._section ||
        MediaQuery.disableAnimationsOf(context)) {
      _paneTransition.value = 1;
    } else {
      _paneTransition.forward(from: 0);
    }
  }

  void _openSearchResult(SettingsTab tab) {
    _searchController.clear();
    _searchFocus.unfocus();
    setTab(tab, fromSearch: true);
  }

  String _tabLabel(SettingsTab tab, Translations t, bool ru) => switch (tab) {
    SettingsTab.sources => ru ? 'Провайдеры' : 'Providers',
    SettingsTab.search => ru ? 'Приоритет и порядок' : 'Priority and order',
    SettingsTab.network =>
      ru ? 'Сеть и офлайн-базы' : 'Network and offline databases',
    SettingsTab.storage => t.settingsModal.tabs.storage,
    SettingsTab.importTab => t.settingsModal.tabs.import,
    SettingsTab.backup => ru ? 'Копии и экспорт' : 'Backups and export',
    SettingsTab.reading => t.settingsModal.reading.title,
    SettingsTab.update => t.settingsModal.tabs.update,
    SettingsTab.appearance => t.settingsModal.tabs.appearance,
    SettingsTab.desktop => t.settingsModal.closeBehavior.title,
    SettingsTab.apiTokens => t.settingsModal.apiTokens.title,
  };

  String _searchTerms(SettingsTab tab, bool ru) => switch (tab) {
    SettingsTab.appearance =>
      ru
          ? 'язык иконка боковая панель подкатегории'
          : 'language icon sidebar subcategories',
    SettingsTab.sources =>
      ru ? 'источники API ключи парсеры' : 'sources API keys web scrapers',
    SettingsTab.search =>
      ru
          ? 'категории поиск порядок источники'
          : 'categories search order sources',
    SettingsTab.network =>
      ru ? 'прокси офлайн режим базы' : 'proxy offline mode databases',
    SettingsTab.storage =>
      ru
          ? 'место хранения папка кэш франшизы обслуживание'
          : 'storage location folder cache franchises maintenance',
    SettingsTab.importTab => 'AniList MangaLib MyAnimeList Shikimori Letterboxd Goodreads Steam Anixart',
    SettingsTab.backup =>
      ru
          ? 'резервная копия восстановление сброс библиотеки настройки JSON CSV'
          : 'backup restore reset library settings JSON CSV',
    SettingsTab.apiTokens =>
      ru
          ? 'серверы подключение токен авторизация'
          : 'servers connections token authorization',
    SettingsTab.desktop =>
      ru ? 'окно трей выход подтверждения' : 'window tray quit confirmations',
    SettingsTab.update =>
      ru ? 'версия установка обновления' : 'version install updates',
    SettingsTab.reading =>
      ru ? 'скорость книги манга чтение' : 'speed books manga reading',
  };

  static final _searchSeparators = RegExp(r'[^a-zа-я0-9]+');

  String _normalizeSearch(String value) => value
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(_searchSeparators, ' ')
      .trim();

  void _indexSearch(Translations t, bool ru) {
    if (identical(_indexedTranslations, t)) return;
    _indexedTranslations = t;
    _lastSearch = null;
    _searchIndex.clear();
    for (final tab in SettingsTab.values) {
      final label = _tabLabel(tab, t, ru);
      _searchIndex[tab] = (
        title: _normalizeSearch(label),
        terms: _normalizeSearch(
          '$label ${tab._section.copy(ru).$1} ${_searchTerms(tab, ru)}',
        ),
      );
    }
  }

  List<SettingsTab> _matchSearch(String value) {
    final query = _normalizeSearch(value);
    if (_lastSearch == query) return _searchMatches;
    _lastSearch = query;
    if (query.isEmpty) return _searchMatches = const [];

    final words = query.split(' ');
    final exact = <SettingsTab>[];
    final titles = <SettingsTab>[];
    final terms = <SettingsTab>[];
    for (final entry in _searchIndex.entries) {
      final search = entry.value;
      if (search.title == query) {
        exact.add(entry.key);
      } else if (words.every(search.title.contains)) {
        titles.add(entry.key);
      } else if (words.every(search.terms.contains)) {
        terms.add(entry.key);
      }
    }
    return _searchMatches = [...exact, ...titles, ...terms];
  }

  Widget _buildHeader(
    Translations t,
    bool ru,
    TsundokuTheme theme,
    bool narrow,
  ) {
    _indexSearch(t, ru);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.borderSubtle)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? 16 : 24,
          vertical: 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (widget.onClose != null) ...[
                  Icon(LucideIcons.settings, color: theme.accentSoft, size: 20),
                  const SizedBox(width: 8),
                ],
                Text(
                  t.settingsModal.title,
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Autocomplete<SettingsTab>(
                        textEditingController: _searchController,
                        focusNode: _searchFocus,
                        optionsMaxHeight: 180,
                        optionsBuilder: (value) => _matchSearch(value.text),
                        displayStringForOption: (tab) =>
                            '${_tabLabel(tab, t, ru)} · ${tab._section.copy(ru).$1}',
                        onSelected: _openSearchResult,
                        fieldViewBuilder:
                            (context, controller, focus, submit) =>
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: controller,
                                  builder: (context, value, _) => TextField(
                                    controller: controller,
                                    focusNode: focus,
                                    onTapOutside: (_) => focus.unfocus(),
                                    style: TextStyle(
                                      color: theme.textPrimary,
                                      fontSize: 13,
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: ru
                                          ? 'Поиск по настройкам'
                                          : 'Search settings',
                                      prefixIcon:
                                          value.text.trim().isNotEmpty &&
                                              _matchSearch(value.text).isEmpty
                                          ? Tooltip(
                                              message: ru
                                                  ? 'Ничего не найдено'
                                                  : 'No settings found',
                                              child: const Icon(
                                                LucideIcons.searchX,
                                                size: 16,
                                              ),
                                            )
                                          : const Icon(
                                              LucideIcons.search,
                                              size: 16,
                                            ),
                                      prefixIconConstraints:
                                          const BoxConstraints(minWidth: 34),
                                      suffixIcon: value.text.isNotEmpty
                                          ? IconButton(
                                              onPressed: controller.clear,
                                              tooltip: ru
                                                  ? 'Очистить поиск'
                                                  : 'Clear search',
                                              icon: const Icon(
                                                LucideIcons.x,
                                                size: 15,
                                              ),
                                            )
                                          : narrow || widget.onClose != null
                                          ? null
                                          : Center(
                                              widthFactor: 1,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 10,
                                                ),
                                                child: Text(
                                                  'Ctrl K',
                                                  style: TextStyle(
                                                    color: theme.textMuted,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ),
                                            ),
                                      filled: true,
                                      fillColor: theme.bgSurface,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            vertical: 10,
                                            horizontal: 12,
                                          ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onSubmitted: (_) => submit(),
                                  ),
                                ),
                      ),
                    ),
                  ),
                ),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                    onPressed: widget.onClose,
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionButton(
    _SettingsSection section,
    bool ru,
    TsundokuTheme theme,
  ) {
    final selected = section == _activeTab._section;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          animationDuration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : _transitionDuration,
          alignment: Alignment.centerLeft,
          foregroundColor: selected ? theme.textPrimary : theme.textMuted,
          backgroundColor: selected ? theme.accent.withAlpha(40) : null,
          side: BorderSide(color: selected ? theme.accent : Colors.transparent),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            fontSize: 13,
          ),
          minimumSize: const Size(0, 40),
        ),
        onPressed: () => setTab(_lastTab[section] ?? section.tabs.first),
        icon: Icon(section.icon, size: 17),
        label: Text(section.copy(ru).$1),
      ),
    );
  }

  Widget _sidebar(bool ru, TsundokuTheme theme) {
    return Container(
      width: 230,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: theme.borderSubtle)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 16),
        children: [
          for (final section in _SettingsSection.values) ...[
            if (section == _SettingsSection.general ||
                section == _SettingsSection.sources ||
                section == _SettingsSection.access)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                child: Text(switch (section) {
                  _SettingsSection.general => ru ? 'Приложение' : 'Application',
                  _SettingsSection.sources => ru ? 'Контент' : 'Content',
                  _ => ru ? 'Система' : 'System',
                }, style: TextStyle(color: theme.textMuted, fontSize: 12)),
              ),
            _sectionButton(section, ru, theme),
          ],
        ],
      ),
    );
  }

  Widget _subtabs(
    _SettingsSection section,
    Translations t,
    bool ru,
    TsundokuTheme theme,
  ) {
    final materialTheme = Theme.of(context);
    final density = materialTheme.visualDensity.baseSizeAdjustment;
    final minTabHeight =
        (materialTheme.materialTapTargetSize == MaterialTapTargetSize.padded
            ? kMinInteractiveDimension
            : 40.0) +
        density.dy;
    const indicatorHeight = 2.0;
    final verticalPadding = (9.0 + density.dy).clamp(0.0, double.infinity);
    final labelStyle = materialTheme.textTheme.labelLarge;

    return TabBar(
      controller: _subtabControllers.putIfAbsent(
        section,
        () => TabController(
          length: section.tabs.length,
          initialIndex: section.tabs.indexOf(_lastTab[section]!),
          animationDuration: _subtabAnimationDuration,
          vsync: this,
        ),
      ),
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      onTap: (index) => setTab(section.tabs[index]),
      splashFactory: NoSplash.splashFactory,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      dividerColor: theme.borderSubtle,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: theme.accent, width: indicatorHeight),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorAnimation: TabIndicatorAnimation.linear,
      indicatorWeight: indicatorHeight,
      labelColor: theme.textPrimary,
      unselectedLabelColor: theme.textMuted,
      labelStyle: labelStyle?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: labelStyle?.copyWith(fontWeight: FontWeight.w400),
      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
      tabs: [
        for (final tab in section.tabs)
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minTabHeight - indicatorHeight,
            ),
            child: Padding(
              // TabBar adds the indicator's height below the label.
              padding: EdgeInsets.only(
                top: verticalPadding,
                bottom: (verticalPadding - indicatorHeight).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(_tabLabel(tab, t, ru)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _contentPane(
    SettingsTab page,
    Translations t,
    bool ru,
    bool narrow,
    TsundokuTheme theme,
  ) {
    final section = page._section;
    final visibleTab = page == SettingsTab.sources ? _sourcesPane : page;
    final (title, description) = section.copy(ru);
    return TsundokuSmoothScrollScope(
      key: ValueKey(page),
      child: TsundokuSmoothScrollView(
        padding: EdgeInsets.fromLTRB(
          narrow ? 16 : 28,
          narrow ? 18 : 24,
          narrow ? 16 : 28,
          64,
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  key: _headingFor(page),
                  style: TextStyle(
                    color: theme.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(color: theme.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 18),
                if (section.tabs.length > 1) ...[
                  _subtabs(section, t, ru, theme),
                  const SizedBox(height: 20),
                ],
                ..._buildPanels(visibleTab),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPanels(SettingsTab page) => switch (page) {
    SettingsTab.appearance || SettingsTab.reading => [
      const AppearanceTab(embedded: true),
      const SizedBox(height: 16),
      const SearchTab(embedded: true, section: SearchTabSection.sidebar),
      const SizedBox(height: 16),
      ReadingTab(key: _readingKey, embedded: true),
    ],
    SettingsTab.sources || SettingsTab.network => [
      SourcesTab(
        embedded: true,
        section: page == SettingsTab.sources
            ? SourcesTabSection.providers
            : SourcesTabSection.network,
        onTestSearch: widget.onTestSearch,
      ),
    ],
    SettingsTab.search => [
      const SearchTab(embedded: true, section: SearchTabSection.order),
    ],
    SettingsTab.storage => [const StorageTab(embedded: true)],
    SettingsTab.importTab => [
      SettingsCard(
        child: ImportTab(
          embedded: true,
          onImportCompleted: widget.onImportCompleted,
          onNavigateToList: widget.onNavigateToList,
          onNavigateToMedia: widget.onNavigateToMedia,
        ),
      ),
    ],
    SettingsTab.backup => [const BackupTab(embedded: true)],
    SettingsTab.apiTokens => [
      const DesktopTab(embedded: true, section: DesktopTabSection.servers),
      const SizedBox(height: 16),
      const ApiTokensTab(embedded: true),
    ],
    SettingsTab.desktop || SettingsTab.update => [
      const DesktopTab(embedded: true, section: DesktopTabSection.window),
      const SizedBox(height: 16),
      UpdateTab(key: _updateKey, embedded: true),
      const SizedBox(height: 16),
      const DesktopTab(embedded: true, section: DesktopTabSection.exit),
    ],
  };

  @override
  Widget build(BuildContext context) {
    if (widget.panelBuilder case final builder?) {
      return builder(
        context,
        _activeTab,
        widget.onImportCompleted ?? () {},
        widget.onNavigateToList,
        widget.onTestSearch,
      );
    }
    final t = ref.watch(tProvider);
    final ru = t.$meta.locale == AppLocale.ru;
    final theme = TsundokuTheme.of(context);
    return Material(
      color: theme.bgCanvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 760;
          final layout = (t: t, narrow: narrow, theme: theme);
          if (_paneLayout != layout) {
            _paneLayout = layout;
            _panes.clear();
          }
          final pages = _mountedPages.toList(growable: false);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(t, ru, theme, narrow),
              if (narrow)
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: theme.borderSubtle),
                    ),
                  ),
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        ...ScrollConfiguration.of(context).dragDevices,
                        PointerDeviceKind.mouse,
                      },
                    ),
                    child: SingleChildScrollView(
                      key: const ValueKey('settings-sections'),
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          for (final section in _SettingsSection.values)
                            _sectionButton(section, ru, theme),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!narrow) _sidebar(ru, theme),
                    Expanded(
                      key: const ValueKey('settings-content'),
                      child: FadeTransition(
                        opacity: _paneOpacity,
                        child: IndexedStack(
                          index: pages.indexOf(_activeTab.page),
                          sizing: StackFit.expand,
                          children: [
                            for (final page in pages)
                              TickerMode(
                                key: ValueKey(page),
                                enabled: page == _activeTab.page,
                                child: ExcludeFocus(
                                  excluding: page != _activeTab.page,
                                  child: _panes.putIfAbsent(
                                    page,
                                    () => _contentPane(
                                      page,
                                      t,
                                      ru,
                                      narrow,
                                      theme,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
