/// Handles app exit through platform callbacks. If the platform refuses to
/// close, the app displays a stopped screen after 400 milliseconds.
library;

import 'dart:async';

import '../i18n/index.dart';
import '../api/api.dart';

/// Localized copy for the stopped screen shown when the window stays open.
class StoppedScreenText {
  final String title;
  final String description;
  const StoppedScreenText({required this.title, required this.description});
}

class AppExit {
  final TsundokuApi api;

  AppExit(this.api);

  /* window.close() only works for windows the browser lets script close.
     When it refuses (Zen/Firefox tab opened by the user), show a stopped
     screen instead. */
  Future<void> exitApp({
    required Future<void> Function() closeWindow,
    required void Function(StoppedScreenText text) showStoppedScreen,

    /// Show the stopped screen after 400 milliseconds only if the window did
    /// not close.
    bool Function()? isWindowClosed,
    Locale locale = Locale.ru,
    bool shutdownServer = true,
  }) async {
    if (shutdownServer) {
      try {
        await api.shutdownApp();
      } catch (_) {
        // The server may already be down; still close the window.
      }
    }
    await closeWindow();
    if (!shutdownServer) return;
    Timer(const Duration(milliseconds: 400), () {
      final closed = isWindowClosed?.call() ?? false;
      if (!closed) {
        final dict = translationsFor(locale);
        showStoppedScreen(
          StoppedScreenText(
            title: dict.closeAppModal.stoppedTitle,
            description: dict.closeAppModal.stoppedDescription,
          ),
        );
      }
    });
  }

  void closeToTray({
    required Future<void> Function() closeWindow,
    required void Function({required String title, required String description})
    showToast,
    bool Function()? isWindowClosed,
    Locale locale = Locale.ru,
  }) {
    closeWindow();
    Timer(const Duration(milliseconds: 400), () {
      final closed = isWindowClosed?.call() ?? false;
      if (!closed) {
        final dict = translationsFor(locale);
        showToast(
          title: dict.closeAppModal.backgroundToast,
          description: dict.toast.descActionDone,
        );
      }
    });
  }
}
