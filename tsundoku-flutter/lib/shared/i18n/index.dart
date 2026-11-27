/// 1:1 port of `mediatracker-ui/src/shared/i18n/index.svelte.ts`, backed by `slang`.
///
/// Svelte-5 `$state` → Riverpod + `slang` (`LocaleSettings` / `TranslationProvider`);
/// `localStorage` → `shared_preferences` (тот же ключ `tsundoku_lang`,
/// рантайм-дефолт `ru`, значения только `ru`/`en`).
///
/// Типизированный доступ через `slang`: `t.slang.errors.requestFailed` или
/// `context.t.errors.requestFailed`.
/// Обратная совместимость на время перехода (через сгенерированную `flat_map`
/// `slang.$meta.getTranslation`): `t.tr('errors.requestFailed')`,
/// `t.tf('views.yearSummaryCount', [1])`, `t.tl(...)`, `t.tfl(...)`.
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

const Map<String, List<Symbol>> _tfParamSymbols = <String, List<Symbol>>{
  'activity.cancelAria': <Symbol>[#title],
  'activity.remaining': <Symbol>[#remaining, #limit],
  'activity.resetInSeconds': <Symbol>[#sec],
  'backgroundJobs.banner': <Symbol>[#count],
  'backgroundJobs.duplicateIntro': <Symbol>[#incoming, #existing],
  'backgroundJobs.keptToast': <Symbol>[#count],
  'backgroundJobs.matchScore': <Symbol>[#score],
  'backgroundJobs.pendingCount': <Symbol>[#count],
  'backgroundJobs.progress': <Symbol>[#current, #total],
  'backgroundJobs.remainingMin': <Symbol>[#min],
  'backgroundJobs.resolvedByPriorityToast': <Symbol>[#applied, #skipped],
  'backgroundJobs.resolvedToast': <Symbol>[#title],
  'card.chapters': <Symbol>[#current, #total],
  'card.chaptersTotal': <Symbol>[#total],
  'card.confirmDelete': <Symbol>[#title],
  'card.deleteAria': <Symbol>[#title],
  'card.episodes': <Symbol>[#current, #total],
  'card.episodesTotal': <Symbol>[#total],
  'card.hours': <Symbol>[#hours],
  'card.movie': <Symbol>[#minutes],
  'card.openDetails': <Symbol>[#title],
  'card.pages': <Symbol>[#current, #total],
  'card.pagesTotal': <Symbol>[#total],
  'card.volume': <Symbol>[#volume],
  'contextMenu.openOnSource': <Symbol>[#source],
  'creator.completedOf': <Symbol>[#completed, #total],
  'creator.titlesCount': <Symbol>[#count],
  'detail.altTitlesMore': <Symbol>[#count],
  'detail.autoRefreshInterval': <Symbol>[#days],
  'detail.comboUseTyped': <Symbol>[#value],
  'detail.episodeTitle': <Symbol>[#episode],
  'detail.filesDeleteConfirm': <Symbol>[#name],
  'detail.franchisePart': <Symbol>[#part],
  'detail.genresMore': <Symbol>[#count],
  'detail.linkedSourcesFieldsCount': <Symbol>[#count],
  'detail.previewModal.chaptersCount': <Symbol>[#count],
  'detail.previewModal.episodesCount': <Symbol>[#count],
  'detail.previewModal.episodesList': <Symbol>[#count],
  'detail.ratingValue': <Symbol>[#score],
  'detail.saveDetailedScore': <Symbol>[#score],
  'detail.starAria': <Symbol>[#score],
  'detail.votes': <Symbol>[#count],
  'episodes.seriesHeading': <Symbol>[#n],
  'goals.deleteConfirm': <Symbol>[#title],
  'goals.modal.templateAnime': <Symbol>[#n],
  'goals.modal.templateBooks': <Symbol>[#n],
  'goals.modal.templateGames': <Symbol>[#n],
  'goals.modal.templateRetro': <Symbol>[#n],
  'goals.stepsSummary': <Symbol>[#current, #target, #percent],
  'goals.summaryOf': <Symbol>[#done, #total],
  'home.randomPickToast': <Symbol>[#title],
  'importModal.customFolderCountLabel': <Symbol>[#count],
  'importModal.customFoldersCreateListFor': <Symbol>[#folder],
  'importModal.defaultList': <Symbol>[#provider],
  'importModal.duplicatesWithTitles': <Symbol>[#titles],
  'importModal.formats': <Symbol>[#formats],
  'importModal.mangalibAuth.connectedAs': <Symbol>[#id],
  'importModal.selectedOf': <Symbol>[#selected, #total],
  'importModal.skippedDuplicatesWithCount': <Symbol>[#count],
  'library.resultCount': <Symbol>[#count],
  'library.resultCountWithShown': <Symbol>[#total, #shown],
  'progress.durationH': <Symbol>[#hours],
  'progress.durationHM': <Symbol>[#hours, #minutes],
  'progress.durationM': <Symbol>[#minutes],
  'progress.finishAt': <Symbol>[#date, #days],
  'progress.pacePerDay': <Symbol>[#unit],
  'progress.remainingOf': <Symbol>[#remaining, #total],
  'progress.seasonN': <Symbol>[#n],
  'progress.totalDuration': <Symbol>[#time],
  'progress.unitDuration': <Symbol>[#noun, #minutes],
  'searchModal.creatorFilter': <Symbol>[#name],
  'searchModal.placeholder': <Symbol>[#category],
  'searchModal.showMoreCount': <Symbol>[#count],
  'settingsModal.confirmMemory.hint': <Symbol>[#count],
  'settingsModal.search.fallback': <Symbol>[#order],
  'settingsModal.sources.offline.deleteDumpConfirm': <Symbol>[#file],
  'settingsModal.sources.offline.pendingDumpsWarning': <Symbol>[#files],
  'settingsModal.sources.providersCount': <Symbol>[#count],
  'settingsModal.sources.testSuccess': <Symbol>[#ms],
  'settingsModal.storage.searchCacheStats': <Symbol>[#entries, #images, #size],
  'staleTriage.daysInactive': <Symbol>[#days, #date],
  'staleTriage.foundCount': <Symbol>[#count],
  'staleTriage.triageCompleteText': <Symbol>[#threshold],
  'stats.completedInYear': <Symbol>[#count],
  'stats.completedTooltip': <Symbol>[#count],
  'stats.heatmapTooltip': <Symbol>[#date, #count],
  'stats.heatmapTotal': <Symbol>[#count],
  'stats.heroSubtitle': <Symbol>[#days],
  'stats.heroTitle': <Symbol>[#hours, #titles],
  'stats.segmentTooltip': <Symbol>[#label, #count, #percent],
  'stats.streakDays': <Symbol>[#count],
  'stats.taste.dropAnalytics.avgDropText': <Symbol>[#avg],
  'stats.taste.dropAnalytics.totalDropped': <Symbol>[#count],
  'stats.taste.sunkCostMessage': <Symbol>[#hours, #percent],
  'stats.taste.sunkCostTitlesCount': <Symbol>[#count],
  'stats.unlockedCount': <Symbol>[#count, #percent],
  'timeBudget.emptyHint': <Symbol>[#timeLabel],
  'timeBudget.summary': <Symbol>[#fitting, #finishable],
  'toast.statusAutoChangedDesc': <Symbol>[#title],
  'views.calendarMoreEvents': <Symbol>[#count],
  'views.listAdded': <Symbol>[#name],
  'views.listConfirmDelete': <Symbol>[#name],
  'views.listRemoved': <Symbol>[#name],
  'views.listTitles': <Symbol>[#count],
  'views.seasonsOf': <Symbol>[#title],
  'views.smartPreviewCount': <Symbol>[#n],
  'views.undatedCompletedTitle': <Symbol>[#count],
  'views.yearAvgScore': <Symbol>[#score],
  'views.yearFavorite': <Symbol>[#title],
  'views.yearSummaryCount': <Symbol>[#count],
};

/// Словарь одной локали: типизированный [slang] + совместимый доступ через
/// `slang` `flat_map` (`tr`/`tf`/`tl`/`tfl`).
class I18nDictionary {
  final Locale locale;

  const I18nDictionary(this.locale);

  /// Типизированный объект переводов `slang` для текущей локали.
  Translations get slang {
    final target = locale.appLocale;
    if (!LocaleSettings.instance.isLocaleLoaded(target)) {
      LocaleSettings.instance.loadLocaleSync(target);
    }
    return target.translations;
  }

  /// Строковый лист: `i18n.t.errors.requestFailed` → `tr('errors.requestFailed')`.
  String tr(String path) {
    final val = slang.$meta.getTranslation(path);
    if (val is Function) {
      throw ArgumentError.value(
          path, 'path', 'i18n function leaf — use tf() instead of tr()');
    }
    if (val is String) {
      return val;
    }
    throw ArgumentError.value(path, 'path', 'unknown i18n path');
  }

  /// Массивный лист (`string[]`).
  List<String> tl(String path) {
    final out = <String>[];
    for (var i = 0;; i++) {
      final entry = slang.$meta.getTranslation('$path.$i');
      if (entry == null) break;
      out.add(entry as String);
    }
    if (out.isEmpty) {
      throw ArgumentError.value(path, 'path', 'unknown i18n list path');
    }
    return out;
  }

  /// Функциональный лист (параметризованная строка / CLDR plural):
  /// `i18n.t.mediaDetail.episodesCount(n)` → `tf('mediaDetail.episodesCount', [n])`.
  String tf(String path, [List<Object?> args = const <Object?>[]]) {
    if (path == 'detail.filesSize') {
      final bytes = args.first as num;
      if (bytes < 1024) {
        return slang.detail.filesSizeBytes(bytes: bytes);
      }
      if (bytes < 1024 * 1024) {
        return slang.detail
            .filesSizeKb(size: (bytes / 1024).toStringAsFixed(1));
      }
      return slang.detail
          .filesSizeMb(size: (bytes / (1024 * 1024)).toStringAsFixed(1));
    }

    final val = slang.$meta.getTranslation(path);
    if (val is! Function) {
      throw ArgumentError.value(
          path, 'path', 'unknown i18n function leaf');
    }

    final effectiveArgs = path == 'searchModal.placeholder' && args.isNotEmpty
        ? <Object?>[args[0].toString().toLowerCase(), ...args.skip(1)]
        : args;

    final paramSymbols = _tfParamSymbols[path];
    if (paramSymbols == null) {
      return Function.apply(val, effectiveArgs) as String;
    }
    final named = <Symbol, Object?>{
      for (var i = 0; i < paramSymbols.length && i < effectiveArgs.length; i++)
        paramSymbols[i]: effectiveArgs[i],
    };
    return Function.apply(val, const <Object?>[], named) as String;
  }

  /// Функциональный лист, возвращающий список строк.
  List<String> tfl(String path, [List<Object?> args = const <Object?>[]]) {
    if (path == 'detail.readingFormatPresets') {
      return tl('detail.readingFormatPresets');
    }
    if (path == 'detail.voiceStudioPresets') {
      final isAnime = args.isNotEmpty && args[0] == true;
      return tl(
        isAnime
            ? 'detail.voiceStudioPresetsAnime'
            : 'detail.voiceStudioPresetsOther',
      );
    }
    throw ArgumentError.value(path, 'path', 'unknown i18n function leaf');
  }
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

/// `get t(): Dictionary` — словарь текущей локали; пересоздаётся при смене
/// локали (все читающие виджеты перестраиваются — аналог $state-графа).
final tProvider = Provider<I18nDictionary>((ref) {
  return I18nDictionary(ref.watch(i18nProvider));
});
