import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/ui_settings.dart';
import 'system_accent.dart';
import 'tsundoku_theme.dart';
import 'tsundoku_tokens.dart';
import 'visual_preferences.dart';

export 'system_accent.dart' show systemAccentProvider;

/// Transient picker state is never serialized. A stale page may only release
/// the draft it published, never the draft of a subsequently opened page.
class VisualPreview extends Notifier<VisualPreferences?> {
  VoidCallback? _discard;
  VoidCallback? get discard => _discard;

  @override
  VisualPreferences? build() => null;

  void preview(VisualPreferences? value, {VoidCallback? onDiscard}) {
    _discard = onDiscard;
    state = value;
  }

  void release(VisualPreferences draft) {
    if (ref.mounted && identical(state, draft)) preview(null);
  }
}

final visualPreviewProvider =
    NotifierProvider<VisualPreview, VisualPreferences?>(VisualPreview.new);

class _AccessibilityObserver with WidgetsBindingObserver {
  _AccessibilityObserver(this.onChange);
  final VoidCallback onChange;
  @override
  void didChangeAccessibilityFeatures() => onChange();
}

final _reduceMotionProvider = Provider<bool>((ref) {
  final binding = WidgetsBinding.instance;
  final observer = _AccessibilityObserver(ref.invalidateSelf);
  binding.addObserver(observer);
  ref.onDispose(() => binding.removeObserver(observer));
  return binding.platformDispatcher.accessibilityFeatures.disableAnimations;
});

/// Both roots share a resolved pair. A platform brightness change only
/// switches which member Flutter uses, without rewriting stored intent.
final appThemesProvider = Provider((ref) {
  final VisualPreferences intent =
      ref.watch(visualPreviewProvider) ??
      ref.watch<VisualPreferences>(
        uiSettingsProvider.select<VisualPreferences>(
          (s) => s.visualPreferences,
        ),
      );
  final system = intent.accentSource == AccentSource.system
      ? ref.watch(systemAccentProvider)
      : null;
  final effective = ref.watch(_reduceMotionProvider)
      ? intent.copyWith(motion: MotionPreference.reduced)
      : intent;
  ThemeData resolve(Brightness brightness) => buildTsundokuTheme(
    tokens: TsundokuTheme.resolve(effective, brightness, systemAccent: system),
  );
  return (
    light: resolve(Brightness.light),
    dark: resolve(Brightness.dark),
    mode: intent.brightness,
    reduced: effective.motion == MotionPreference.reduced,
  );
});

Widget withMotionPreference(BuildContext context, bool reduced, Widget child) {
  final media = MediaQuery.of(context);
  return MediaQuery(
    data: media.copyWith(disableAnimations: media.disableAnimations || reduced),
    child: child,
  );
}
