import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../features/import-media/import_panel.dart' show ImportProvider;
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
import '../shared/i18n/generated/legacy_views.g.dart' as legacy;
import '../shared/i18n/index.dart';
import '../shared/theme/appearance.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/ui/button.dart';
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

  (String, String) copy(Translations t) => switch (this) {
    general => (
      t.settingsModal.sections.general.title,
      t.settingsModal.sections.general.description,
    ),
    sources => (
      t.settingsModal.sections.sources.title,
      t.settingsModal.sections.sources.description,
    ),
    data => (
      t.settingsModal.sections.data.title,
      t.settingsModal.sections.data.description,
    ),
    access => (
      t.settingsModal.sections.access.title,
      t.settingsModal.sections.access.description,
    ),
    app => (
      t.settingsModal.sections.app.title,
      t.settingsModal.sections.app.description,
    ),
  };
}

String settingsTabLabel(SettingsTab tab, Translations t) => switch (tab) {
  SettingsTab.sources => t.settingsModal.sections.providers,
  SettingsTab.search => t.settingsModal.tabs.search,
  SettingsTab.network => t.settingsModal.sections.networkAndOfflineDatabases,
  SettingsTab.storage => t.settingsModal.tabs.storage,
  SettingsTab.importTab => t.settingsModal.tabs.import,
  SettingsTab.backup => t.settingsModal.sections.backupsAndExport,
  SettingsTab.reading => t.settingsModal.reading.title,
  SettingsTab.update => t.settingsModal.tabs.update,
  SettingsTab.appearance => t.settingsModal.tabs.appearance,
  SettingsTab.desktop => t.settingsModal.closeBehavior.title,
  SettingsTab.apiTokens => t.settingsModal.apiTokens.title,
};

String settingsSearchResultLabel(SettingsTab tab, Translations t) =>
    '${settingsTabLabel(tab, t)} · ${tab._section.copy(t).$1}';

class SettingsSearchIndex {
  final _searchIndex = <SettingsTab, ({String title, String terms})>{};
  Translations? _indexedTranslations;
  String? _lastSearch;
  List<SettingsTab> _searchMatches = const [];

  String _searchTerms(SettingsTab tab, Translations t) => switch (tab) {
    SettingsTab.appearance => [
      t.settingsModal.sections.appearanceSearchTerms,
      t.settingsModal.appearance.blurredCoverSources,
      t.settingsModal.appearance.quotesNotesTitle,
    ].join(' '),
    SettingsTab.sources => t.settingsModal.sections.sourcesSearchTerms,
    SettingsTab.search =>
      '${t.settingsModal.sections.searchSearchTerms} ${t.searchAliases.autoExternalSearch}',
    SettingsTab.network => t.settingsModal.sections.networkSearchTerms,
    SettingsTab.storage => t.settingsModal.sections.storageSearchTerms,
    SettingsTab.importTab =>
      _providers.map((provider) => provider.labelFor(t)).join(' '),
    SettingsTab.backup => t.settingsModal.sections.backupSearchTerms,
    SettingsTab.apiTokens => t.settingsModal.sections.apiTokensSearchTerms,
    SettingsTab.desktop => t.settingsModal.sections.desktopSearchTerms,
    SettingsTab.update => t.settingsModal.sections.updateSearchTerms,
    SettingsTab.reading => t.settingsModal.sections.readingSearchTerms,
  };

  static final _searchSeparators = RegExp(legacy.settingsSearchSeparators);

  static final _providers = {
    ...ImportProvider.visibleProviders,
    ...ImportProvider.fileFormats,
  };

  String? providerFor(String query) {
    final t = _indexedTranslations;
    if (t == null) return null;
    final term = normalizeSettingsSearch(query);
    for (final provider in _providers) {
      if (normalizeSettingsSearch(provider.labelFor(t)) == term) {
        return provider.id;
      }
    }
    return null;
  }

  static String normalizeSettingsSearch(String value) => value
      .toLowerCase()
      .replaceAll(legacy.russianYo, legacy.russianYe)
      .replaceAll(_searchSeparators, ' ')
      .trim();

  void update(Translations t) {
    if (identical(_indexedTranslations, t)) return;
    _indexedTranslations = t;
    _lastSearch = null;
    _searchIndex.clear();
    for (final tab in SettingsTab.values) {
      final label = settingsTabLabel(tab, t);
      _searchIndex[tab] = (
        title: normalizeSettingsSearch(label),
        terms: normalizeSettingsSearch(
          '$label ${tab._section.copy(t).$1} ${_searchTerms(tab, t)}',
        ),
      );
    }
  }

  List<SettingsTab> match(String value) {
    final query = normalizeSettingsSearch(value);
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
  static const _transitionDuration = Workspace.settle;

  late final _paneTransition = AnimationController(
    vsync: this,
    duration: _transitionDuration,
    value: 1,
  );
  late final _paneOpacity = _paneTransition.drive(
    Tween<double>(
      begin: 0.55,
      end: 1,
    ).chain(CurveTween(curve: Workspace.curve)),
  );
  late SettingsTab _activeTab;
  final _mountedPages = <SettingsTab>{};
  final _lastTab = <_SettingsSection, SettingsTab>{};
  final _headingKeys = <SettingsTab, GlobalKey>{};
  final _readingKey = GlobalKey();
  final _proxyKey = GlobalKey();
  final _updateKey = GlobalKey();
  final _searchFocus = FocusNode();
  final _searchController = TextEditingController();
  final _panes = <SettingsTab, Widget>{};
  // Cached panes in the same section share the underline's animation.
  final _subtabControllers = <_SettingsSection, TabController>{};
  Duration? _subtabAnimationDuration;
  ({Translations t, bool narrow, TsundokuTheme theme})? _paneLayout;
  final _settingsSearch = SettingsSearchIndex();
  String _typedQuery = '';
  String? _initialImportProvider;
  SettingsTab _sourcesPane = SettingsTab.sources;
  bool _confirmingExit = false;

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
        : TsundokuTheme.of(context).motion(_transitionDuration);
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

  /// Route and pane navigation must wait before changing the history cursor.
  bool deferAppearanceExit(VoidCallback leave) {
    if (_activeTab.page != SettingsTab.appearance) return false;
    if (_confirmingExit) return true;
    final discard = ref.read(visualPreviewProvider.notifier).discard;
    if (discard == null) return false;
    unawaited(_confirmDiscard(discard, leave));
    return true;
  }

  Future<void> _confirmDiscard(VoidCallback discard, VoidCallback leave) async {
    final a = ref.read(tProvider).appearance;
    _confirmingExit = true;
    bool? confirmed;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(a.discardTitle),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, false),
              child: Text(a.keepEditing),
            ),
            TsundokuButton(
              variant: ButtonVariant.danger,
              onPressed: () => Navigator.pop(context, true),
              child: Text(a.discard),
            ),
          ],
        ),
      );
    } finally {
      _confirmingExit = false;
    }
    if (!mounted || confirmed != true) return;
    if (!identical(ref.read(visualPreviewProvider.notifier).discard, discard)) {
      return;
    }
    discard();
    leave();
  }

  void setTab(SettingsTab tab, {bool fromSearch = false}) {
    if (_activeTab == tab) {
      if (fromSearch) _activate(tab, fromSearch: true);
      return;
    }
    if (tab.page != SettingsTab.appearance &&
        deferAppearanceExit(() => setTab(tab, fromSearch: fromSearch))) {
      return;
    }
    final previous = _activeTab;
    setState(() => _activate(tab, fromSearch: fromSearch));
    _updatePaneTransition(previous);
    widget.onTabChanged?.call(tab);
  }

  void _updatePaneTransition(SettingsTab previous) {
    if (previous._section == _activeTab._section ||
        MediaQuery.disableAnimationsOf(context) ||
        TsundokuTheme.of(context).reducedMotion) {
      _paneTransition.value = 1;
    } else {
      _paneTransition.forward(from: 0);
    }
  }

  void _openProxy() {
    setTab(SettingsTab.network);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _proxyKey.currentContext;
      if (anchor == null || _activeTab != SettingsTab.network) return;
      unawaited(Scrollable.ensureVisible(anchor));
    });
  }

  void _openSearchResult(SettingsTab tab) {
    // Autocomplete has already replaced the field with the tab label.
    // Only seed a new pane. Never overwrite an existing import draft.
    if (tab == SettingsTab.importTab && !_mountedPages.contains(tab.page)) {
      _initialImportProvider = _settingsSearch.providerFor(_typedQuery);
    }
    _typedQuery = '';
    _searchController.clear();
    _searchFocus.unfocus();
    setTab(tab, fromSearch: true);
  }

  Widget _buildHeader(Translations t, TsundokuTheme theme, bool narrow) {
    _settingsSearch.update(t);
    final title = Text(
      t.settingsModal.title,
      style: Theme.of(context).textTheme.titleLarge,
    );
    final close = widget.onClose == null
        ? null
        : IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () {
              final close = widget.onClose!;
              if (!deferAppearanceExit(close)) close();
            },
            icon: const Icon(LucideIcons.x, size: 18),
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.borderSubtle)),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          key: const ValueKey('settings-header-content'),
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? Workspace.inset : Workspace.group,
              vertical: theme.gap,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stackSearch =
                    constraints.maxWidth <
                    MediaQuery.textScalerOf(context).scale(14) * 31;
                final search = _buildHeaderSearch(t, theme);
                // Embedded pages already have the shell's route heading.
                if (close == null) {
                  return Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: stackSearch ? double.infinity : 340,
                      ),
                      child: search,
                    ),
                  );
                }
                if (stackSearch) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [
                      Row(
                        children: [
                          Expanded(child: title),
                          close,
                        ],
                      ),
                      search,
                    ],
                  );
                }
                return Row(
                  spacing: 12,
                  children: [
                    title,
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: search,
                        ),
                      ),
                    ),
                    close,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderSearch(Translations t, TsundokuTheme theme) =>
      Autocomplete<SettingsTab>(
        textEditingController: _searchController,
        focusNode: _searchFocus,
        optionsMaxHeight: 180,
        optionsBuilder: (value) => _settingsSearch.match(value.text),
        displayStringForOption: (tab) => settingsSearchResultLabel(tab, t),
        onSelected: _openSearchResult,
        fieldViewBuilder: (context, controller, focus, submit) =>
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => TextField(
                key: const ValueKey('settings-header-search'),
                onChanged: (value) => _typedQuery = value,
                controller: controller,
                focusNode: focus,
                onTapOutside: (_) => focus.unfocus(),
                style: Theme.of(context).textTheme.bodyMedium,
                decoration: InputDecoration(
                  isDense: true,
                  enabledBorder: Theme.of(context)
                      .inputDecorationTheme
                      .enabledBorder
                      ?.copyWith(
                        borderSide: BorderSide(color: theme.borderSubtle),
                      ),
                  hintText: t.settingsModal.sections.searchHint,
                  prefixIcon:
                      value.text.trim().isNotEmpty &&
                          _settingsSearch.match(value.text).isEmpty
                      ? Tooltip(
                          message: t.settingsModal.sections.noSettingsFound,
                          child: const Icon(LucideIcons.searchX, size: 16),
                        )
                      : const Icon(LucideIcons.search, size: 16),
                  prefixIconConstraints: BoxConstraints(
                    minHeight: theme.target(context),
                    minWidth: Workspace.section,
                  ),
                  suffixIconConstraints: BoxConstraints(
                    minHeight: theme.target(context),
                    minWidth: theme.target(context),
                  ),
                  suffixIcon: value.text.isNotEmpty
                      ? IconButton(
                          onPressed: controller.clear,
                          tooltip: t.settingsModal.sections.clearSearch,
                          icon: const Icon(
                            LucideIcons.x,
                            size: Workspace.iconSmall,
                          ),
                        )
                      : null,
                ),
                onSubmitted: (_) => submit(),
              ),
            ),
      );

  Widget _sectionButton(
    _SettingsSection section,
    Translations t,
    TsundokuTheme theme,
  ) {
    final selected = section == _activeTab._section;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Workspace.micro),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? theme.bgActive : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Workspace.radius),
          ),
          child: TextButton(
            onPressed: () => setTab(_lastTab[section] ?? section.tabs.first),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Workspace.related,
                children: [
                  Icon(
                    selected ? LucideIcons.check : section.icon,
                    size: Workspace.iconSmall,
                    color: selected ? theme.accentSoft : theme.textMuted,
                  ),
                  Flexible(
                    child: Text(
                      section.copy(t).$1,
                      style: TextStyle(
                        color: selected ? theme.textPrimary : theme.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebar(Translations t, TsundokuTheme theme) {
    return Container(
      width: 248,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: theme.borderSubtle)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(Workspace.field),
        children: [
          for (final section in _SettingsSection.values) ...[
            if (section == _SettingsSection.general ||
                section == _SettingsSection.sources ||
                section == _SettingsSection.access)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Workspace.field,
                  Workspace.inset,
                  Workspace.field,
                  Workspace.tight,
                ),
                child: Text(
                  switch (section) {
                    _SettingsSection.general =>
                      t.settingsModal.sections.applicationGroup,
                    _SettingsSection.sources =>
                      t.settingsModal.sections.contentGroup,
                    _ => t.settingsModal.sections.systemGroup,
                  },
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: theme.textMuted),
                ),
              ),
            _sectionButton(section, t, theme),
          ],
        ],
      ),
    );
  }

  Widget _subtabs(
    _SettingsSection section,
    Translations t,
    TsundokuTheme theme,
  ) {
    final materialTheme = Theme.of(context);
    final minTabHeight = theme.target(context);
    const indicatorHeight = Workspace.focusWidth;
    const verticalPadding = Workspace.related;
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
      dividerColor: theme.borderSubtle,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: theme.roles.edge, width: indicatorHeight),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      indicatorAnimation: TabIndicatorAnimation.linear,
      indicatorWeight: indicatorHeight,
      labelColor: theme.textPrimary,
      unselectedLabelColor: theme.textMuted,
      labelStyle: labelStyle?.copyWith(fontWeight: FontWeight.w600),
      unselectedLabelStyle: labelStyle?.copyWith(fontWeight: FontWeight.w400),
      labelPadding: const EdgeInsets.symmetric(horizontal: Workspace.field),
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
                child: Text(settingsTabLabel(tab, t)),
              ),
            ),
          ),
      ],
    );
  }

  Widget _contentPane(
    SettingsTab page,
    Translations t,
    bool narrow,
    TsundokuTheme theme,
  ) {
    final section = page._section;
    final visibleTab = page == SettingsTab.sources ? _sourcesPane : page;
    final (title, description) = section.copy(t);
    return TsundokuSmoothScrollScope(
      key: ValueKey(page),
      child: TsundokuSmoothScrollView(
        padding: EdgeInsets.fromLTRB(
          narrow ? Workspace.inset : Workspace.group,
          narrow ? Workspace.inset : Workspace.group,
          narrow ? Workspace.inset : Workspace.group,
          64,
        ),
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    key: _headingFor(page),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: theme.textMuted),
                ),
                const SizedBox(height: Workspace.inset),
                if (section.tabs.length > 1) ...[
                  _subtabs(section, t, theme),
                  const SizedBox(height: Workspace.group),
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
      const SizedBox(height: Workspace.section),
      const SearchTab(embedded: true, section: SearchTabSection.sidebar),
      const SizedBox(height: Workspace.section),
      ReadingTab(key: _readingKey, embedded: true),
    ],
    SettingsTab.sources || SettingsTab.network => [
      SourcesTab(
        embedded: true,
        proxyKey: _proxyKey,
        onConfigureProxy: _openProxy,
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
      ImportTab(
        initialProviderId: _initialImportProvider,
        embedded: true,
        onImportCompleted: widget.onImportCompleted,
        onNavigateToList: widget.onNavigateToList,
        onNavigateToMedia: widget.onNavigateToMedia,
      ),
    ],
    SettingsTab.backup => [const BackupTab(embedded: true)],
    SettingsTab.apiTokens => [
      const DesktopTab(embedded: true, section: DesktopTabSection.servers),
      const SizedBox(height: Workspace.section),
      const ApiTokensTab(embedded: true),
    ],
    SettingsTab.desktop || SettingsTab.update => [
      const DesktopTab(embedded: true, section: DesktopTabSection.window),
      const SizedBox(height: Workspace.section),
      UpdateTab(key: _updateKey, embedded: true),
      const SizedBox(height: Workspace.section),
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
              _buildHeader(t, theme, narrow),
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
                        horizontal: Workspace.inset,
                        vertical: Workspace.tight,
                      ),
                      child: Row(
                        spacing: Workspace.related,
                        children: [
                          for (final section in _SettingsSection.values)
                            _sectionButton(section, t, theme),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!narrow) _sidebar(t, theme),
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
                                    () => _contentPane(page, t, narrow, theme),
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
