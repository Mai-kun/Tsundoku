/// The application shell coordinates navigation, startup state, and global overlays.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide ContextMenuController;
import 'package:slang_flutter/slang_flutter.dart' show ExtAppLocale;

import '../features/create-media/create_modal.dart';
import '../features/drop-reason/drop_reason_modal.dart';
import '../features/drop-reason/drop_reason_prompt.dart';
import '../features/edit-media/edit_media_workspace.dart';
import '../features/import-media/import_modal.dart';
import '../features/lists/create_list_modal.dart';
import '../features/prefetch-details/media_detail_prefetch.dart';
import '../features/search-external/search_modal.dart';
import '../features/settings/first_run_storage_modal.dart';
import '../features/stale-triage/stale_backlog_modal.dart';
import '../shared/api/api.dart';
import '../shared/api/jobs_client.dart';
import '../shared/api/navigation_categories.dart';
import '../shared/i18n/index.dart';
import '../shared/api/offline_mode.dart';
import '../shared/api/server_connections.dart';
import '../shared/api/server_session.dart';
import '../shared/platform/platform.dart';
import '../shared/platform/app_icon.dart';
import '../shared/platform/windows_update_close.dart';
import '../shared/search/omni_library.dart';
import '../shared/search/search_commands.dart';
import '../shared/theme/appearance.dart';
import '../shared/theme/tsundoku_tokens.dart';
import '../shared/types/enums.dart' hide SettingsTab;
import '../shared/types/models.dart';
import '../shared/ui/confirm_modal.dart';
import '../shared/ui/confirm_dialog.dart';
import '../shared/ui/context_menu.dart';
import '../shared/ui/image_lightbox.dart';
import '../shared/ui/context_menu_controller.dart';
import '../shared/ui/lightbox.dart';
import '../shared/ui/modal.dart';
import '../shared/ui/popover_menu.dart';
import '../shared/ui/tsundoku_image.dart';
import '../shared/ui/tsundoku_scroll.dart';
import '../shared/ui/toast.dart';
import '../shared/utils/app_exit.dart';
import '../shared/utils/progress_debounce.dart';
import '../shared/utils/ui_settings.dart';
import '../views/calendar_view.dart';
import '../views/category_model.dart';
import '../views/goals_view.dart';
import '../views/history_view.dart';
import '../views/home_view.dart';
import '../views/lists_view.dart';
import '../views/media_detail_view.dart';
import '../views/franchise_group_detail_view.dart';
import '../shared/api/franchise_counting.dart';
import '../shared/api/media_presentation.dart';
import '../views/settings_view.dart';
import '../views/show_seasons_view.dart';
import '../views/stats_view.dart';
import '../widgets/media-detail/detail_types.dart';
import '../widgets/layout/app_shell.dart';
import '../widgets/layout/background_jobs_modal.dart';
import '../widgets/layout/close_app_modal.dart';
import '../widgets/layout/header.dart';
import '../widgets/layout/sidebar.dart';
import '../widgets/layout/toast_container.dart';
import 'navigation_history.dart';

bool isPortedView(AppView view) => true;

final firstRunStorageEnabledProvider = Provider<bool>((ref) => !kDebugMode);

/// Root widget for the app. It owns the ProviderScope so it can also run independently in tests.
class TsundokuApp extends StatelessWidget {
  /// Overrides for testing the app with isolated services.
  final List<dynamic>? providerOverrides;

  /// Optional debug overlay builder, used by Flutter Agentation in development.
  final TransitionBuilder? debugOverlayBuilder;

  const TsundokuApp({
    super.key,
    this.providerOverrides,
    this.debugOverlayBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: (providerOverrides ?? const <dynamic>[]).cast(),
      child: TranslationProvider(
        child: Consumer(
          builder: (_, ref, _) {
            final epoch = ref.watch(serverSessionEpochProvider);
            final revision = ref.watch(serverDataRevisionProvider);
            ref.listen(serverSessionEpochProvider, (_, _) {
              final cache = PaintingBinding.instance.imageCache;
              cache.clear();
              cache.clearLiveImages();
            });
            final themes = ref.watch(appThemesProvider);
            return MaterialApp(
              key: ValueKey(epoch),
              navigatorKey: ref.watch(serverSessionNavigatorKeyProvider),
              locale: ref.watch(i18nProvider).appLocale.flutterLocale,
              supportedLocales: AppLocaleUtils.supportedLocales,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              title: 'Tsundoku',
              debugShowCheckedModeBanner: false,
              theme: themes.light,
              darkTheme: themes.dark,
              themeMode: themes.mode,
              themeAnimationDuration: Duration.zero,
              builder: (context, child) {
                final selectionStyle = DefaultSelectionStyle.of(context);
                Widget built = Overlay.wrap(
                  child: Material(
                    color: Colors.transparent,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        child ?? const SizedBox.shrink(),
                        const ImageLightbox(),
                        const ToastContainer(),
                        const ContextMenu(),
                      ],
                    ),
                  ),
                );
                if (kDebugMode && debugOverlayBuilder != null) {
                  built = debugOverlayBuilder!(context, built);
                }
                return DefaultSelectionStyle(
                  cursorColor: selectionStyle.cursorColor,
                  selectionColor: selectionStyle.selectionColor,
                  mouseCursor: MouseCursor.defer,
                  child: withMotionPreference(context, themes.reduced, built),
                );
              },
              home: _AppRouter(key: ValueKey(revision)),
            );
          },
        ),
      ),
    );
  }
}

class _AppRouter extends ConsumerStatefulWidget {
  const _AppRouter({super.key});

  @override
  ConsumerState<_AppRouter> createState() => _AppRouterState();
}

class _AppRouterState extends ConsumerState<_AppRouter>
    with ServerDataState<_AppRouter> {
  AppView _activeView = AppViews.home;
  AppView _renderedView = AppViews.home;
  Category? _activeCategory;
  String? _selectedMediaId;
  MediaItem? _selectedMediaItem;
  String? _selectedListId;
  AppView _previousView = AppViews.home;
  int _mediaRevision = 0;
  bool _isExitModalOpen = false; // CloseAppModal ✓
  bool _exitModalForcePrompt = false;
  VoidCallback? _removeWindowCloseListener;
  VoidCallback? _removeWindowsUpdateCloseListener;
  VoidCallback? _removeWindowGeometryListener;
  Timer? _geometrySaveTimer;
  WindowGeometry? _lastAppliedGeometry;
  StorageSettings? _firstRunSettings;
  bool _storageCheckFailed = false;
  bool _checkingStorage = false;
  final Map<String, SmoothScrollController> _viewScrollControllers =
      <String, SmoothScrollController>{};
  final SmoothScrollController _detailScroll = createTsundokuScrollController();
  final List<String> _cachedViewKeys = <String>[AppViews.home];
  VoidCallback? _removeJobSettledListener;
  bool _userNavigated = false;
  Map<String, String> get _routeParameters =>
      kIsWeb ? Uri.base.queryParameters : const {};
  AppExit get _appExit => AppExit(ref.read(apiClientProvider));
  bool get _hasLocalServer => ref.read(serverConnectionsProvider).isLocalServer;
  late final ContextMenuController _contextMenuController;

  final _editorKey = GlobalKey<EditMediaWorkspaceState>();
  final _appShellKey = GlobalKey<AppShellState>();
  final _pageModals = GlobalKey<PageModalHostState>();
  final _dropReasonKey = GlobalKey<DropReasonModalState>();
  bool _isCreateOpen = false; // CreateModal ✓
  MediaItem? _editingItem;
  bool _isSearchOpen = false; // SearchModal ✓
  bool _initialExternalSearch = false;
  final GlobalKey<SearchModalState> _searchModalKey =
      GlobalKey<SearchModalState>();
  String _initialSearchType = 'all';
  String _initialSearchQuery = '';
  String _initialSearchSource = '';
  bool _initialSearchByCreator = false;
  bool _isStaleBacklogOpen = false; // StaleBacklogModal ✓
  String _settingsTabRequest = 'appearance';
  final _settingsViewKey = GlobalKey<SettingsViewState>();
  String _detailTabRequest = 'overview';

  List<String> get _categories => <String>[
    ...baseCategories,
    ...ref.read(navigationCategoriesProvider).map((c) => c.id),
  ];

  @override
  void initState() {
    super.initState();
    configureTsundokuImageCache();
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
    _contextMenuController = ref.read(contextMenuStoreProvider.notifier);
    _contextMenuController.setAppMenuItemsBuilder(_buildAppContextMenuItems);
    final params = _routeParameters;
    if (params['search'] == 'true' || params['search'] == '1') {
      _isSearchOpen = true;
      _initialSearchQuery = params['query'] ?? '';
    }
    // Initialize the offline provider after the first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isCurrentServerData) return;
      ref.read(offlineModeProvider.notifier).init();
      _warmSearch();
    });
    unawaited(platformService.setPreventClose(true));
    _removeWindowCloseListener = platformService.addWindowCloseListener(() {
      unawaited(handleExitClick(forcePrompt: false));
    });
    _removeWindowsUpdateCloseListener = watchWindowsUpdateCloseRequest(
      flush: _flushBeforeExit,
      close: platformService.closeWindow,
    );
    // Restore window geometry and debounce saves from window changes.
    _removeWindowGeometryListener = platformService.addWindowGeometryListener(
      _scheduleGeometrySave,
    );
    // Load promoted categories before restoring a route that depends on one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isCurrentServerData) return;
      unawaited(_restoreStartupView());
      if (params['edit'] == 'true' || params['edit'] == '1') {
        unawaited(_openStartupEditor(params['mediaId']));
      }
      unawaited(setAppIcon(ref.read(uiSettingsProvider).appIcon));
      final jobs = ref.read(jobsClientProvider.notifier);
      final removeListener = jobs.onJobSettled((job) {
        if (!isCurrentServerData) return;
        final cache = ref.read(mediaDetailCacheProvider);
        final mediaId = job.mediaId;
        if (mediaId == null) {
          cache.clear();
        } else {
          cache.invalidate(mediaId);
        }
        mediaChanged();
      });
      _removeJobSettledListener = () {
        removeListener();
        jobs.disconnect();
      };
      jobs.connect();
      if (ref.read(firstRunStorageEnabledProvider)) {
        unawaited(_checkFirstRunStorage());
      }
    });
  }

  Future<void> _checkFirstRunStorage() async {
    if (!isCurrentServerData || _checkingStorage) return;
    _checkingStorage = true;
    if (_storageCheckFailed) setState(() => _storageCheckFailed = false);
    try {
      final settings = await ref.read(apiClientProvider).getStorageSettings();
      if (isCurrentServerData &&
          !settings.isDevSandbox &&
          settings.isFirstRunSetupRequired) {
        setState(() => _firstRunSettings = settings);
      }
    } catch (_) {
      if (isCurrentServerData) setState(() => _storageCheckFailed = true);
    } finally {
      _checkingStorage = false;
    }
  }

  Future<void> _restoreStartupView() async {
    await Future.wait([
      ref
          .read(uiSettingsProvider.notifier)
          .loadPersisted(localServer: _hasLocalServer),
      ref
          .read(navigationCategoriesProvider.notifier)
          .loadNavigationCategories(),
    ]);
    if (!isCurrentServerData) return;
    unawaited(_applySavedWindowGeometry());
    if (_userNavigated) return;

    final params = _routeParameters;
    final requested = params['sub'] ?? params['view'];
    final id = params['mediaId'];
    if (requested != null &&
        _isTransientView(requested) &&
        id != null &&
        id.trim().isNotEmpty) {
      final target = AppNavigationState(
        view: requested,
        mediaId: id,
        detailTab: params['tab'] ?? 'overview',
      );
      ref.read(navigationHistoryProvider.notifier).replaceCurrent(target);
      _applyNavigationState(target);
      return;
    }
    final saved = ref.read(uiSettingsProvider).lastView;
    final view =
        requested != null &&
            _isValidView(requested) &&
            !_isTransientView(requested)
        ? requested
        : _isValidView(saved) && !_isTransientView(saved)
        ? saved
        : AppViews.home;
    if (view == AppViews.settings) {
      _settingsTabRequest = SettingsTab.fromWire(
        params['tab'] ?? _settingsTabRequest,
      ).wire;
    }
    _replaceInitialView(view);
  }

  Future<void> _openStartupEditor(String? mediaId) async {
    if (mediaId == null || mediaId.trim().isEmpty) {
      openCreate();
      return;
    }

    try {
      final item = await ref.read(apiClientProvider).getMediaItem(mediaId);
      if (isCurrentServerData && !_userNavigated) openCreate(item);
    } on Exception {
      // The requested media may no longer be present on this server.
    }
  }

  @override
  void dispose() {
    _removeJobSettledListener?.call();
    _contextMenuController.clearAppMenuItemsBuilder(_buildAppContextMenuItems);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _removeWindowCloseListener?.call();
    _removeWindowCloseListener = null;
    _removeWindowsUpdateCloseListener?.call();
    _removeWindowGeometryListener?.call();
    _removeWindowGeometryListener = null;
    _geometrySaveTimer?.cancel();
    for (final ctrl in _viewScrollControllers.values) {
      ctrl.dispose();
    }
    _detailScroll.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  /// Restore saved window geometry if it becomes available after window initialization.
  Future<void> _applySavedWindowGeometry() async {
    final saved = ref.read(uiSettingsProvider).window;
    if (saved == const WindowGeometry()) return;
    if (saved == _lastAppliedGeometry) return;
    _lastAppliedGeometry = saved;
    try {
      final displays = await platformService.getDisplayBounds();
      final clamped = clampWindowGeometry(
        saved,
        minimumSize: const Size(960, 640),
        displays: displays,
      );
      await platformService.applyWindowGeometry(clamped);
    } catch (_) {}
  }

  /// Coalesce resize and move events into one persisted geometry update.
  void _scheduleGeometrySave() {
    _geometrySaveTimer?.cancel();
    _geometrySaveTimer = Timer(const Duration(milliseconds: 400), () async {
      final geometry = await platformService.getWindowGeometry();
      if (!isCurrentServerData || geometry == null) return;
      await ref.read(uiSettingsProvider.notifier).setWindowGeometry(geometry);
    });
  }

  SmoothScrollController _controllerFor(String viewKey) {
    return _viewScrollControllers.putIfAbsent(
      viewKey,
      () => createTsundokuScrollController(),
    );
  }

  bool _isTransientView(AppView view) =>
      view == AppViews.detail ||
      view == AppViews.seasons ||
      view == AppViews.franchise;

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  bool _isCategory(AppView view) => _categories.contains(view);

  bool _isValidView(AppView view) =>
      AppViews.builtin.contains(view) || _isCategory(view);

  String _cachedKey(AppView view) => _isCategory(view) ? AppViews.home : view;

  /// Single entry point for changing views.
  void switchView(AppView view) {
    final key = _cachedKey(view);
    if (key == AppViews.home) {
      _activeCategory = view == AppViews.home ? null : view;
    }
    if (!_isTransientView(view) && !_cachedViewKeys.contains(key)) {
      _cachedViewKeys.add(key);
    }
    _renderedView = view;
  }

  void _applyNavigationState(AppNavigationState target) {
    setState(() {
      _activeView = target.view;
      _selectedMediaId = target.mediaId;
      _selectedMediaItem = target.mediaItem;
      if (target.view == AppViews.settings && target.settingsTab != null) {
        _settingsTabRequest = target.settingsTab!;
      }
      if (target.view == AppViews.lists) {
        _selectedListId = target.listId;
      }
      _detailTabRequest = target.detailTab;
      switchView(target.view);
    });
    if (_isTransientView(target.view)) {
      _resetDetailScroll();
    } else {
      ref.read(uiSettingsProvider.notifier).setLastView(target.view);
    }
  }

  void _replaceInitialView(AppView view) {
    final initial = AppNavigationState(
      view: view,
      settingsTab: view == AppViews.settings ? _settingsTabRequest : null,
      listId: view == AppViews.lists ? _selectedListId : null,
    );
    ref.read(navigationHistoryProvider.notifier).reset(initial);
    _applyNavigationState(initial);
  }

  bool _confirmSettingsExit(VoidCallback leave, {int historyStep = 0}) {
    if (_activeView != AppViews.settings) return false;
    if (historyStep != 0) {
      final history = ref.read(navigationHistoryProvider);
      // Reading settings are a scroll target in the same appearance pane.
      final index = history.currentIndex + historyStep;
      if (index >= 0 && index < history.history.length) {
        final target = history.history[index];
        if (target.view == AppViews.settings &&
            SettingsTab.fromWire(target.settingsTab ?? _settingsTabRequest)
                    .page ==
                SettingsTab.appearance) {
          return false;
        }
      }
    }
    return _settingsViewKey.currentState?.deferAppearanceExit(() {
          if (isCurrentServerData && _activeView == AppViews.settings) leave();
        }) ==
        true;
  }

  void navigate(AppView view, {String? listId}) {
    if (!_isValidView(view)) return;
    if (view != AppViews.settings &&
        _confirmSettingsExit(() => navigate(view, listId: listId))) {
      return;
    }
    _userNavigated = true;
    final nextListId = view == AppViews.lists ? listId : null;
    if (view == AppViews.lists) {
      _selectedListId = nextListId;
    }
    final nextState = AppNavigationState(
      view: view,
      settingsTab: view == AppViews.settings ? _settingsTabRequest : null,
      listId: nextListId,
    );
    ref.read(navigationHistoryProvider.notifier).push(nextState);
    _applyNavigationState(nextState);
  }

  /// Every caller (card click, related tile, search result) lands here.
  void openDetail(MediaItem item) {
    if (_confirmSettingsExit(() => openDetail(item))) return;
    if (item.isGroup) {
      openFranchise(item.franchiseId ?? item.id);
      return;
    }
    _userNavigated = true;
    if (!_isTransientView(_activeView)) {
      _previousView = _activeView;
    }
    final nextState = AppNavigationState(
      view: AppViews.detail,
      mediaId: item.id,
      mediaItem: item,
      detailTab: 'overview',
    );
    ref.read(navigationHistoryProvider.notifier).push(nextState);
    _applyNavigationState(nextState);
  }

  void openDetailById(String id) {
    if (_confirmSettingsExit(() => openDetailById(id))) return;
    _userNavigated = true;
    if (!_isTransientView(_activeView)) {
      _previousView = _activeView;
    }
    final nextState = AppNavigationState(
      view: AppViews.detail,
      mediaId: id,
      detailTab: 'overview',
    );
    ref.read(navigationHistoryProvider.notifier).push(nextState);
    _applyNavigationState(nextState);
  }

  void openFranchise(String id) {
    if (_confirmSettingsExit(() => openFranchise(id))) return;
    _userNavigated = true;
    if (!_isTransientView(_activeView)) _previousView = _activeView;
    final nextState = AppNavigationState(view: AppViews.franchise, mediaId: id);
    ref.read(navigationHistoryProvider.notifier).push(nextState);
    _applyNavigationState(nextState);
  }

  void _franchiseChanged() =>
      ref.read(franchiseRevisionProvider.notifier).changed();

  void _openNewFranchise(String id) {
    _franchiseChanged();
    openFranchise(id);
  }

  void _rememberDetailTab(AppView view, String id, String tab) {
    final current = ref.read(navigationHistoryProvider).current;
    if (current.view != view ||
        current.mediaId != id ||
        current.detailTab == tab) {
      return;
    }
    _detailTabRequest = tab;
    ref
        .read(navigationHistoryProvider.notifier)
        .replaceCurrent(current.copyWith(detailTab: tab));
  }

  void _closeUngroupedFranchise() {
    final id = _selectedMediaId;
    if (_activeView != AppViews.franchise || id == null) return;
    final history = ref.read(navigationHistoryProvider.notifier);
    _applyNavigationState(history.removeFranchise(id));
  }

  void mediaChanged() {
    if (!isCurrentServerData) return;
    setState(() => _mediaRevision += 1);
    ref.read(omniLibraryProvider.notifier).refresh();
  }

  void _warmSearch({bool serverChanged = false}) {
    if (!isCurrentServerData) return;
    final library = ref.read(omniLibraryProvider.notifier);
    if (serverChanged) {
      library.refresh(clear: true, immediate: true);
    } else {
      library.loadCards().ignore();
    }
    ref.read(apiClientProvider).getSources().ignore();
  }

  bool get _hasLocalModal =>
      _firstRunSettings != null ||
      _isSearchOpen ||
      _isCreateOpen ||
      _isStaleBacklogOpen ||
      _isExitModalOpen;

  bool _hasBlockingModalOpen() {
    final rootNav = Navigator.maybeOf(context, rootNavigator: true);
    return (rootNav != null && rootNav.canPop()) ||
        ref.read(lightboxProvider).isOpen ||
        ref.read(confirmDialogProvider).current != null ||
        ref.read(activeListPickerMediaIdProvider) != null ||
        ref.read(dropPromptStateProvider) != null ||
        ref.read(jobsClientProvider).isModalOpen ||
        _pageModals.currentState?.hasOpenModal == true ||
        _hasLocalModal;
  }

  /// Close the topmost dialog first, then move backward through route history.
  bool goBack({bool closeModals = true}) {
    if (!isCurrentServerData) return false;
    if (closeModals) {
      if (ref.read(contextMenuStoreProvider).isOpen) {
        _contextMenuController.close();
        return true;
      }
      if (ref.read(lightboxProvider).isOpen) {
        ref.read(lightboxProvider.notifier).closeLightbox();
        return true;
      }
      if (PopoverCoordinator.instance.dismissIfCurrent()) return true;
      final rootNav = Navigator.maybeOf(context, rootNavigator: true);
      if (rootNav != null && rootNav.canPop()) {
        unawaited(rootNav.maybePop());
        return true;
      }
      if (ref.read(confirmDialogProvider).current != null) {
        ref.read(confirmDialogProvider.notifier).cancel();
        return true;
      }
      if (_firstRunSettings != null) return true;
      if (ref.read(dropPromptStateProvider) != null) {
        _dropReasonKey.currentState?.handleSkip();
        return true;
      }
      if (_isStaleBacklogOpen) {
        setState(() => _isStaleBacklogOpen = false);
        return true;
      }
      if (_isSearchOpen) {
        if (_searchModalKey.currentState?.handleEscape() == true) {
          return true;
        }
        setState(() => _isSearchOpen = false);
        return true;
      }
      if (_isCreateOpen) {
        if (_editorKey.currentState?.isSubmitting == true) return true;
        setState(() {
          _isCreateOpen = false;
          _editingItem = null;
        });
        return true;
      }
      if (_isExitModalOpen) {
        setState(() {
          _isExitModalOpen = false;
          _exitModalForcePrompt = false;
        });
        return true;
      }
      if (ref.read(jobsClientProvider).isModalOpen) {
        ref.read(jobsClientProvider.notifier).closeModal();
        return true;
      }
      if (_appShellKey.currentState?.closeCreateList() == true) return true;
      if (ref.read(activeListPickerMediaIdProvider) != null) {
        closeListPicker(ref);
        return true;
      }
      if (_pageModals.currentState?.handleBack() == true) return true;
    }

    if (_confirmSettingsExit(goBack, historyStep: -1)) return true;
    final history = ref.read(navigationHistoryProvider.notifier);
    for (var prev = history.goBack(); prev != null; prev = history.goBack()) {
      if (_isValidView(prev.view)) {
        _applyNavigationState(prev);
        return true;
      }
    }
    return false;
  }

  /// Move forward through route history.
  bool goForward() {
    if (!isCurrentServerData || _hasBlockingModalOpen()) return false;
    if (ref.read(navigationHistoryProvider).canGoForward &&
        _confirmSettingsExit(goForward, historyStep: 1)) {
      return true;
    }
    final history = ref.read(navigationHistoryProvider.notifier);
    for (
      var next = history.goForward();
      next != null;
      next = history.goForward()
    ) {
      if (_isValidView(next.view)) {
        _applyNavigationState(next);
        return true;
      }
    }
    return false;
  }

  /// Restore the previous route, falling back to the last view if history is empty.
  void _closeDetail() {
    if (!goBack(closeModals: false)) {
      navigate(_isValidView(_previousView) ? _previousView : AppViews.home);
    }
  }

  /// Delete the item and refresh the library when leaving its detail view.
  Future<void> _deleteFromDetail(String id) async {
    await ref.read(apiClientProvider).deleteMedia(id);
    mediaChanged();
  }

  void _resetDetailScroll() {
    if (_detailScroll.hasClients) {
      _detailScroll.jumpTo(0);
    }
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  void openCreate([MediaItem? item]) {
    setState(() {
      _editingItem = item;
      _isCreateOpen = true;
    });
  }

  void openSearch([Object? context]) =>
      _openSearch(context, external: context != null);

  void _openSearch(Object? context, {required bool external}) {
    setState(() {
      _initialExternalSearch = external;
      if (context is SearchCommand) {
        _initialSearchType = context.mediaType ?? 'all';
        _initialSearchQuery = context.query;
        _initialSearchSource = context.source ?? '';
        _initialSearchByCreator = false;
      } else if (context is String) {
        _initialSearchType = 'all';
        _initialSearchQuery = context;
        _initialSearchSource = '';
        _initialSearchByCreator = false;
      } else if (context is Map<String, dynamic>) {
        _initialSearchType = context['type']?.toString() ?? 'all';
        _initialSearchQuery = context['query']?.toString() ?? '';
        _initialSearchSource = context['source']?.toString() ?? '';
        _initialSearchByCreator = context['byCreator'] == true;
      } else {
        _initialSearchType = 'all';
        _initialSearchQuery = '';
        _initialSearchSource = '';
        _initialSearchByCreator = false;
      }
      _isSearchOpen = true;
    });
  }

  Map<String, String> _searchSections(Translations t) => {
    AppViews.home: t.navigation.home,
    'tvshow': t.navigation.tvshow,
    'movie': t.navigation.movie,
    'anime': t.navigation.anime,
    'manga': t.navigation.manga,
    'game': t.navigation.game,
    'book': t.navigation.book,
    for (final category in ref.read(navigationCategoriesProvider))
      category.id: category.label,
    AppViews.stats: t.navigation.stats,
    AppViews.lists: t.navigation.lists,
    AppViews.history: t.navigation.history,
    AppViews.calendar: t.navigation.calendar,
    AppViews.goals: t.navigation.goals,
    AppViews.settings: t.navigation.settings,
  };

  void _openSearchCommandSettings() {
    if (_isSearchOpen) setState(() => _isSearchOpen = false);
    openSettings('search');
  }

  void openSettings([String tab = 'appearance']) {
    if (SettingsTab.fromWire(tab).page != SettingsTab.appearance &&
        _confirmSettingsExit(() => openSettings(tab))) {
      return;
    }
    setState(() => _settingsTabRequest = tab);
    navigate('settings');
  }

  // ------------------------------------------------------------------
  // Exit flow.
  // ------------------------------------------------------------------

  Future<void> _flushBeforeExit() => Future.wait([
    flushPendingProgressWrites(),
    ref.read(uiSettingsProvider.notifier).flushPendingWrites(),
  ]);

  Future<void> handleExitClick({bool forcePrompt = false}) async {
    if (!_hasLocalServer) {
      await _flushBeforeExit();
      if (!isCurrentServerData) return;
      if (kIsWeb) {
        await ref.read(serverConnectionsProvider.notifier).openServerSelector();
        return;
      }
      await _appExit.exitApp(
        closeWindow: platformService.closeWindow,
        showStoppedScreen: (_) {},
        shutdownServer: false,
      );
      return;
    }
    if (forcePrompt) {
      setState(() {
        _exitModalForcePrompt = true;
        _isExitModalOpen = true;
      });
      return;
    }
    final action = ref.read(uiSettingsProvider).onCloseAction;
    if (action == OnCloseActionPref.ask) {
      setState(() {
        _exitModalForcePrompt = false;
        _isExitModalOpen = true;
      });
      return;
    }
    await _flushBeforeExit();
    if (!isCurrentServerData) return;
    if (action == OnCloseActionPref.exit) {
      await _appExit.exitApp(
        closeWindow: () => platformService.closeWindow(),
        showStoppedScreen: (_) {},
      );
      return;
    }
    _appExit.closeToTray(
      closeWindow: () => platformService.closeWindow(),
      showToast: ({required title, required description}) {
        showToast(ref, ToastOptions(title: title, description: description));
      },
    );
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if ((event.buttons & kBackMouseButton) != 0) {
      goBack();
    } else if ((event.buttons & kForwardMouseButton) != 0) {
      goForward();
    }
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (!isCurrentServerData || event is! KeyDownEvent) return false;

    final isControlOrMeta =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    // Use the physical key so the shortcut also works in non-Latin layouts.
    final isKeyK =
        event.physicalKey == PhysicalKeyboardKey.keyK ||
        event.logicalKey == LogicalKeyboardKey.keyK;

    if (isControlOrMeta && isKeyK) {
      if (!_isSearchOpen && _hasBlockingModalOpen()) return false;
      if (_isSearchOpen) {
        setState(() => _isSearchOpen = false);
      } else {
        openSearch();
      }
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.browserBack) {
      return goBack();
    }
    if (event.logicalKey == LogicalKeyboardKey.browserForward) {
      return goForward();
    }

    final isAltOnly =
        HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isMetaPressed &&
        !HardwareKeyboard.instance.isShiftPressed;
    if (isAltOnly && !_isEditingText()) {
      if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
        return goBack();
      }
      if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
        return goForward();
      }
    }

    return false;
  }

  List<MenuItem> _buildAppContextMenuItems() {
    final t = ref.read(tProvider);
    final api = ref.read(apiClientProvider);
    final selected = _getSelectedText();
    return <MenuItem>[
      if (selected.isNotEmpty) ...[
        MenuItem(
          id: 'copy-selected',
          label: t.contextMenu.copy,
          icon: 'copy',
          action: () => unawaited(platformService.copyText(selected)),
        ),
        MenuItem(
          id: 'search-library-selection',
          label: t.contextMenu.searchInLibrary,
          icon: 'search',
          action: () => _searchLibrary(selected),
        ),
        MenuItem(
          id: 'search-external-selection',
          label: t.contextMenu.searchExternal,
          icon: 'search',
          action: () => openSearch(selected),
        ),
        MenuItem(id: 'separator-selection', kind: 'separator'),
      ],
      MenuItem(
        id: 'search',
        label: t.header.searchButton,
        icon: 'search',
        action: openSearch,
      ),
      if (_hasLocalServer)
        MenuItem(
          id: 'logs',
          label: t.contextMenu.consoleLogs,
          icon: 'logs',
          action: () => unawaited(
            api
                .requestVoid('/api/system/open-logs', method: 'POST')
                .catchError((Object _) {}),
          ),
        ),
      if (_hasLocalServer)
        MenuItem(
          id: 'open-data-dir',
          label: t.contextMenu.openDataDir,
          icon: 'folder',
          action: () => unawaited(
            api
                .requestVoid('/api/system/open-data-dir', method: 'POST')
                .catchError((Object _) {}),
          ),
        ),
      MenuItem(id: 'separator0', kind: 'separator'),
      MenuItem(
        id: 'random-title',
        label: t.contextMenu.randomTitle,
        icon: 'dices',
        action: () => homeRandomPickSignal.value += 1,
      ),
      MenuItem(
        id: 'background-jobs',
        label: t.contextMenu.backgroundJobs,
        icon: 'status',
        action: () => ref.read(jobsClientProvider.notifier).openModal(),
      ),
      MenuItem(id: 'separator1', kind: 'separator'),
      MenuItem(
        id: 'reload',
        label: t.contextMenu.reloadPage,
        icon: 'refresh',
        action: () => ref
            .read(serverConnectionsProvider.notifier)
            .clearAllInMemoryCaches(),
      ),
      MenuItem(
        id: 'settings',
        label: t.navigation.settings,
        icon: 'settings',
        action: () => openSettings(),
      ),
      MenuItem(
        id: 'exit',
        label: t.header.exit,
        icon: 'power',
        kind: 'danger',
        action: () => unawaited(handleExitClick(forcePrompt: true)),
      ),
    ];
  }

  String _getSelectedText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final editable = ctx?.findAncestorStateOfType<EditableTextState>();
    if (editable != null) {
      final controller = editable.widget.controller;
      if (controller.selection.isValid && !controller.selection.isCollapsed) {
        return controller.selection.textInside(controller.text).trim();
      }
    }
    return '';
  }

  void _showAppContextMenu(Offset position) {
    openAppContextMenu(ref, position);
  }

  // ------------------------------------------------------------------
  // ------------------------------------------------------------------

  void _searchLibrary(String selected) {
    if (_confirmSettingsExit(() => _searchLibrary(selected))) return;
    navigate(AppViews.home);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isCurrentServerData) homeSearchSignal.value = selected;
    });
  }

  String _titleForView(AppView view) {
    final t = ref.read(tProvider);
    switch (view) {
      case AppViews.home:
        return t.views.homeTitle;
      case 'stats':
        return t.stats.title;
      case 'lists':
        return t.views.listsTitle;
      case 'history':
        return t.views.historyTitle;
      case 'calendar':
        return t.views.calendarTitle;
      case 'goals':
        return t.views.goalsTitle;
      case 'seasons':
        return t.navigation.seasons;
      case 'detail':
        return t.detail.eyebrow;
      case AppViews.franchise:
        return t.franchiseNavigation.groupTitle;
      case 'settings':
        return t.navigation.settings;
      default:
        // Promoted categories use their configured labels; built-in routes use translations.
        return ref
                .read(navigationCategoriesProvider.notifier)
                .promotedCategoryById(view)
                ?.label ??
            (t['navigation.$view'] as String?) ??
            t.views.homeTitle;
    }
  }

  double get _pageMargin {
    final width = MediaQuery.sizeOf(context).width;
    return Workspace.margin(width >= Workspace.desktop ? width - 240 : width);
  }

  Widget _buildCachedSection(String viewKey, TsundokuTheme th) {
    if (viewKey == AppViews.home) {
      return CustomScrollView(
        key: const ValueKey('scroll-home'),
        controller: _controllerFor(viewKey),
        scrollCacheExtent: const ScrollCacheExtent.pixels(800),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.all(_pageMargin),
            sliver: HomeView(
              key: const ValueKey('home'),
              selectedCategory: _activeCategory,
              active: _cachedKey(_renderedView) == viewKey,
              refreshKey: _mediaRevision,
              loadLibraryCards: ref
                  .read(omniLibraryProvider.notifier)
                  .loadCards,
              invalidateLibraryCards: ref
                  .read(omniLibraryProvider.notifier)
                  .invalidate,
              onOpen: openDetail,
              onGroupCreated: _openNewFranchise,
              onMediaChanged: mediaChanged,
              onListsChanged: mediaChanged,
              onEdit: (item) => openCreate(item),
              onOpenStaleBacklog: () =>
                  setState(() => _isStaleBacklogOpen = true),
              onSearchCommandSettings: _openSearchCommandSettings,
              onSearchLibrary: () => _openSearch(null, external: true),
              onImportLibrary: () => openSettings('import'),
              onClearCategory: () => navigate(AppViews.home),
              initiallyOpenTimeBudget: _routeParameters['popover'] == 'time',
            ),
          ),
        ],
      );
    }
    if (viewKey == AppViews.settings) {
      return LayoutBuilder(
        key: const ValueKey('scroll-settings'),
        builder: (context, constraints) => SizedBox(
          height: constraints.maxHeight,
          child: SettingsView(
            key: _settingsViewKey,
            initialTab: SettingsTab.fromWire(_settingsTabRequest),
            onTabChanged: (tab) {
              _settingsTabRequest = tab.wire;
              ref
                  .read(navigationHistoryProvider.notifier)
                  .push(
                    AppNavigationState(
                      view: AppViews.settings,
                      settingsTab: tab.wire,
                    ),
                  );
            },
            onImportCompleted: mediaChanged,
            onNavigateToList: (listId) => navigate(
              AppViews.lists,
              listId: listId.isEmpty ? null : listId,
            ),
            onNavigateToMedia: (mediaId) => openDetailById(mediaId),
            onTestSearch: (source, type) => openSearch(<String, dynamic>{
              'query': '',
              'source': source,
              'type': type == 'movie' || type == 'anime' || type == 'game'
                  ? type
                  : 'all',
            }),
          ),
        ),
      );
    }

    final Widget inner;
    if (viewKey == AppViews.stats) {
      inner = StatsView(
        key: const ValueKey('stats'),
        refreshKey: _mediaRevision,
        onOpenMedia: (mediaId) => openDetailById(mediaId),
        onOpenStaleBacklog: () => setState(() => _isStaleBacklogOpen = true),
      );
    } else if (viewKey == AppViews.lists) {
      return ListsView(
        key: const ValueKey('lists'),
        scrollController: _controllerFor(viewKey),
        selectedListId: _selectedListId,
        refreshKey: _mediaRevision,
        active: _renderedView == viewKey,
        onListSelected: (listId) {
          setState(() => _selectedListId = listId);
          ref
              .read(navigationHistoryProvider.notifier)
              .push(AppNavigationState(view: AppViews.lists, listId: listId));
        },
        onOpen: openDetail,
        onImportCompleted: mediaChanged,
        createListModalBuilder: (context, editing, onClose, onSaved) =>
            CreateListModal(
              isOpen: true,
              list: editing,
              onClose: onClose,
              onSaved: onSaved,
            ),
        importModalBuilder:
            (context, onClose, onImportCompleted, onNavigateToList) =>
                ImportModal(
                  isOpen: true,
                  onClose: onClose,
                  onImportCompleted: onImportCompleted,
                  onNavigateToList: onNavigateToList,
                  onNavigateToMedia: (mediaId) => openDetailById(mediaId),
                ),
      );
    } else if (viewKey == AppViews.history) {
      return Padding(
        padding: EdgeInsets.all(_pageMargin),
        child: HistoryView(
          key: const ValueKey('history'),
          refreshKey: _mediaRevision,
          onOpenMedia: (mediaId) => openDetailById(mediaId),
        ),
      );
    } else if (viewKey == AppViews.calendar) {
      return CalendarView(
        active: _renderedView == viewKey,
        refreshKey: _mediaRevision,
        key: const ValueKey('calendar'),
        feedScrollController: _controllerFor(viewKey),
        padding: EdgeInsets.all(_pageMargin),
        onOpenMedia: (mediaId) => openDetailById(mediaId),
      );
    } else if (viewKey == AppViews.goals) {
      inner = GoalsView(
        key: const ValueKey('goals'),
        refreshKey: _mediaRevision,
        onOpenMedia: (mediaId) => openDetailById(mediaId),
        onMediaChanged: mediaChanged,
      );
    } else {
      inner = _PlaceholderView(title: _titleForView(viewKey), th: th);
    }

    return SingleChildScrollView(
      key: ValueKey('scroll-$viewKey'),
      controller: _controllerFor(viewKey),
      padding: EdgeInsets.all(_pageMargin),
      child: inner,
    );
  }

  Widget? _buildTransientView(AppView rendered, {required bool canGoBack}) {
    final id = _selectedMediaId;
    // History may reference a category that no longer exists.
    // Keep the detail fallback if the shell cannot reach a valid destination.
    bool hasHistoryBack() {
      if (!canGoBack) return false;
      final navigation = ref.read(navigationHistoryProvider);
      return navigation.history
          .take(navigation.currentIndex)
          .any((entry) => _isValidView(entry.view));
    }

    if (rendered == AppViews.franchise && id != null) {
      return FranchiseGroupDetailView(
        key: ValueKey('franchise-$id'),
        franchiseId: id,
        refreshKey: _mediaRevision,
        initialTab: _detailTabRequest,
        onTabChanged: (tab) => _rememberDetailTab(rendered, id, tab),
        onOpenMember: openDetailById,
        onBack: _closeDetail,
        hasShellBack: hasHistoryBack(),
        onUngrouped: _closeUngroupedFranchise,
        onLibraryChanged: _franchiseChanged,
      );
    }
    if (rendered == AppViews.detail && id != null) {
      return MediaDetailView(
        key: ValueKey('detail-$id'),
        mediaId: id,
        // History entries can retain cover flags from before a preference write.
        initialItem: ref.read(mediaPresentationRevisionProvider) == 0
            ? _selectedMediaItem
            : null,
        refreshKey: _mediaRevision,
        scrollController: _detailScroll,
        onBack: _closeDetail,
        hasShellBack: hasHistoryBack(),
        onUpdate: mediaChanged,
        onDelete: _deleteFromDetail,
        onEdit: (item) => openCreate(item),
        onOpenRelated: openDetail,
        onOpenFranchise: openFranchise,
        onGroupCreated: _openNewFranchise,
        onSearch: openSearch,
        onOpenLists: () => navigate(AppViews.lists),
        initialSubTab:
            SubTab.values
                .where((tab) => tab.wire == _detailTabRequest)
                .firstOrNull ??
            SubTab.overview,
        onTabChanged: (tab) => _rememberDetailTab(rendered, id, tab.wire),
      );
    }
    if (rendered == AppViews.seasons && _selectedMediaId != null) {
      return SingleChildScrollView(
        key: ValueKey('scroll-seasons-$_selectedMediaId'),
        controller: _detailScroll,
        padding: EdgeInsets.all(_pageMargin),
        child: ShowSeasonsView(
          key: ValueKey('seasons-$_selectedMediaId'),
          mediaId: _selectedMediaId!,
          refreshKey: _mediaRevision,
          onBack: _closeDetail,
          onMediaChanged: mediaChanged,
        ),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    ref.listen(apiClientProvider, (_, _) => _warmSearch(serverChanged: true));
    ref.listen(franchiseRevisionProvider, (_, _) {
      ref.read(mediaDetailCacheProvider).clear();
      mediaChanged();
    });
    ref.listen(mediaPresentationRevisionProvider, (_, _) {
      if (!isCurrentServerData) return;
      ref.read(homeCacheProvider).clear();
      ref.read(mediaDetailCacheProvider).clear();
      mediaChanged();
    });
    ref.listen(navigationCategoriesProvider, (_, next) {
      if (!isCurrentServerData) return;
      _cachedViewKeys.removeWhere((view) => !_isValidView(view));
      if (!_isValidView(_activeView)) {
        navigate(AppViews.home);
      } else {
        setState(() {});
      }
    });
    ref.listen(uiSettingsProvider.select((s) => s.appIcon), (_, icon) {
      unawaited(setAppIcon(icon));
    });
    final rendered = _renderedView;
    final title = _titleForView(_activeView);
    final (canGoBack, canGoForward) = ref.watch(
      navigationHistoryProvider.select((s) => (s.canGoBack, s.canGoForward)),
    );
    final jobsModalOpen = ref.watch(
      jobsClientProvider.select((s) => s.isModalOpen),
    );
    final dropPrompt = ref.watch(dropPromptStateProvider);
    final confirmOpen = ref.watch(
      confirmDialogProvider.select((s) => s.current != null),
    );

    final Widget? transientView = _buildTransientView(
      rendered,
      canGoBack: canGoBack,
    );
    final int activeIndex = _cachedViewKeys.indexOf(_cachedKey(rendered));
    final Widget mainContent = Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: transientView != null,
          child: IndexedStack(
            index: activeIndex >= 0 ? activeIndex : 0,
            children: [
              for (var i = 0; i < _cachedViewKeys.length; i++)
                TickerMode(
                  key: ValueKey(_cachedViewKeys[i]),
                  enabled:
                      transientView == null &&
                      (activeIndex >= 0 ? activeIndex : 0) == i,
                  child: RepaintBoundary(
                    child: _buildCachedSection(_cachedViewKeys[i], th),
                  ),
                ),
            ],
          ),
        ),
        ?transientView,
      ],
    );

    final shell = Material(
      color: Colors.transparent,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_hasBlockingModalOpen() ||
                ref.read(contextMenuStoreProvider).isOpen) {
              goBack();
            } else if (_isTransientView(_activeView)) {
              _closeDetail();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _handlePointerDown,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapUp: (details) =>
                        _showAppContextMenu(details.globalPosition),
                    child: AppShell(
                      key: _appShellKey,
                      onListsChanged: mediaChanged,
                      sidebar: Sidebar(
                        activeView: _activeView,
                        onNavigate: navigate,
                        onCreate: () => _openSearch(null, external: true),
                      ),
                      header: Header(
                        title: title,
                        onBack: canGoBack ? goBack : null,
                        onForward: canGoForward ? goForward : null,
                        onSearch: () => openSearch(),
                        onExitClick: () =>
                            unawaited(handleExitClick(forcePrompt: true)),
                      ),
                      body: PageModalHost(key: _pageModals, child: mainContent),
                    ),
                  ),
                ),
                if (_storageCheckFailed)
                  StorageCheckNotice(
                    onRetry: _checkFirstRunStorage,
                    onDismiss: () =>
                        setState(() => _storageCheckFailed = false),
                  ),
                if (jobsModalOpen)
                  BackgroundJobsModal(onMediaChanged: mediaChanged),
                if (_isExitModalOpen)
                  CloseAppModal(
                    forcePrompt: _exitModalForcePrompt,
                    onClose: () => setState(() {
                      _isExitModalOpen = false;
                      _exitModalForcePrompt = false;
                    }),
                    closeWindow: () => platformService.closeWindow(),
                    showToast: ({required title, required description}) {
                      showToast(
                        ref,
                        ToastOptions(title: title, description: description),
                      );
                    },
                    appExit: _appExit,
                    beforeExit: _flushBeforeExit,
                  ),
                if (_isCreateOpen)
                  CreateModal(
                    workspaceKey: _editorKey,
                    isOpen: _isCreateOpen,
                    editingItem: _editingItem,
                    onClose: () => setState(() {
                      _isCreateOpen = false;
                      _editingItem = null;
                    }),
                    onCreated: (item) {
                      setState(() {
                        _isCreateOpen = false;
                        _editingItem = null;
                      });
                      mediaChanged();
                    },
                  ),
                if (_isSearchOpen)
                  SearchModal(
                    key: _searchModalKey,
                    isOpen: _isSearchOpen,
                    initialType: _initialSearchType,
                    initialQuery: _initialSearchQuery,
                    initialSource: _initialSearchSource,
                    byCreator: _initialSearchByCreator,
                    initialExternal: _initialExternalSearch,
                    onOpenLibraryItem: openDetail,
                    appSections: _searchSections(ref.read(tProvider)),
                    onOpenSection: (view) {
                      setState(() => _isSearchOpen = false);
                      navigate(view);
                    },
                    onOpenSettings: (tab) {
                      setState(() => _isSearchOpen = false);
                      openSettings(tab);
                    },
                    onCreateManually: () {
                      setState(() => _isSearchOpen = false);
                      openCreate();
                    },
                    onSearchCommandSettings: _openSearchCommandSettings,
                    onClose: () => setState(() => _isSearchOpen = false),
                    onMediaAdded: (_) => mediaChanged(),
                    onNavigateToMedia: (id) {
                      setState(() => _isSearchOpen = false);
                      openDetailById(id);
                    },
                  ),
                if (_isStaleBacklogOpen)
                  StaleBacklogModal(
                    isOpen: _isStaleBacklogOpen,
                    onClose: () => setState(() => _isStaleBacklogOpen = false),
                    onMediaChanged: mediaChanged,
                  ),
                if (dropPrompt != null) DropReasonModal(key: _dropReasonKey),
                if (_firstRunSettings case final settings?)
                  FirstRunStorageModal(
                    initialSettings: settings,
                    onSaved: () => setState(() => _firstRunSettings = null),
                  ),
                TsundokuOverlayModal(
                  isOpen: confirmOpen,
                  modal: const ConfirmModal(),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Navigator dialogs own their routes. On the home route the system
    // should take over only when there is no shell layer or history left.
    final handlesBack =
        _hasLocalModal ||
        confirmOpen ||
        dropPrompt != null ||
        jobsModalOpen ||
        _isTransientView(_activeView) ||
        canGoBack ||
        (_activeView == AppViews.settings &&
            ref.watch(
              visualPreviewProvider.select((value) => value != null),
            )) ||
        ref.watch(contextMenuStoreProvider.select((s) => s.isOpen)) ||
        ref.watch(lightboxProvider.select((s) => s.isOpen)) ||
        ref.watch(activeListPickerMediaIdProvider) != null;
    return PopScope<Object?>(
      canPop: !handlesBack,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !isCurrentServerData) return;
        if (!handlesBack && _pageModals.currentState?.hasOpenModal != true) {
          return;
        }
        if (!goBack() && _isTransientView(_activeView)) {
          // A direct link can open a detail without a previous entry.
          _replaceInitialView(AppViews.home);
        }
      },
      child: shell,
    );
  }
}

/// Fallback view for routes without a dedicated screen.
class _PlaceholderView extends ConsumerWidget {
  final String title;
  final TsundokuTheme th;

  const _PlaceholderView({required this.title, required this.th});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(32),
      alignment: Alignment.topCenter,
      child: Column(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.625,
              color: th.textPrimary,
            ),
          ),
          const SizedBox(height: 24),
          Icon(LucideIcons.construction, size: 32, color: th.textMuted),
        ],
      ),
    );
  }
}
