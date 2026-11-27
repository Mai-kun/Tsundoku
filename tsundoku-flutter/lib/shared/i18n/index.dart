/// 1:1 port of `mediatracker-ui/src/shared/i18n/index.svelte.ts`, backed by `slang`.
///
/// Svelte-5 `$state` → Riverpod + `slang` (`LocaleSettings` / `TranslationProvider`);
/// `localStorage` → `shared_preferences` (тот же ключ `tsundoku_lang`,
/// рантайм-дефолт `ru`, значения только `ru`/`en`).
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

/// Ключ persisted-локали (аналог `localStorage`-ключа).
const String storageKey = 'tsundoku_lang';

/// Возвращает сгенерированный объект переводов `slang` для указанной локали.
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

/// Форматирует размер файла в Б / КБ / МБ через типобезопасные ключи `slang`.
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

/// Читает динамический массив строк из `flat_map` по префиксу пути (например,
/// для серверных кодов персон вкуса `stats.taste.personas.<icon>.traits`).
List<String> flatStringList(Translations t, String path) {
  final out = <String>[];
  for (var i = 0;; i++) {
    final entry = t['$path.$i'];
    if (entry is! String) break;
    out.add(entry);
  }
  return out;
}

/// Сервис локали (аналог `class I18nService`): `current` — Riverpod state,
/// синхронизированный со `slang` (`LocaleSettings.setLocale`).
class I18nController extends Notifier<Locale> {
  final Locale _initialLocale;

  I18nController([this._initialLocale = Locale.ru]);

  @override
  Locale build() => _initialLocale;

  /// `readStoredLocale()`: stored === 'en' ? en : ru (async, т.к. SharedPreferences).
  Future<void> loadStored() async {
    final prefs = await SharedPreferences.getInstance();
    final next = prefs.getString(storageKey) == Locale.en.wire
        ? Locale.en
        : Locale.ru;
    await LocaleSettings.setLocale(next.appLocale);
    state = next;
  }

  /// `setLocale`: загрузить ленивый словарь в `slang`, обновить state + persist.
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

/// `get t(): Translations` — типобезопасный словарь `slang` текущей локали;
/// пересоздаётся при смене локали (все читающие виджеты перестраиваются).
final tProvider = Provider<Translations>((ref) {
  return translationsFor(ref.watch(i18nProvider));
});
