/// 1:1 port of `mediatracker-ui/src/app/App.svelte`.
///
/// Роутер приложения (AppView-стейт вместо window.history — решение #10):
/// home + категории (портированы) рендерят живые вью; stats/lists/history/
/// calendar/goals/settings/detail/seasons (Фазы 4/5) — заглушки-вью с
/// заголовком (решение #42). Модалки Search/Create/BackgroundJobs/
/// StaleBacklog/FirstRun — Фаза 4/5: триггеры запоминают состояние, рендер
/// появится при портировании (openSearch/openCreate — no-op-хуки).
///
/// Жизненный цикл: loadNavigationCategories + восстановление lastView,
/// offline init, jobsClient.onJobSettled → mediaRevision, глобальные
/// хоткеи (Ctrl+K/Esc), desktop context-menu (random-pick → сигнал-шина).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart' hide ContextMenuController;

import '../features/create-media/create_modal.dart';
import '../features/drop-reason/drop_reason_modal.dart';
import '../features/drop-reason/drop_reason_prompt.dart';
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
import '../shared/platform/platform.dart';
import '../shared/platform/app_icon.dart';
import '../shared/theme/tsundoku_theme.dart' show buildTsundokuTheme;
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
import '../shared/ui/tsundoku_image.dart';
import '../shared/ui/tsundoku_scroll.dart';
import '../shared/ui/toast.dart';
import '../shared/utils/app_exit.dart';
import '../shared/utils/progress_debounce.dart';
import '../shared/utils/ui_settings.dart';
import '../views/calendar_view.dart';
import '../views/category_model.dart';
import '../views/category_view.dart';
import '../views/goals_view.dart';
import '../views/history_view.dart';
import '../views/home_view.dart';
import '../views/lists_view.dart';
import '../views/media_detail_view.dart';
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

/// Вью, которые уже портированы (все вью приложения).
bool isPortedView(AppView view) => true;

/// Приложение: MaterialApp + роутер + каркас + глобальные оверлеи.
/// ProviderScope создаётся внутри (main.dart оборачивает внешним — вложенные
/// scope поддерживаются Riverpod'ом), поэтому `const TsundokuApp()` работает
/// и в тестах.
class TsundokuApp extends StatelessWidget {
  /// Тестовые overrides внутреннего ProviderScope (стаб-адаптер dio и т.п.).
  final List<dynamic>? providerOverrides;

  /// Опциональный debug-only `MaterialApp.builder` (например, Flutter Agentation).
  /// В тестах и release-сборке равен `null`.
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
        child: MaterialApp(
          title: 'Tsundoku',
          debugShowCheckedModeBanner: false,
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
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
              child: built,
            );
          },
          home: Consumer(
            builder: (context, ref, _) {
              final epoch = ref.watch(serverSessionEpochProvider);
              return _AppRouter(key: ValueKey('app-router-$epoch'));
            },
          ),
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

class _AppRouterState extends ConsumerState<_AppRouter> {
  AppView _activeView = AppViews.home;
  AppView _renderedView = AppViews.home;
  String? _selectedMediaId; // MediaDetailView — Фаза 4
  MediaItem? _selectedMediaItem;
  String? _selectedListId;
  AppView _previousView = AppViews.home;
  int _mediaRevision = 0;
  bool _isExitModalOpen = false; // CloseAppModal ✓
  bool _exitModalForcePrompt = false;
  VoidCallback? _removeWindowCloseListener;
  VoidCallback? _removeWindowGeometryListener;
  Timer? _geometrySaveTimer;
  WindowGeometry? _lastAppliedGeometry;
  bool _firstRunSetupRequired = false; // FirstRunStorageModal ✓
  final Map<String, SmoothScrollController> _viewScrollControllers =
      <String, SmoothScrollController>{};
  final SmoothScrollController _detailScroll = createTsundokuScrollController();
  final List<String> _cachedViewKeys = <String>[AppViews.home];
  VoidCallback? _removeJobSettledListener;
  String? _selectedText;
  bool _userNavigated = false;
  Map<String, String> get _routeParameters =>
      kIsWeb ? Uri.base.queryParameters : const {};
  AppExit get _appExit => AppExit(ref.read(apiClientProvider));
  bool get _hasLocalServer => ref.read(serverConnectionsProvider).isLocalServer;
  late final ContextMenuController _contextMenuController;

  bool _isCreateOpen = false; // CreateModal ✓
  MediaItem? _editingItem;
  bool _isSearchOpen = false; // SearchModal ✓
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
    // Провайдер-модификации (offline init) — после монтирования.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(offlineModeProvider.notifier).init();
    });
    // appExit: биндинги окна/тостов.
    unawaited(platformService.setPreventClose(true));
    _removeWindowCloseListener = platformService.addWindowCloseListener(() {
      unawaited(handleExitClick(forcePrompt: false));
    });
    // Геометрия окна: восстановление из settings.window + сохранение
    // resize/move/maximize с дебаунсом 400 мс (settings.jsonc + сервер).
    _removeWindowGeometryListener =
        platformService.addWindowGeometryListener(_scheduleGeometrySave);
    // Конфиг вынесенных категорий до первого рендера роутинга + восстановление
    // последнего вынесенного view (readRoute откатил его на home).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_restoreStartupView());
      unawaited(setAppIcon(ref.read(uiSettingsProvider).appIcon));
      final jobs = ref.read(jobsClientProvider.notifier);
      final removeListener = jobs.onJobSettled((job) {
        if (!mounted) return;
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
      // FirstRun storage wizard (Фаза 5): флаг готовности.
      ref
          .read(apiClientProvider)
          .getStorageSettings()
          .then((settings) {
        if (!mounted) return;
        setState(() => _firstRunSetupRequired =
            !kDebugMode && !settings.isDevSandbox && settings.isFirstRunSetupRequired);
      }).catchError((Object _) {});
    });
  }

  Future<void> _restoreStartupView() async {
    await Future.wait([
      ref.read(uiSettingsProvider.notifier).loadPersisted(),
      ref
          .read(navigationCategoriesProvider.notifier)
          .loadNavigationCategories(),
    ]);
    if (!mounted) return;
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

  @override
  void dispose() {
    _removeJobSettledListener?.call();
    _contextMenuController.setAppMenuItemsBuilder(null);
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _removeWindowCloseListener?.call();
    _removeWindowCloseListener = null;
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
  // Геометрия окна ↔ settings.window.
  // ------------------------------------------------------------------

  /// Восстановление сохранённой геометрии после загрузки настроек: если
  /// пользователь двигал/ресайзил окно — применяем (кламп уже сделан в
  /// initWindow; здесь повторяем на случай появления зеркала позже).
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
    } catch (_) {
      // Окно остаётся с геометрией по умолчанию.
    }
  }

  /// Дебаунс 400 мс: пачка resize/move-событий превращается в одну запись.
  void _scheduleGeometrySave() {
    _geometrySaveTimer?.cancel();
    _geometrySaveTimer = Timer(const Duration(milliseconds: 400), () async {
      final geometry = await platformService.getWindowGeometry();
      if (!mounted || geometry == null) return;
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
      view == AppViews.detail || view == AppViews.seasons;

  // ------------------------------------------------------------------
  // Роутинг.
  // ------------------------------------------------------------------

  bool _isCategory(AppView view) => _categories.contains(view);

  bool _isValidView(AppView view) =>
      AppViews.builtin.contains(view) || _isCategory(view);

  /// Single entry point for changing views.
  void switchView(AppView view) {
    if (!_isTransientView(view) && !_cachedViewKeys.contains(view)) {
      _cachedViewKeys.add(view);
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
    if (target.view == AppViews.detail || target.view == AppViews.seasons) {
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

  void navigate(AppView view, {String? listId}) {
    if (!_isValidView(view)) return;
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
    _userNavigated = true;
    if (_activeView != AppViews.detail) {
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
    _userNavigated = true;
    if (_activeView != AppViews.detail) {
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

  void mediaChanged() {
    if (!mounted) return;
    setState(() => _mediaRevision += 1);
  }

  bool _hasBlockingModalOpen() {
    final rootNav = Navigator.maybeOf(context, rootNavigator: true);
    return (rootNav != null && rootNav.canPop()) ||
        ref.read(lightboxProvider).isOpen ||
        ref.read(confirmDialogProvider).current != null ||
        ref.read(activeListPickerMediaIdProvider) != null ||
        ref.read(dropPromptStateProvider) != null ||
        _firstRunSetupRequired ||
        _isSearchOpen ||
        _isCreateOpen ||
        _isStaleBacklogOpen ||
        ref.read(jobsClientProvider).isModalOpen ||
        _isExitModalOpen;
  }

  /// Навигация «Назад»: сначала закрывает верхние модальные окна/диалоги,
  /// иначе шагает назад по двунаправленной истории.
  bool goBack({bool closeModals = true}) {
    if (!mounted) return false;
    if (closeModals) {
      if (ref.read(contextMenuStoreProvider).isOpen) {
        _contextMenuController.close();
        return true;
      }
      if (ref.read(lightboxProvider).isOpen) {
        ref.read(lightboxProvider.notifier).closeLightbox();
        return true;
      }
      final rootNav = Navigator.maybeOf(context, rootNavigator: true);
      if (rootNav != null && rootNav.canPop()) {
        unawaited(rootNav.maybePop());
        return true;
      }
      if (_firstRunSetupRequired) return true;
      if (ref.read(confirmDialogProvider).current != null) {
        ref
            .read(confirmDialogProvider.notifier)
            .settle(false, ConfirmRemember.none);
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
        setState(() {
          _isCreateOpen = false;
          _editingItem = null;
        });
        return true;
      }
      if (_isStaleBacklogOpen) {
        setState(() => _isStaleBacklogOpen = false);
        return true;
      }
      if (ref.read(jobsClientProvider).isModalOpen) {
        ref.read(jobsClientProvider.notifier).closeModal();
        return true;
      }
      if (_isExitModalOpen) {
        setState(() {
          _isExitModalOpen = false;
          _exitModalForcePrompt = false;
        });
        return true;
      }
      if (ref.read(activeListPickerMediaIdProvider) != null) {
        closeListPicker(ref);
        return true;
      }
      if (ref.read(dropPromptStateProvider) != null) return true;
    }

    final history = ref.read(navigationHistoryProvider.notifier);
    for (var prev = history.goBack(); prev != null; prev = history.goBack()) {
      if (_isValidView(prev.view)) {
        _applyNavigationState(prev);
        return true;
      }
    }
    return false;
  }

  /// Навигация «Вперёд» по двунаправленной истории.
  bool goForward() {
    if (!mounted || _hasBlockingModalOpen()) return false;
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

  /// closeDetail (App.svelte): шаг назад по истории с фолбэком на previousView.
  void _closeDetail() {
    if (!goBack(closeModals: false)) {
      navigate(_isValidView(_previousView) ? _previousView : AppViews.home);
    }
  }

  /// deleteFromDetail (App.svelte): удалить тайтл и рефрешнуть грид.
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
  // Модалки Фаз 4/5 (см. решение #42).
  // ------------------------------------------------------------------

  void openCreate([MediaItem? item]) {
    setState(() {
      _editingItem = item;
      _isCreateOpen = true;
    });
  }

  void openSearch([Object? context]) {
    setState(() {
      if (context is String) {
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

  void openSettings([String tab = 'appearance']) {
    setState(() => _settingsTabRequest = tab);
    navigate('settings');
  }

  // ------------------------------------------------------------------
  // Exit flow.
  // ------------------------------------------------------------------

  Future<void> handleExitClick({bool forcePrompt = false}) async {
    if (!_hasLocalServer) {
      await flushPendingProgressWrites();
      if (!mounted) return;
      if (kIsWeb) {
        ref.read(serverConnectionsProvider.notifier).openServerSelector();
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
    await flushPendingProgressWrites();
    if (!mounted) return;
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
        showToast(
          ref,
          ToastOptions(title: title, description: description),
        );
      },
    );
  }

  // ------------------------------------------------------------------
  // Хоткеи + контекст-меню.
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
    if (!mounted || event is! KeyDownEvent) return false;

    final isControlOrMeta = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    // PhysicalKeyboardKey.keyK гарантирует срабатывание и в русской раскладке (Ctrl+Л).
    final isKeyK = event.physicalKey == PhysicalKeyboardKey.keyK ||
        event.logicalKey == LogicalKeyboardKey.keyK;

    if (isControlOrMeta && isKeyK) {
      if (!_isSearchOpen && _hasBlockingModalOpen()) return false;
      if (_isSearchOpen) {
        setState(() => _isSearchOpen = false);
      } else if (_activeView == AppViews.settings &&
          _settingsViewKey.currentState != null) {
        _settingsViewKey.currentState!.focusSearch();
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

    final isAltOnly = HardwareKeyboard.instance.isAltPressed &&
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
          action: () {
            navigate(AppViews.home);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) homeSearchSignal.value = selected;
            });
          },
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
        action: () =>
            ref.read(jobsClientProvider.notifier).openModal(),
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
    return _selectedText?.trim() ?? '';
  }

  void _showAppContextMenu(Offset position) {
    openAppContextMenu(ref, position);
  }

  // ------------------------------------------------------------------
  // Заголовки вью.
  // ------------------------------------------------------------------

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
      case 'settings':
        return t.navigation.settings;
      default:
        // Вынесенная категория — Label из конфигурации; базовые — из i18n.
        return ref
                .read(navigationCategoriesProvider.notifier)
                .promotedCategoryById(view)
                ?.label ??
            (t['navigation.$view'] as String?) ??
            t.views.homeTitle;
    }
  }

  Widget _buildCachedSection(String viewKey, TsundokuTheme th) {
    if (viewKey == AppViews.home) {
      return CustomScrollView(
        key: const ValueKey('scroll-home'),
        controller: _controllerFor(viewKey),
        scrollCacheExtent: const ScrollCacheExtent.pixels(800),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(24),
            sliver: HomeView(
              key: const ValueKey('home'),
              refreshKey: _mediaRevision,
              onOpen: openDetail,
              onMediaChanged: mediaChanged,
              onOpenStaleBacklog: () =>
                  setState(() => _isStaleBacklogOpen = true),
              active: _renderedView == viewKey,
            ),
          ),
        ],
      );
    }
    if (_isCategory(viewKey)) {
      return CustomScrollView(
        key: ValueKey('scroll-cat-$viewKey'),
        controller: _controllerFor(viewKey),
        scrollCacheExtent: const ScrollCacheExtent.pixels(800),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(24),
            sliver: CategoryView(
              key: ValueKey(viewKey),
              category: viewKey,
              active: _renderedView == viewKey,
              refreshKey: _mediaRevision,
              onOpen: openDetail,
              onMediaChanged: mediaChanged,
              onEdit: (item) => openCreate(item),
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
              ref.read(navigationHistoryProvider.notifier).push(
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
          ref.read(navigationHistoryProvider.notifier).push(
                AppNavigationState(
                  view: AppViews.lists,
                  listId: listId,
                ),
              );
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
        padding: const EdgeInsets.all(24),
        child: HistoryView(
          key: const ValueKey('history'),
          refreshKey: _mediaRevision,
          onOpenMedia: (mediaId) => openDetailById(mediaId),
        ),
      );
    } else if (viewKey == AppViews.calendar) {
      inner = CalendarView(
        key: const ValueKey('calendar'),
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
      padding: const EdgeInsets.all(24),
      child: inner,
    );
  }

  Widget? _buildTransientView(AppView rendered) {
    if (rendered == AppViews.detail && _selectedMediaId != null) {
      return SingleChildScrollView(
        key: ValueKey('scroll-detail-$_selectedMediaId'),
        controller: _detailScroll,
        padding: const EdgeInsets.all(24),
        child: MediaDetailView(
          key: ValueKey('detail-$_selectedMediaId'),
          mediaId: _selectedMediaId!,
          initialItem: _selectedMediaItem,
          refreshKey: _mediaRevision,
          onBack: _closeDetail,
          onUpdate: mediaChanged,
          onDelete: _deleteFromDetail,
          onEdit: (item) => openCreate(item),
          onOpenRelated: openDetail,
          onSearch: openSearch,
          onOpenLists: () => navigate(AppViews.lists),
          initialSubTab: _detailTabRequest == 'episodes'
              ? SubTab.episodes
              : _detailTabRequest == 'gallery'
                  ? SubTab.gallery
                  : _detailTabRequest == 'related'
                      ? SubTab.related
                      : _detailTabRequest == 'recommendations'
                          ? SubTab.recommendations
                          : SubTab.overview,
        ),
      );
    }
    if (rendered == AppViews.seasons && _selectedMediaId != null) {
      return SingleChildScrollView(
        key: ValueKey('scroll-seasons-$_selectedMediaId'),
        controller: _detailScroll,
        padding: const EdgeInsets.all(24),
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
    ref.listen(navigationCategoriesProvider, (_, next) {
      if (!mounted) return;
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
    final jobsModalOpen =
        ref.watch(jobsClientProvider.select((s) => s.isModalOpen));
    final dropPrompt = ref.watch(dropPromptStateProvider);
    final confirmOpen = ref.watch(
      confirmDialogProvider.select((s) => s.current != null),
    );

    final Widget? transientView = _buildTransientView(rendered);
    final int activeIndex = _cachedViewKeys.indexOf(rendered);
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

    return Material(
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
                    child: SelectionArea(
                      onSelectionChanged: (content) =>
                          _selectedText = content?.plainText,
                      contextMenuBuilder: (_, selection) {
                        if ((_selectedText ?? '').isNotEmpty) {
                          final anchor =
                              selection.contextMenuAnchors.primaryAnchor;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (!mounted || !selection.mounted) return;
                            selection.hideToolbar(false);
                            _showAppContextMenu(anchor);
                          });
                        }
                        return const SizedBox.shrink();
                      },
                      child: AppShell(
                        includeGlobalOverlays: false,
                        onListsChanged: mediaChanged,
                        noPadding: rendered == 'settings',
                        sidebar: Sidebar(
                          activeView: _activeView,
                          onNavigate: navigate,
                          onCreate: openCreate,
                        ),
                        header: Header(
                          title: title,
                          onSearch: () => openSearch(),
                          showSearchShortcut: _activeView != AppViews.settings,
                          onExitClick: () =>
                              unawaited(handleExitClick(forcePrompt: true)),
                        ),
                        bodyOverride: mainContent,
                      ),
                    ),
                  ),
                ),
                // Глобальные оверлеи (1-в-1 с хвостом App.svelte):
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
                    beforeExit: flushPendingProgressWrites,
                  ),
                if (_isCreateOpen)
                  CreateModal(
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
                    onClose: () => setState(() => _isSearchOpen = false),
                    onMediaAdded: (media) {
                      mediaChanged();
                    },
                    onNavigateToMedia: (id) {
                      setState(() => _isSearchOpen = false);
                      openDetailById(id);
                    },
                  ),
                if (dropPrompt != null) const DropReasonModal(),
                if (_isStaleBacklogOpen)
                  StaleBacklogModal(
                    isOpen: _isStaleBacklogOpen,
                    onClose: () => setState(() => _isStaleBacklogOpen = false),
                    onMediaChanged: mediaChanged,
                  ),
                if (_firstRunSetupRequired)
                  FirstRunStorageModal(
                    isOpen: _firstRunSetupRequired,
                    onSaved: () =>
                        setState(() => _firstRunSetupRequired = false),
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
  }
}

/// Заглушка вью Фаз 4/5 (решение #42): заголовок + иконка «в разработке».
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
          Icon(
            LucideIcons.construction,
            size: 32,
            color: th.textMuted,
          ),
        ],
      ),
    );
  }
}
