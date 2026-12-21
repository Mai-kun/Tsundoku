/// Tsundoku (MediaTracker) — Flutter UI entry point.
///
/// Mounts the app and forwards Flutter errors to `/api/logs/client`.
///
/// The NativeAOT server launches the UI with `--url` or runs with `--no-ui`.
/// A standalone UI launch checks saved profiles, `server-instance.json`, and
/// `127.0.0.1:5000` before showing [ServerConnectView]. The UI never starts a
/// server. Widgets and providers use the platform facade for I/O.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:slang_flutter/slang_flutter.dart' show ExtAppLocale;

import 'app/app.dart';
import 'shared/api/api.dart';
import 'shared/api/server_connections.dart';
import 'shared/i18n/index.dart' as app_i18n;
import 'shared/platform/dev_tools.dart';
import 'shared/platform/platform.dart';
import 'shared/theme/appearance.dart';
import 'shared/ui/tsundoku_image.dart';
import 'shared/ui/tsundoku_scroll.dart';
import 'shared/utils/app_version.dart';
import 'shared/utils/settings_jsonc_file.dart';
import 'shared/utils/ui_settings.dart';
import 'views/server_connect_view.dart';

export 'app/app.dart' show TsundokuApp;
export 'shared/platform/dev_tools.dart' show buildDebugAgentationOverlay;

/// Returns the explicit `--url` argument, if supplied.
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

/// Resolves the API URL from arguments or the environment, with a desktop fallback.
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
  final initialVersion = await resolveInitialAppVersion();
  final initialLocale =
      prefs.getString(app_i18n.storageKey) == app_i18n.Locale.en.wire
      ? app_i18n.Locale.en
      : app_i18n.Locale.ru;
  await app_i18n.LocaleSettings.setLocale(initialLocale.appLocale);

  // Restore window geometry from the local settings mirror. initWindow clamps
  // the saved position and size to the available displays.
  final bootGeometry = await readBootWindowGeometry();

  FlutterError.onError = (details) {
    if (kDebugMode) FlutterError.presentError(details);
    _sendClientLog('framework_error');
  };
  PlatformDispatcher.instance.onError = (_, _) {
    _sendClientLog('platform_error');
    return !kDebugMode;
  };

  await platformService.initWindow(initialGeometry: bootGeometry);

  runApp(
    ProviderScope(
      overrides: [
        apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(initialUrl)),
        appVersionProvider.overrideWith(
          () => AppVersionController(initialVersion),
        ),
        uiSettingsProvider.overrideWith(() => UiSettingsController(prefs)),
        app_i18n.i18nProvider.overrideWith(
          () => app_i18n.I18nController(initialLocale),
        ),
      ],
      child: TsundokuRoot(
        cliUrl: cliUrl,
        initialBaseUrl: initialUrl,
        debugOverlayBuilder: buildDebugAgentationOverlay(),
      ),
    ),
  );
}

/// Reads the local window settings, falling back to a centered 1440 × 900 window.
Future<WindowGeometry?> readBootWindowGeometry() async {
  try {
    final raw = await createSettingsJsoncFileStore().read();
    if (raw == null) return null;
    final parsed = parseJsonc(raw);
    if (parsed is! Map<String, dynamic>) return null;
    final window = parsed['window'];
    if (window is! Map<String, dynamic>) return null;
    // Let the platform center the window when there is no saved geometry.
    if (window['width'] == null && window['x'] == null) return null;
    return WindowGeometry.fromJson(window);
  } catch (_) {
    return null;
  }
}

void _sendClientLog(String category) {
  final api = AppClientLogHook.api;
  if (api == null) return;
  unawaited(api.sendClientLog(category));
}

/// The app attaches its live API client to send client logs.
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

/// Loads connection profiles and selects [ServerConnectView] or [TsundokuApp].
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

    if (connState.isInitialized && !connState.needsServerSelection) {
      return TsundokuApp(debugOverlayBuilder: widget.debugOverlayBuilder);
    }

    final themes = ref.watch(appThemesProvider);
    return MaterialApp(
      locale: ref.watch(app_i18n.i18nProvider).appLocale.flutterLocale,
      supportedLocales: app_i18n.AppLocaleUtils.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      title: 'Tsundoku',
      debugShowCheckedModeBanner: false,
      theme: themes.light,
      darkTheme: themes.dark,
      themeMode: themes.mode,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => withMotionPreference(
        context,
        themes.reduced,
        widget.debugOverlayBuilder?.call(context, child) ??
            child ??
            const SizedBox.shrink(),
      ),
      home: connState.isInitialized
          ? const ServerConnectView()
          : const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}
