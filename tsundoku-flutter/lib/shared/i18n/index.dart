/// Loads Slang translations through Riverpod. The selected language is stored
/// under tsundoku_lang and defaults to Russian.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'generated/strings.g.dart';

export 'generated/strings.g.dart'
    show
        AppLocale,
        AppLocaleUtils,
        LocaleSettings,
        LocaleSettingsExt,
        TranslationProvider,
        Translations,
        t;

/// `type Locale = "ru" | "en"`.
enum Locale {
  ru('ru'),
  en('en');

  final String wire;
  const Locale(this.wire);

  AppLocale get appLocale => this == Locale.ru ? AppLocale.ru : AppLocale.en;

  static Locale fromAppLocale(AppLocale locale) =>
      locale == AppLocale.en ? Locale.en : Locale.ru;

  static Locale? tryFromWire(String wire) {
    for (final l in values) {
      if (l.wire == wire) return l;
    }
    return null;
  }
}

/// `export const locales: readonly Locale[] = ["ru", "en"];`
const List<Locale> locales = <Locale>[Locale.ru, Locale.en];

/// Preference key for the saved language.
const String storageKey = 'tsundoku_lang';

/// Loads and returns the generated translations for the requested locale.
Translations translationsFor(Locale locale) {
  final target = locale.appLocale;
  if (!LocaleSettings.instance.isLocaleLoaded(target)) {
    LocaleSettings.instance.loadLocaleSync(target);
  }
  return target.translations;
}

extension TranslationsLocaleExt on Translations {
  Locale get locale => Locale.fromAppLocale($meta.locale);
}

/// Formats a file size with localized units.
String formatLocalizedFileSize(Translations t, num bytes) {
  if (bytes < 1024) {
    return t.detail.filesSizeBytes(bytes: bytes);
  }
  if (bytes < 1024 * 1024) {
    return t.detail.filesSizeKb(size: (bytes / 1024).toStringAsFixed(1));
  }
  return t.detail
      .filesSizeMb(size: (bytes / (1024 * 1024)).toStringAsFixed(1));
}

/// Reads a string list from Slang's flat map by prefix, such as a persona's
/// traits.
List<String> flatStringList(Translations t, String path) {
  final out = <String>[];
  for (var i = 0;; i++) {
    final entry = t['$path.$i'];
    if (entry is! String) break;
    out.add(entry);
  }
  return out;
}

/// Keeps Riverpod and Slang in sync when the language changes.
class I18nController extends Notifier<Locale> {
  final Locale _initialLocale;

  I18nController([this._initialLocale = Locale.ru]);

  @override
  Locale build() => _initialLocale;

  /// Restore English when explicitly saved. Otherwise, use Russian.
  Future<void> loadStored() async {
    final prefs = await SharedPreferences.getInstance();
    final next = prefs.getString(storageKey) == Locale.en.wire
        ? Locale.en
        : Locale.ru;
    await LocaleSettings.setLocale(next.appLocale);
    state = next;
  }

  /// Load the translation and persist the new locale.
  Future<void> setLocale(Locale locale) async {
    await LocaleSettings.setLocale(locale.appLocale);
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, locale.wire);
  }
}

/// `export const i18n = new I18nService();`
final i18nProvider =
    NotifierProvider<I18nController, Locale>(I18nController.new);

/// Rebuilds consumers when the selected language changes.
final tProvider = Provider<Translations>((ref) {
  return translationsFor(ref.watch(i18nProvider));
});
