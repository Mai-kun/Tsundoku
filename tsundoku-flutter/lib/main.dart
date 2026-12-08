/// Tsundoku (MediaTracker) — Flutter UI entry point.
///
/// 1:1 port of `mediatracker-ui/src/app/main.ts`: монтирование App + клиентский
/// лог-репортинг (FlutterError.onError → /api/logs/client).
///
/// Ключевые константы архитектуры:
/// - Бэкенд `MediaTracker.Server` (.NET NativeAOT) независим: сам решает,
///   запускать ли UI-бинарь (`--url http://127.0.0.1:{port}`) или работать
///   headless (`--no-ui`). UI сам никогда сервер не поднимает.
/// - При прямом запуске UI проверяет сохранённые профили (`connections.json`),
///   выполняет автопоиск локального сервера (`server-instance.json` и
///   `127.0.0.1:5000`), а если ничего не найдено — показывает [ServerConnectView].
/// - Прямой `import 'dart:io'` в виджетах/провайдерах запрещён.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'shared/api/api.dart';
import 'shared/api/server_connections.dart';
import 'shared/i18n/index.dart' as app_i18n;
import 'shared/platform/dev_tools.dart';
import 'shared/platform/platform.dart';
import 'shared/theme/tsundoku_theme.dart' show buildTsundokuTheme;
import 'shared/theme/tsundoku_tokens.dart';
import 'shared/ui/tsundoku_image.dart';
import 'shared/ui/tsundoku_scroll.dart';
import 'shared/utils/app_version.dart';
import 'shared/utils/settings_jsonc_file.dart';
import 'shared/utils/ui_settings.dart';
import 'views/server_connect_view.dart';

export 'app/app.dart' show TsundokuApp;
export 'shared/platform/dev_tools.dart' show buildDebugAgentationOverlay;

/// Извлекает явный `--url` из CLI-аргументов или возвращает `null`, если не передан.
String? parseCliUrl(List<String> args) {
  for (int i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg.startsWith('--url=')) {
      final val = arg.substring('--url='.length).trim();
      if (val.isNotEmpty) return val;
    } else if (arg == '--url' && i + 1 < args.length) {
      final val = args[i + 1].trim();
      if (val.isNotEmpty) return val;
    }
  }
  return null;
}

/// Извлекает базовый URL API из CLI-аргументов или окружения с desktop fallback.
String parseBaseUrl(List<String> args) {
  final cli = parseCliUrl(args);
  if (cli != null) return cli;

  if (kIsWeb) {
    try {
      final origin = Uri.base.origin;
      if (origin.isNotEmpty && origin != 'null') {
        return origin;
      }
    } catch (_) {}
  }

  return kDefaultLocalServerUrl;
}

Future<void> main(List<String> args) async {
  if (!kDebugMode) {
    SmoothWheelBinding.ensureInitialized(scale: kTsundokuWheelScale);
  } else {
    ensureAppBindingInitialized();
  }
  configureTsundokuImageCache();

  final cliUrl = parseCliUrl(args);
  final initialUrl = parseBaseUrl(args);
  final prefs = await SharedPreferences.getInstance();
  final initialVersion = resolveInitialAppVersion(prefs);
  final initialLocale =
      prefs.getString(app_i18n.storageKey) == app_i18n.Locale.en.wire
          ? app_i18n.Locale.en
          : app_i18n.Locale.ru;
  await app_i18n.LocaleSettings.setLocale(initialLocale.appLocale);

  // Восстановление геометрии окна из локального settings.jsonc (офлайн-зеркало
  // единых настроек): размер/позиция клампятся под мониторы в initWindow.
  final bootGeometry = await readBootWindowGeometry();

  FlutterError.onError = (details) {
    if (kDebugMode) FlutterError.presentError(details);
    _sendClientLog(
      details.exceptionAsString(),
      details.stack?.toString(),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _sendClientLog(error.toString(), stack.toString());
    return false;
  };

  await platformService.initWindow(initialGeometry: bootGeometry);

  runApp(ProviderScope(
    overrides: [
      apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(initialUrl)),
      appVersionProvider
          .overrideWith(() => AppVersionController(initialVersion, prefs)),
      uiSettingsProvider.overrideWith(() => UiSettingsController(prefs)),
      app_i18n.i18nProvider
          .overrideWith(() => app_i18n.I18nController(initialLocale)),
    ],
    child: TsundokuRoot(
      cliUrl: cliUrl,
      initialBaseUrl: initialUrl,
      debugOverlayBuilder: buildDebugAgentationOverlay(),
    ),
  ));
}

/// Читает settings.window из локального settings.jsonc (если файл есть).
/// Сбой чтения/разбора — дефолт (1440×900 по центру).
Future<WindowGeometry?> readBootWindowGeometry() async {
  try {
    final raw = await createSettingsJsoncFileStore().read();
    if (raw == null) return null;
    final parsed = parseJsonc(raw);
    if (parsed is! Map<String, dynamic>) return null;
    final window = parsed['window'];
    if (window is! Map<String, dynamic>) return null;
    // Нет ни размера, ни позиции — дефолтный показ (центр).
    if (window['width'] == null && window['x'] == null) return null;
    return WindowGeometry.fromJson(window);
  } catch (_) {
    return null;
  }
}

void _sendClientLog(String message, String? stack) {
  final api = AppClientLogHook.api;
  if (api == null) return;
  unawaited(api.sendClientLog(message, stack));
}

/// Хук: App прикрепляет живой TsundokuApi для клиентских логов.
class AppClientLogHook {
  AppClientLogHook._();

  static TsundokuApi? api;
}

class TsundokuRoot extends StatelessWidget {
  final String? cliUrl;
  final String initialBaseUrl;
  final TransitionBuilder? debugOverlayBuilder;

  const TsundokuRoot({
    super.key,
    this.cliUrl,
    this.initialBaseUrl = kDefaultLocalServerUrl,
    this.debugOverlayBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return _ApiBootstrap(
      cliUrl: cliUrl,
      initialBaseUrl: initialBaseUrl,
      debugOverlayBuilder: debugOverlayBuilder,
    );
  }
}

/// Инициализирует профили подключений при старте и выбирает: [ServerConnectView]
/// или основное приложение [TsundokuApp].
class _ApiBootstrap extends ConsumerStatefulWidget {
  final String? cliUrl;
  final String initialBaseUrl;
  final TransitionBuilder? debugOverlayBuilder;

  const _ApiBootstrap({
    required this.cliUrl,
    required this.initialBaseUrl,
    required this.debugOverlayBuilder,
  });

  @override
  ConsumerState<_ApiBootstrap> createState() => _ApiBootstrapState();
}

class _ApiBootstrapState extends ConsumerState<_ApiBootstrap> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (widget.cliUrl != null) {
        ref.read(apiBaseUrlProvider.notifier).set(widget.cliUrl!);
      }
      AppClientLogHook.api = ref.read(apiClientProvider);
      await ref
          .read(serverConnectionsProvider.notifier)
          .resolveStartup(
            cliUrl: widget.cliUrl,
            webOrigin: kIsWeb ? widget.initialBaseUrl : null,
          );
      if (mounted) {
        AppClientLogHook.api = ref.read(apiClientProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TsundokuApi>(apiClientProvider, (_, next) {
      AppClientLogHook.api = next;
    });

    final connState = ref.watch(serverConnectionsProvider);

    if (!connState.isInitialized) {
      return MaterialApp(
        title: 'Tsundoku',
        debugShowCheckedModeBanner: false,
        theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
        builder: widget.debugOverlayBuilder,
        home: const Scaffold(
          backgroundColor: Color(0xFF0D0F14),
          body: Center(
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    if (connState.needsServerSelection) {
      return MaterialApp(
        title: 'Tsundoku',
        debugShowCheckedModeBanner: false,
        theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
        builder: widget.debugOverlayBuilder,
        home: const ServerConnectView(),
      );
    }

    return TsundokuApp(
      debugOverlayBuilder: widget.debugOverlayBuilder,
    );
  }
}
