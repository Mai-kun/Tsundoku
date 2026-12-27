///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:slang/generated.dart';
import 'strings.g.dart';

// Path: <root>
class TranslationsRu extends Translations with BaseTranslations<AppLocale, Translations> {
	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	TranslationsRu({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  _meta = meta ?? TranslationMetadata(
		    locale: AppLocale.ru,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  ),
		  super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver) {
		_meta.setFlatMapFunction(_flatMapFunction);
	}

	/// Metadata for the translations of <ru>.
	final TranslationMetadata<AppLocale, Translations> _meta;
	@override TranslationMetadata<AppLocale, Translations> get $meta => _meta;

	/// Access flat map
	@override dynamic operator[](String key) => _meta.getTranslation(key) ?? super[key];

	late final TranslationsRu _root = this; // ignore: unused_field

	@override 
	TranslationsRu $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => TranslationsRu(meta: meta ?? this.$meta);

	// Translations
	@override late final _Translations$activity$ru activity = _Translations$activity$ru._(_root);
	@override late final _Translations$appearance$ru appearance = _Translations$appearance$ru._(_root);
	@override late final _Translations$arrowsFlow$ru arrowsFlow = _Translations$arrowsFlow$ru._(_root);
	@override late final _Translations$backgroundJobs$ru backgroundJobs = _Translations$backgroundJobs$ru._(_root);
	@override late final _Translations$calendarFlow$ru calendarFlow = _Translations$calendarFlow$ru._(_root);
	@override late final _Translations$card$ru card = _Translations$card$ru._(_root);
	@override late final _Translations$chronicleCycles$ru chronicleCycles = _Translations$chronicleCycles$ru._(_root);
	@override late final _Translations$closeAppModal$ru closeAppModal = _Translations$closeAppModal$ru._(_root);
	@override late final _Translations$common$ru common = _Translations$common$ru._(_root);
	@override late final _Translations$confirmDialog$ru confirmDialog = _Translations$confirmDialog$ru._(_root);
	@override late final _Translations$contextMenu$ru contextMenu = _Translations$contextMenu$ru._(_root);
	@override late final _Translations$controlsFlow$ru controlsFlow = _Translations$controlsFlow$ru._(_root);
	@override late final _Translations$coversModal$ru coversModal = _Translations$coversModal$ru._(_root);
	@override late final _Translations$createModal$ru createModal = _Translations$createModal$ru._(_root);
	@override late final _Translations$creator$ru creator = _Translations$creator$ru._(_root);
	@override late final _Translations$cycleStats$ru cycleStats = _Translations$cycleStats$ru._(_root);
	@override late final _Translations$cycles$ru cycles = _Translations$cycles$ru._(_root);
	@override late final _Translations$detail$ru detail = _Translations$detail$ru._(_root);
	@override late final _Translations$detailFlow$ru detailFlow = _Translations$detailFlow$ru._(_root);
	@override late final _Translations$detailModal$ru detailModal = _Translations$detailModal$ru._(_root);
	@override late final _Translations$detailedScore$ru detailedScore = _Translations$detailedScore$ru._(_root);
	@override late final _Translations$dropReason$ru dropReason = _Translations$dropReason$ru._(_root);
	@override late final _Translations$editWorkspace$ru editWorkspace = _Translations$editWorkspace$ru._(_root);
	@override late final _Translations$editorFlow$ru editorFlow = _Translations$editorFlow$ru._(_root);
	@override late final _Translations$episodes$ru episodes = _Translations$episodes$ru._(_root);
	@override late final _Translations$errors$ru errors = _Translations$errors$ru._(_root);
	@override late final _Translations$franchise$ru franchise = _Translations$franchise$ru._(_root);
	@override late final _Translations$franchiseDialog$ru franchiseDialog = _Translations$franchiseDialog$ru._(_root);
	@override late final _Translations$franchiseNavigation$ru franchiseNavigation = _Translations$franchiseNavigation$ru._(_root);
	@override late final _Translations$genres$ru genres = _Translations$genres$ru._(_root);
	@override late final _Translations$goalCycles$ru goalCycles = _Translations$goalCycles$ru._(_root);
	@override late final _Translations$goals$ru goals = _Translations$goals$ru._(_root);
	@override late final _Translations$goalsFlow$ru goalsFlow = _Translations$goalsFlow$ru._(_root);
	@override late final _Translations$gridFlow$ru gridFlow = _Translations$gridFlow$ru._(_root);
	@override late final _Translations$grouping$ru grouping = _Translations$grouping$ru._(_root);
	@override late final _Translations$header$ru header = _Translations$header$ru._(_root);
	@override late final _Translations$holdToDelete$ru holdToDelete = _Translations$holdToDelete$ru._(_root);
	@override late final _Translations$home$ru home = _Translations$home$ru._(_root);
	@override late final _Translations$iconFlow$ru iconFlow = _Translations$iconFlow$ru._(_root);
	@override late final _Translations$importModal$ru importModal = _Translations$importModal$ru._(_root);
	@override late final _Translations$importsFlow$ru importsFlow = _Translations$importsFlow$ru._(_root);
	@override late final _Translations$jobsFlow$ru jobsFlow = _Translations$jobsFlow$ru._(_root);
	@override late final _Translations$library$ru library = _Translations$library$ru._(_root);
	@override late final _Translations$mediaDetailUi$ru mediaDetailUi = _Translations$mediaDetailUi$ru._(_root);
	@override late final _Translations$navigation$ru navigation = _Translations$navigation$ru._(_root);
	@override late final _Translations$profileFlow$ru profileFlow = _Translations$profileFlow$ru._(_root);
	@override late final _Translations$progress$ru progress = _Translations$progress$ru._(_root);
	@override late final _Translations$recoFlow$ru recoFlow = _Translations$recoFlow$ru._(_root);
	@override late final _Translations$searchAliases$ru searchAliases = _Translations$searchAliases$ru._(_root);
	@override late final _Translations$searchFlow$ru searchFlow = _Translations$searchFlow$ru._(_root);
	@override late final _Translations$searchModal$ru searchModal = _Translations$searchModal$ru._(_root);
	@override late final _Translations$selectFlow$ru selectFlow = _Translations$selectFlow$ru._(_root);
	@override late final _Translations$serverConnect$ru serverConnect = _Translations$serverConnect$ru._(_root);
	@override late final _Translations$settings$ru settings = _Translations$settings$ru._(_root);
	@override late final _Translations$settingsModal$ru settingsModal = _Translations$settingsModal$ru._(_root);
	@override late final _Translations$shellFlow$ru shellFlow = _Translations$shellFlow$ru._(_root);
	@override late final _Translations$smartFlow$ru smartFlow = _Translations$smartFlow$ru._(_root);
	@override late final _Translations$sort$ru sort = _Translations$sort$ru._(_root);
	@override late final _Translations$staleTriage$ru staleTriage = _Translations$staleTriage$ru._(_root);
	@override late final _Translations$stats$ru stats = _Translations$stats$ru._(_root);
	@override late final _Translations$statsFlow$ru statsFlow = _Translations$statsFlow$ru._(_root);
	@override late final _Translations$status$ru status = _Translations$status$ru._(_root);
	@override late final _Translations$timeBudget$ru timeBudget = _Translations$timeBudget$ru._(_root);
	@override late final _Translations$toast$ru toast = _Translations$toast$ru._(_root);
	@override late final _Translations$types$ru types = _Translations$types$ru._(_root);
	@override late final _Translations$views$ru views = _Translations$views$ru._(_root);
}

// Path: activity
class _Translations$activity$ru extends Translations$activity$en {
	_Translations$activity$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get unknownOutcome => 'Итог неизвестен. Обновите библиотеку.';
	@override String get cancel => 'Отменить задачу';

	/// Accessibility label for button cancelling sync of {title}
	@override String cancelAria({required String title}) => 'Отменить синхронизацию «${title}»';

	@override String get cancelled => 'Отменено';
	@override String get completed => 'Готово';
	@override String get coverMissing => 'Обложка не найдена';
	@override String get empty => 'Нет активных задач';
	@override String get emptyHint => 'Добавьте тайтл из поиска — здесь появится прогресс синхронизации.';
	@override String get failed => 'Ошибка';
	@override String get label => 'Фоновые процессы';
	@override String get loadingCover => 'Загрузка обложки…';
	@override String get loadingSeasons => 'Загрузка сезонов…';
	@override String get open => 'Открыть фоновые процессы';
	@override String get queued => 'В очереди';
	@override String get rateLimitsRefresh => 'Обновить лимиты';
	@override String get rateLimitsTitle => 'Лимиты API';
	@override String get rateLimitsUnlimited => 'Не ограничен';

	/// API rate limit counter showing {remaining} requests left out of {limit}
	@override String remaining({required num remaining, required num limit}) => 'Осталось: ${remaining} / ${limit}';

	/// Countdown label showing seconds until an API rate limit resets ({sec})
	@override String resetInSeconds({required num sec}) => 'Сброс через ${sec} сек.';

	@override String get resetReady => 'Сброс готов';
	@override String get syncing => 'Синхронизация';
	@override String get timedOut => 'Таймаут выполнения';
	@override String get timeoutError => 'Превышено время ожидания задачи';
}

// Path: appearance
class _Translations$appearance$ru extends Translations$appearance$en {
	_Translations$appearance$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get showSecret => 'Показать секрет';
	@override String get hideSecret => 'Скрыть секрет';
	@override String get increaseValue => 'Увеличить значение';
	@override String get decreaseValue => 'Уменьшить значение';
	@override String get device => 'На этом устройстве';
	@override String get preview => 'Предпросмотр · есть несохранённые изменения';
	@override String get discardTitle => 'Отменить изменения оформления?';
	@override String get discard => 'Отменить изменения';
	@override String get keepEditing => 'Продолжить редактирование';
	@override String get resetVisual => 'Сбросить оформление';
	@override String get apply => 'Применить';
	@override String get saved => 'Оформление сохранено';
	@override String get failed => 'Не удалось сохранить оформление. Попробуйте ещё раз или отмените изменения.';
	@override String get replaceTitle => 'Заменить настройки оформления?';
	@override String get replaceWarning => 'Эта версия не может прочитать сохранённые настройки оформления. Применение изменений заменит их на этом устройстве.';
	@override String get replace => 'Заменить настройки';
	@override String get brightness => 'Яркость';
	@override String get light => 'Светлая';
	@override String get dark => 'Тёмная';
	@override String get system => 'Системная';
	@override String effective({required Object value}) => 'Сейчас · ${value}';
	@override String get surface => 'Поверхности';
	@override String get neutral => 'Нейтральные';
	@override String get tinted => 'Тонированные';
	@override String get black => 'Глубокий чёрный';
	@override String get darkOnly => 'В светлой теме вместо глубокого чёрного используется нейтральный фон.';
	@override String get rememberBlack => 'Сейчас фон нейтральный. В тёмной теме вернётся глубокий чёрный.';
	@override String get palette => 'Палитра';
	@override String get paired => 'Предпросмотр с цветом каждой палитры';
	@override String get graphite => 'Графит';
	@override String get lightGreen => 'Лайм';
	@override String get logisticOne => 'Стальной синий';
	@override String get openprofile => 'Янтарь';
	@override String get qrafthive => 'Медь';
	@override String get raspberry => 'Малина';
	@override String get tiesen => 'Кобальт';
	@override String get catppuccin => 'Catppuccin';
	@override String get fjord => 'Фьорд';
	@override String get sand => 'Песок';
	@override String get evergreen => 'Хвоя';
	@override String get monochrome => 'Монохром';
	@override String get darkFlavor => 'Тёмный вариант';
	@override String get latte => 'В светлой теме используется Latte';
	@override String get frappe => 'Frappé';
	@override String get macchiato => 'Macchiato';
	@override String get mocha => 'Mocha';
	@override String get custom => 'Свой';
	@override String get paletteDefault => 'Выберите «Палитра», чтобы вернуть её цвет.';
	@override String get unavailable => 'Системный цвет недоступен. Используется цвет палитры.';
	@override String get color => 'Свой цвет';
	@override String get inactiveColor => 'Свой цвет · не используется';
	@override String get switchColorHint => 'При изменении цвета акцент переключится на «Свой».';
	@override String get colorHint => 'Выберите образец или введите #RRGGBB.';
	@override String get legacyHint => 'Графит заменил прежнюю тему. Чтобы вернуть цвет индиго, введите #473BB8.';
	@override String get invalid => 'Введите # и шесть шестнадцатеричных цифр.';
	@override String get hex => 'Цвет HEX';
	@override String swatch({required Object value}) => 'Выбрать ${value}';
	@override String effectiveColor({required Object value}) => 'Цвет с учётом контраста · ${value}';
	@override String get picker => 'Настроить цвет';
	@override String get red => 'Красный';
	@override String get green => 'Зелёный';
	@override String get blue => 'Синий';
	@override String get artwork => 'Цвета обложки';
	@override String get artworkHint => 'Только в подробностях о произведении.';
	@override String get artworkSample => 'Пример';
	@override String get density => 'Плотность';
	@override String get compact => 'Компактная';
	@override String get standard => 'Обычная';
	@override String get comfortable => 'Свободная';
	@override String get motion => 'Анимация';
	@override String get motionHint => 'Системные ограничения действуют всегда.';
	@override String get reduced => 'Минимальная';
}

// Path: arrowsFlow
class _Translations$arrowsFlow$ru extends Translations$arrowsFlow$en {
	_Translations$arrowsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get back => 'Назад — Alt+←';
	@override String get forward => 'Вперёд — Alt+→';
}

// Path: backgroundJobs
class _Translations$backgroundJobs$ru extends Translations$backgroundJobs$en {
	_Translations$backgroundJobs$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Banner header showing how many titles need manual match disambiguation ({count})
	@override String banner({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: 'Найдено ${count} тайтла, где алгоритм сомневается в точном совпадении',
		many: 'Найдено ${count} тайтлов, где алгоритм сомневается в точном совпадении',
		one: 'Найден ${count} тайтл, где алгоритм сомневается в точном совпадении',
		other: 'Найдено ${count} тайтла, где алгоритм сомневается в точном совпадении',
		zero: 'Найдено тайтлов, где алгоритм сомневается в точном совпадении: ${count}',
	);

	@override String candidateCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: '${count} вар.',
		other: '${count} вар.',
	);

	/// Button in the review modal to select a matching external candidate
	@override String get choose => 'Выбрать';

	/// Close button on the background jobs modal
	@override String get close => 'Закрыть';

	/// Button in the review modal to remove an unmatched entry from the library
	@override String get delete => 'Удалить';

	@override String get deletedToast => 'Тайтл удален из библиотеки';

	/// Button to inspect candidate details in match review
	@override String get details => 'Подробнее';

	/// Notice explaining that incoming title {incoming} matches existing library entry {existing}
	@override String duplicateIntro({required String incoming, required String existing}) => 'Возможный дубликат: добавляемый тайтл «${incoming}» совпадает с уже существующим «${existing}». Объедините их, чтобы источники жили в одной карточке.';

	@override String get duplicateKeep => 'Оставить отдельной записью';
	@override String get duplicateKeepToast => 'Тайтл сохранён как отдельная запись.';
	@override String get duplicateMerge => 'Объединить источники';
	@override String get duplicateMergeToast => 'Источники объединены: дубликат удалён, данные перенесены в существующий тайтл.';
	@override String get findManually => 'Найти вручную';
	@override String get franchiseSuggestions => 'Предложения по франшизам';
	@override String get franchiseRelationsJob => 'Догрузка связей франшиз';
	@override String get metadataMatches => 'Совпадения метаданных';
	@override String get proposedFranchise => 'Предлагаемая группа';
	@override String get existingFranchise => 'Существующая группа';
	@override String franchiseTarget({required Object title}) => 'Добавить в «${title}»';
	@override String get combineFranchise => 'Объединить';
	@override String get doNotCombineFranchise => 'Не объединять';
	@override String get gotoReview => 'Перейти к выбору →';
	@override String get hotkeysHint => '1–4 — выбрать · S или Space — пропустить · Delete — удалить';
	@override String get keepAll => 'Оставить все как есть';
	@override String get keepAllHelp => 'Оставить все тайтлы без привязки';
	@override String get keepAsIs => 'Оставить как есть';

	/// Toast shown after leaving {count} ambiguous titles unlinked
	@override String keptToast({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: 'Оставлено без привязки ${count} тайтла.',
		many: 'Оставлено без привязки ${count} тайтлов.',
		one: 'Оставлен без привязки ${count} тайтл.',
		other: 'Оставлено без привязки ${count} тайтла.',
		zero: 'Тайтлов оставлено без привязки: ${count}.',
	);

	@override String get listSearchPlaceholder => 'Поиск по списку…';

	/// Similarity percentage badge on a candidate match row ({score})
	@override String matchScore({required num score}) => '${score}% совпадение';

	@override String get noCandidates => 'Точных совпадений не найдено. Воспользуйтесь кнопкой «Найти вручную» или оставьте запись как есть.';
	@override String get noListResults => 'Ничего не найдено';
	@override String get openProcesses => 'Открыть фоновые процессы';
	@override String get openWindow => 'Открыть окно процессов';

	/// Counter badge showing how many items need manual review ({count})
	@override String pendingCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: 'Требуют уточнения: ${count}',
		many: 'Требуют уточнения: ${count}',
		one: 'Требует уточнения: ${count}',
		other: 'Требуют уточнения: ${count}',
		zero: 'Требуют уточнения: ${count}',
	);

	/// Task queue progress text showing completed {current} out of {total} items
	@override String progress({required num current, required num total}) => 'Прогресс: ${current} / ${total}';

	/// Failed job percentage indicator ({percent})
	@override String progressPercentFailed({required String percent}) => 'Ошибка · ${percent}%';

	@override String get refineBadge => 'Уточнить';

	/// Estimated minutes remaining for a background enrichment job ({min})
	@override String remainingMin({required num min}) => '~${min} мин. осталось';

	@override String get resolveAllPriority => 'Авто-выбор по приоритету';
	@override String resolveAllPriorityHelp({required num score}) => 'Автоматически привязать совпадения с оценкой от ${score}%';
	@override String get resolvedAsyncToast => 'Выбор сохранен. Данные обновляются в фоне.';

	/// Toast summarizing bulk auto-resolution: {applied} matched, {skipped} weak matches skipped
	@override String resolvedByPriorityToast({required num applied, required num skipped}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(applied,
		few: 'Автоматически применено ${applied} совпадения. Пропущено тайтлов со слабыми совпадениями: ${skipped}.',
		many: 'Автоматически применено ${applied} совпадений. Пропущено тайтлов со слабыми совпадениями: ${skipped}.',
		one: 'Автоматически применено ${applied} совпадение. Пропущено тайтлов со слабыми совпадениями: ${skipped}.',
		other: 'Автоматически применено ${applied} совпадения. Пропущено тайтлов со слабыми совпадениями: ${skipped}.',
		zero: 'Автоматически применено 0 совпадений. Пропущено тайтлов со слабыми совпадениями: ${skipped}.',
	);

	/// Toast confirming that {title} was linked to the selected source
	@override String resolvedToast({required String title}) => '«${title}» привязан к выбранному источнику.';

	@override String get searchPlaceholder => 'Поиск по названию или вставьте прямую ссылку (AniList, Shikimori, MangaDex...)';
	@override String get skipNext => 'Пропустить (следующий)';
	@override String get suggestions => 'Результаты ручного поиска';
	@override String get tabQueue => 'Очередь задач';
	@override String get tabReview => 'Требуют уточнения';
	@override String get throttleNotice => 'Обогащение выполняется с безопасными паузами (2.5 сек между тайтлами), чтобы AniList, MangaDex и Shikimori не заблокировали ваш IP-адрес за спам запросами. Процесс идет автономно в фоне — вы можете закрыть это окно и продолжать пользоваться трекером.';
	@override String get attachReliableMatches => 'Автоматически привязать кандидатов с надежным совпадением (балл ≥ 50)';
	@override String get keepAllWithoutLink => 'Оставить все как есть (без привязки)';
	@override String get keepWithoutLink => 'Оставить как есть (без привязки)';
	@override String get candidateDetailsHint => 'Нажмите для подробного просмотра';
	@override String get deleteFromLibrary => 'Удалить тайтл из библиотеки';
	@override String get searchRussianTitle => 'Искать по русскому названию';
	@override String get searchRomajiTitle => 'Искать по латинице / Romaji';
	@override String get episodeAbbreviation => 'эп.';
	@override String get chapterAbbreviation => 'гл.';
}

// Path: calendarFlow
class _Translations$calendarFlow$ru extends Translations$calendarFlow$en {
	_Translations$calendarFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get deadlinesFailed => 'Не удалось обновить сроки. Данные об отставании могли устареть.';
}

// Path: card
class _Translations$card$ru extends Translations$card$en {
	_Translations$card$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Chapter progress on a media card: {current} of {total} chapters (0 shows em-dash)
	@override String chapters({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: '${current} / ${total} гл.',
		many: '${current} / ${total} гл.',
		one: '${current} / ${total} гл.',
		other: '${current} / ${total} гл.',
		zero: '${current} / — гл.',
	);

	/// Total chapters label in details: {total} chapters (0 shows em-dash)
	@override String chaptersTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: '${total} гл.',
		many: '${total} гл.',
		one: '${total} гл.',
		other: '${total} гл.',
		zero: '— гл.',
	);

	/// Confirmation prompt before deleting {title} from the library
	@override String confirmDelete({required String title}) => 'Удалить «${title}»?';

	/// Toast title after copying title or cover from a media card
	@override String get copiedToast => 'Скопировано!';

	@override String get decrement => 'Уменьшить прогресс';

	/// Accessibility label for deleting media card {title}
	@override String deleteAria({required String title}) => 'Удалить ${title}';

	/// Episode progress on a media card: {current} of {total} episodes (0 shows em-dash)
	@override String episodes({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: '${current} / ${total} эп.',
		many: '${current} / ${total} эп.',
		one: '${current} / ${total} эп.',
		other: '${current} / ${total} эп.',
		zero: '${current} / — эп.',
	);

	/// Total episodes label in details: {total} episodes (0 shows em-dash)
	@override String episodesTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: '${total} эп.',
		many: '${total} эп.',
		one: '${total} эп.',
		other: '${total} эп.',
		zero: '— эп.',
	);

	/// Played hours badge on a game card ({hours})
	@override String hours({required num hours}) => '${hours} ч.';

	@override String get increment => 'Увеличить прогресс';

	/// Movie runtime badge on a card ({minutes})
	@override String movie({required num minutes}) => '${minutes} мин.';

	/// Accessibility label for opening the detail view of {title}
	@override String openDetails({required String title}) => 'Открыть ${title}';

	/// Page progress on a book card: {current} of {total} pages
	@override String pages({required num current, required num total}) => '${current} / ${total} стр.';

	/// Total pages label in details: {total} pages (0 shows em-dash)
	@override String pagesTotal({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: '${total} стр.',
		many: '${total} стр.',
		one: '${total} стр.',
		other: '${total} стр.',
		zero: '—',
	);

	/// Current volume badge on a book or manga card ({volume})
	@override String volume({required num volume}) => 'Том ${volume}';
}

// Path: chronicleCycles
class _Translations$chronicleCycles$ru extends Translations$chronicleCycles$en {
	_Translations$chronicleCycles$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get editHint => 'Чтобы посмотреть или исправить цикл, откройте тайтл и выберите «История и повторы».';
	@override String get more => 'Показана часть хроники. Загрузить ещё';
}

// Path: closeAppModal
class _Translations$closeAppModal$ru extends Translations$closeAppModal$en {
	_Translations$closeAppModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get apply => 'Применить';
	@override String get backgroundDescription => 'Интерфейс закрывается, сервер продолжает работать в фоне, иконка остаётся в системном трее.';
	@override String get backgroundTitle => 'Сворачивать в трей';
	@override String get backgroundToast => 'Tsundoku работает в фоне — иконка в системном трее. Можно закрыть вкладку.';

	/// Cancel button on exit/tray prompt modal
	@override String get cancel => 'Отмена';

	@override String get confirmExit => 'Выйти';
	@override String get confirmTray => 'Свернуть в трей';
	@override String get exitDescription => 'Останавливает сервер, закрывает окно и выгружает иконку из трея.';
	@override String get exitTitle => 'Полный выход из Tsundoku';
	@override String get forcePromptHint => 'Выбор действует один раз. Для кнопки закрытия окна сохраняется правило из раздела «Настройки → Приложение».';
	@override String get rememberChoice => 'Запомнить мой выбор';
	@override String get stoppedDescription => 'Эту вкладку можно закрыть';
	@override String get stoppedTitle => 'Tsundoku успешно остановлен';
	@override String get title => 'Управление Tsundoku';
}

// Path: common
class _Translations$common$ru extends Translations$common$en {
	_Translations$common$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Primary button label to add a new item or entry
	@override String get add => 'Добавить';

	/// Button loading label while a new item is being added
	@override String get adding => 'Добавление…';

	/// Navigation button to return to the previous view
	@override String get back => 'Назад';

	/// Dialog or form action button to abort without saving
	@override String get cancel => 'Отмена';

	/// Button or tooltip to close a modal or panel
	@override String get close => 'Закрыть';

	/// Button to collapse an expanded section or card
	@override String get collapse => 'Свернуть';

	/// Badge shown on features that are not yet implemented
	@override String get comingSoon => 'Скоро';

	/// Short confirmation shown after copying text to clipboard
	@override String get copied => 'Скопировано!';

	/// Button label to copy a value to clipboard
	@override String get copy => 'Скопировать';

	/// Destructive action button to remove an item
	@override String get delete => 'Удалить';

	/// Button or link to open the full detail page of an item
	@override String get details => 'Подробнее';

	/// Button to expand a collapsed section or card
	@override String get expand => 'Развернуть';

	/// Generic loading indicator text
	@override String get loading => 'Загрузка…';

	/// Empty-state placeholder when no data is available
	@override String get noData => 'Пока нет данных';

	/// Button to re-run a failed network request or action
	@override String get retry => 'Повторить';

	/// Primary button to persist form changes
	@override String get save => 'Сохранить';

	@override String get searchShortcut => 'Ctrl K';

	/// Button loading label while changes are being saved
	@override String get saving => 'Сохранение…';

	@override String get openInBrowser => 'Открыть в браузере';
	@override String get openTrailerInBrowser => 'Открыть трейлер в браузере';
	@override String trailerFrameTitle({required String title}) => 'Трейлер — ${title}';
}

// Path: confirmDialog
class _Translations$confirmDialog$ru extends Translations$confirmDialog$en {
	_Translations$confirmDialog$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get cancel => 'Отмена';
	@override String get confirm => 'Подтвердить';
	@override String get irreversible => 'Это действие необратимо.';
	@override String get rememberForever => 'Запомнить выбор';
	@override String get rememberHour => 'Запомнить выбор на 1 час';
}

// Path: contextMenu
class _Translations$contextMenu$ru extends Translations$contextMenu$en {
	_Translations$contextMenu$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get backgroundJobs => 'Фоновые процессы';
	@override String get consoleLogs => 'Консоль логов';
	@override String get copy => 'Скопировать';
	@override String get copyCoverUrl => 'Скопировать ссылку на обложку';
	@override String get copyImage => 'Скопировать изображение в буфер';
	@override String get copyLink => 'Скопировать ссылку';
	@override String get copyTitle => 'Скопировать название';
	@override String get coverHidden => 'Обложка скрыта';
	@override String get hideCover => 'Скрыть обложку (Блюр)';
	@override String get showCover => 'Показать обложку';
	@override String get rating => 'Оценка';
	@override String get linkCopied => 'Ссылка скопирована';
	@override String get openDataDir => 'Открыть папку с данными (data)';
	@override String get openInBrowser => 'Открыть в браузере (Zen)';
	@override String get openLinkInBrowser => 'Открыть ссылку в браузере';

	/// Context menu item to open the title page on external provider {source}
	@override String openOnSource({required String source}) => 'Открыть на ${source}';

	@override String get openTitleFolder => 'Открыть папку тайтла';
	@override String get posterMissing => 'Локальный файл постера не найден';
	@override String get randomTitle => 'Случайный тайтл';
	@override String get reloadPage => 'Перезагрузить страницу';
	@override String get revealPoster => 'Открыть файл постера в проводнике';
	@override String get revealed => 'Открыто в проводнике';
	@override String get savePosterAs => 'Сохранить постер как…';
	@override String get searchExternal => 'Искать во внешней базе';
	@override String get searchInLibrary => 'Искать в библиотеке';
	@override String get title => 'Контекстное меню';
}

// Path: controlsFlow
class _Translations$controlsFlow$ru extends Translations$controlsFlow$en {
	_Translations$controlsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get inheritCoverBlur => 'Как у источника';
}

// Path: coversModal
class _Translations$coversModal$ru extends Translations$coversModal$en {
	_Translations$coversModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get activeBadge => 'Активная';

	/// Action button to add a cover by URL or file
	@override String get addAction => 'Добавить';

	@override String get addByUrl => 'URL';
	@override String get addCover => 'Добавить обложку';

	/// Button submitting {count} queued cover URLs
	@override String addCoverWithCount({required int count}) => 'Добавить обложку (${count})';

	@override String get addedAt => 'Добавлена';

	/// Cancel button on cover deletion confirmation
	@override String get cancel => 'Отмена';

	@override String get chooseFile => 'Выберите изображение';

	/// Close button on the cover manager modal
	@override String get close => 'Закрыть';

	@override String get coverAdded => 'Обложка добавлена';
	@override String get coverDeleted => 'Обложка удалена';
	@override String get coverSelected => 'Обложка выбрана';
	@override String get coverUploaded => 'Обложка загружена';
	@override String get delete => 'Удалить';
	@override String get deleteConfirm => 'Удалить эту обложку?';

	/// Confirm button to delete a saved cover
	@override String get deleteConfirmBtn => 'Удалить';

	/// Short confirmation title when deleting a cover
	@override String get deleteShortConfirm => 'Удалить?';

	@override String get downloading => 'Скачивание…';
	@override String get fetchVolumes => 'Обложки томов';
	@override String get fetchingVolumes => 'Загрузка томов…';
	@override String get noCovers => 'Нет сохранённых обложек';
	@override String get openCovers => 'Обложки';
	@override String get select => 'Выбрать';
	@override String get selected => 'Выбрана';
	@override String get setAsActive => 'Сделать активной';
	@override String get source => 'Источник';
	@override String get title => 'Управление обложками';
	@override String get uploadFile => 'Файл';
	@override String get uploading => 'Загрузка…';
	@override String get urlPlaceholder => 'https://example.com/cover.jpg';
	@override String get volumesLoaded => 'Обложки томов загружены';
}

// Path: createModal
class _Translations$createModal$ru extends Translations$createModal$en {
	_Translations$createModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get invalidScore => 'Введите оценку от 1 до 10 или оставьте поле пустым.';
	@override String get detailLoadFailed => 'Не удалось загрузить данные для редактирования.';
	@override late final _Translations$createModal$actions$ru actions = _Translations$createModal$actions$ru._(_root);
	@override String get addSeason => 'Добавить сезон';
	@override late final _Translations$createModal$altTitlesModule$ru altTitlesModule = _Translations$createModal$altTitlesModule$ru._(_root);
	@override String get editTitle => 'Редактировать медиа';

	/// Season row episode count label ({count})
	@override String episodesCountLabel({required int count}) => 'Эпизоды: ${count}';

	@override String get eyebrow => 'Новая запись';
	@override String get eyebrowEdit => 'Редактирование';
	@override late final _Translations$createModal$fields$ru fields = _Translations$createModal$fields$ru._(_root);
	@override late final _Translations$createModal$imagesModule$ru imagesModule = _Translations$createModal$imagesModule$ru._(_root);
	@override late final _Translations$createModal$modules$ru modules = _Translations$createModal$modules$ru._(_root);
	@override late final _Translations$createModal$placeholders$ru placeholders = _Translations$createModal$placeholders$ru._(_root);

	/// Remove a season row in the TV show form
	@override String get removeSeason => 'Удалить';

	/// Season chip label with season number ({number})
	@override String seasonNumber({required int number}) => 'Сезон ${number}';

	/// Season row header with number ({number}) and custom title ({title})
	@override String seasonNumberWithTitle({required int number, required String title}) => 'Сезон ${number} — ${title}';

	@override String get seasonsReadonly => 'Сезоны редактируются на странице сериала';
	@override String get title => 'Добавить медиа';
	@override late final _Translations$createModal$validation$ru validation = _Translations$createModal$validation$ru._(_root);
	@override late final _Translations$createModal$workspaceWindow$ru workspaceWindow = _Translations$createModal$workspaceWindow$ru._(_root);
}

// Path: creator
class _Translations$creator$ru extends Translations$creator$en {
	_Translations$creator$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get author => 'Автор';
	@override String get averageScore => 'Средний балл';

	/// Creator card counter showing {completed} finished works out of {total}
	@override String completedOf({required num completed, required num total}) => 'Завершено: ${completed} из ${total}';

	@override String get developer => 'Разработчик';
	@override String get director => 'Режиссёр';
	@override String get inLibrary => 'В вашей медиатеке';
	@override String get loading => 'Загружаем статистику…';
	@override String get mangaka => 'Мангака';
	@override String get network => 'Телесеть';
	@override String get noCreator => 'Информация о создателе пока недоступна';
	@override String get noOtherItems => 'Это единственное произведение автора в вашей медиатеке';
	@override String get otherWorks => 'Другие работы в вашей медиатеке';
	@override String get searchMore => 'Искать ещё работы';
	@override String get staffHeading => 'Авторы и создатели';
	@override String get studio => 'Студия';

	/// Number of works by this creator in the user library ({count})
	@override String titlesCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} тайтла',
		many: '${count} тайтлов',
		one: '${count} тайтл',
		other: '${count} тайтла',
		zero: '${count} тайтлов',
	);
}

// Path: cycleStats
class _Translations$cycleStats$ru extends Translations$cycleStats$en {
	_Translations$cycleStats$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Завершения и повторы';
	@override String get all => 'За всё время';
	@override String get year => 'По годам';
	@override String get previous => 'Предыдущий год';
	@override String get next => 'Следующий год';
	@override String get whole => 'Весь год';
	@override String get works => 'Уникальные завершённые произведения';
	@override String get cycles => 'Завершённые циклы';
	@override String get repeated => 'Повторные завершения';
	@override String get dropped => 'Брошенные циклы';
	@override String get unknown => 'Завершения без даты за всё время';
	@override String get help => 'Каждое произведение учитывается один раз за период. Завершение считается повторным, даже если предыдущее было в другом году. Завершения без даты учитываются только за всё время.';
	@override String get activity => 'Активность за все циклы';
	@override String get units => 'Итоги за всё время включают незаконченные и брошенные циклы. Учитываются только записанные данные. Время просмотра рассчитано по известной длительности. Часы Steam учтены один раз для каждой игры.';
	@override String get minutes => 'Примерное время просмотра (мин)';
	@override String get volumes => 'Прочитано томов';
	@override String get manual => 'Время в играх вручную (ч)';
	@override String get steam => 'Общее время в Steam (ч)';
}

// Path: cycles
class _Translations$cycles$ru extends Translations$cycles$en {
	_Translations$cycles$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get heading => 'История и повторы';
	@override String get read => 'Читать заново';
	@override String get watch => 'Смотреть заново';
	@override String get play => 'Играть заново';
	@override String get watched => 'Повторный просмотр';
	@override String current({required num number}) => 'Текущий цикл ${number}';
	@override String latest({required num number}) => 'Последний цикл ${number}';
	@override String past({required num number}) => 'Цикл ${number}';
	@override String get earlier => 'Предыдущие циклы';
	@override String readCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: 'Прочитано ${count} раз',
		few: 'Прочитано ${count} раза',
		many: 'Прочитано ${count} раз',
		other: 'Прочитано ${count} раза',
	);
	@override String watchCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: 'Просмотрено ${count} раз',
		few: 'Просмотрено ${count} раза',
		many: 'Просмотрено ${count} раз',
		other: 'Просмотрено ${count} раза',
	);
	@override String playCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: 'Пройдено ${count} раз',
		few: 'Пройдено ${count} раза',
		many: 'Пройдено ${count} раз',
		other: 'Пройдено ${count} раза',
	);
	@override String includingRepeats({required String summary}) => '${summary} с учётом повторов';
	@override String get continueHint => 'Прогресс и статус можно изменить на странице произведения.';
	@override String get start => 'Дата начала';
	@override String get finish => 'Дата окончания';
	@override String get unknown => 'Неизвестно';
	@override String clear({required String label}) => 'Очистить поле «${label}»';
	@override String get startHint => 'Текущий цикл останется в истории. Прогресс начнётся с нуля, статус сменится на «В процессе». Это может повлиять на фильтры по статусу и текущие цели.';
	@override String get filmHint => 'Добавить ещё один завершённый просмотр за выбранный день. Предыдущий просмотр останется в истории.';
	@override String get sameDay => 'В этот день уже есть завершение. Подтвердите, чтобы учесть ещё одно.';
	@override String get editHint => 'Изменится только этот прошлый цикл. Даты и статус могут повлиять на число завершений и годовые цели.';
	@override String get remove => 'Удалить последний повтор';
	@override String get removeHint => 'Последний цикл и его прогресс будут удалены. Предыдущий цикл станет текущим. Произведение, заметки и оценка сохранятся.';
	@override String get restore => 'Будет восстановлен';
	@override String get undo => 'Отменить повтор';
	@override String get saved => 'Цикл сохранён';
	@override String get removed => 'Предыдущий цикл восстановлен';
	@override String get older => 'Более ранние циклы';
	@override String get newer => 'Более поздние циклы';
	@override String correct({required num number}) => 'Изменить цикл ${number}';
	@override String get noData => 'Прогресс не указан';
	@override String get pages => 'Страницы';
	@override String get volumes => 'Тома';
	@override String get chapters => 'Главы';
	@override String get episodes => 'Серии';
	@override String get hours => 'Часы игры';
	@override String get steam => 'Всего часов за все прохождения';
	@override String get duration => 'Длительность (мин)';
	@override String get episodeLength => 'Длительность серии (мин)';
	@override String volume({required num number}) => 'Том ${number}';
	@override String season({required num number}) => 'Сезон ${number}';
	@override String get loadFailed => 'Не удалось загрузить историю циклов.';
	@override String get unknownWrite => 'Не удалось подтвердить изменение. Перед повтором обновите историю.';
	@override String get stale => 'Данные изменились. Обновите историю перед повторным изменением.';
	@override String get invalid => 'Проверьте прогресс и даты. Циклы должны следовать друг за другом.';
	@override String get reload => 'Обновить историю';
	@override String get unavailable => 'История недоступна. Проверьте, поддерживает ли сервер повторы и не удалено ли произведение.';
	@override String editing({required num number}) => 'Изменить прошлый цикл ${number}';
	@override String get denied => 'Сервер отклонил операцию.';
	@override String get bounds => 'Введите допустимое целое число';
	@override String get dismissDraft => 'Обновить и сбросить изменения';
}

// Path: detail
class _Translations$detail$ru extends Translations$detail$en {
	_Translations$detail$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String confirmProgressReset({required Object title}) => 'Изменить статус «${title}»?';
	@override String progressResetWarning({required Object progress}) => 'Весь прогресс будет обнулён. Сейчас отмечено ${progress}.';
	@override String get actionsMore => 'Другие действия';
	@override String get actionsTitle => 'Действия';
	@override String get activity => 'Активность';
	@override late final _Translations$detail$activityModal$ru activityModal = _Translations$detail$activityModal$ru._(_root);
	@override String get addNoteHint => '+ Добавить личные заметки или впечатления';
	@override String get addToLists => 'В списки';
	@override String get addVolume => 'Добавить том';
	@override String get altTitlesLabel => 'Альтернативные названия';
	@override String get altTitlesLess => 'Свернуть';

	/// Overflow chip showing how many additional alternative titles are hidden ({count})
	@override String altTitlesMore({required num count}) => '+${count} ещё';

	@override String altTitlesTab({required num count}) => 'Названия (${count})';

	/// Button to apply the detailed criteria score
	@override String get applyScore => 'Применить';

	@override String get autoRefreshCheckNow => 'Проверить обновления';
	@override String get autoRefreshDefault => 'По умолчанию';
	@override String get autoRefreshDisabled => 'Отключено';
	@override String get autoRefreshDone => 'Автопроверка выполнена';
	@override String get autoRefreshFinished => 'Релиз завершён';
	@override String get autoRefreshFinishedHint => 'Автопроверка отключена';
	@override String autoRefreshFixedInterval({required num days}) => 'Раз в ${days} дн.';
	@override String get autoRefreshHiatus => 'На паузе у автора';

	/// Auto-refresh cadence label in days ({days})
	@override String autoRefreshInterval({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(days,
		few: 'раз в ${days} дн.',
		many: 'раз в ${days} дн.',
		one: 'раз в ${days} дн.',
		other: 'раз в ${days} дн.',
		zero: 'раз в ${days} дн.',
	);

	@override String get autoRefreshSettings => 'Настроить автообновление';
	@override String get autoRefreshTitle => 'Автообновление';

	/// Back button on media detail header
	@override String get backToLibrary => 'Назад';

	@override String get bannerCompleted => 'Все серии просмотрены';
	@override String get bannerNextEpisode => 'Следующая серия';

	/// Episodes tab banner highlighting next unwatched {season} and {episode}
	@override String bannerNextEpisodeTag({required int season, required int episode}) => 'Следующая серия S${season}E${episode}';

	@override String get byCriteria => 'По критериям';
	@override String get cachedForDays => 'Кэшируется на 30 дней';
	@override String get castTitle => 'В главных ролях';

	/// Button to switch the linked external source for this title
	@override String get changeSource => 'Сменить источник';

	@override String get sourceChanged => 'Источник изменён.';
	@override String get chaptersLabel => 'Главы';
	@override String get charactersTitle => 'Персонажи';

	/// Button to clear the user rating of a title
	@override String get clearRating => 'Сбросить';

	@override String get collapse => 'Свернуть';

	/// Combobox option to use the custom typed value {value}
	@override String comboUseTyped({required String value}) => 'Использовать «${value}»';

	@override String get compactViewTooltip => 'Компактный вид';
	@override String get countryOfOrigin => 'Страна';
	@override String get currentTitleBadge => 'Текущий тайтл';
	@override String get detailedAverage => 'Среднее';

	/// Label before average criteria score
	@override String get detailedAverageLabel => 'Среднее:';

	@override String get detailedScoreTitle => 'Детальная оценка';
	@override String get detailsTitle => 'Характеристики';
	@override String get durationLabel => 'Хронометраж';
	@override String get endDateLabel => 'Дата окончания';
	@override String get endedLabel => 'Завершение';

	/// Fallback title for an unnamed episode number {episode}
	@override String episodeTitle({required num episode}) => 'Серия ${episode}';

	@override String get episodesLabel => 'Серии';
	@override String get externalRating => 'Рейтинг базы';
	@override String get externalRatingEmpty => 'Нет данных';
	@override String get eyebrow => 'Карточка медиа';

	/// Manga chapter count chip in Quick Facts ({count})
	@override String factsChapters({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} главы',
		many: '${count} глав',
		one: '${count} глава',
		other: '${count} главы',
		zero: '${count} глав',
	);

	/// Series episode count chip in Quick Facts ({count})
	@override String factsEpisodes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} серии',
		many: '${count} серий',
		one: '${count} серия',
		other: '${count} серии',
		zero: '${count} серий',
	);

	/// Game progress in hours, pluralized by {count} and displayed as {displayCount}
	@override String factsHours({required num count, required String displayCount}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${displayCount} часа',
		many: '${displayCount} часов',
		one: '${displayCount} час',
		other: '${displayCount} часа',
		zero: '${displayCount} часов',
	);

	/// Episode runtime chip in Quick Facts ({minutes})
	@override String factsMinPerEp({required int minutes}) => '${minutes} мин. / эп.';

	/// Movie runtime chip in Quick Facts ({minutes})
	@override String factsMinutes({required int minutes}) => '${minutes} мин.';

	/// Book page count chip in Quick Facts ({count})
	@override String factsPages({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} страницы',
		many: '${count} страниц',
		one: '${count} страница',
		other: '${count} страницы',
		zero: '${count} страниц',
	);

	/// Manga volume count chip in Quick Facts ({count})
	@override String factsVolumes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} тома',
		many: '${count} томов',
		one: '${count} том',
		other: '${count} тома',
		zero: '${count} томов',
	);

	@override String get filesAttach => 'Прикрепить файл';
	@override String get filesAttachFailed => 'Не удалось прикрепить файл';
	@override String get filesAttached => 'Файл прикреплён';
	@override String get filesDelete => 'Удалить файл';

	/// Confirmation dialog asking whether to delete attached file {name} from disk
	@override String filesDeleteConfirm({required String name}) => 'Удалить файл «${name}» с диска?';

	/// Confirm button in attached file delete dialog
	@override String get filesDeleteConfirmBtn => 'Удалить';

	@override String get filesDeleteFailed => 'Не удалось удалить файл';
	@override String get filesDeleted => 'Файл удалён';
	@override String get filesDownload => 'Скачать';
	@override String get filesDropHere => 'Отпустите файл, чтобы прикрепить';
	@override String get filesEmpty => 'Пока нет прикреплённых файлов. Перетащите файл сюда или нажмите «Прикрепить файл».';
	@override String get filesOpen => 'Открыть в системной программе';
	@override String get filesOpenFailed => 'Не удалось открыть файл в системной программе';
	@override String get filesOpened => 'Файл открыт в системной программе';

	/// Formatted attachment file size in bytes ({bytes})
	@override String filesSizeBytes({required num bytes}) => '${bytes} Б';

	/// Formatted attachment file size in kilobytes ({size})
	@override String filesSizeKb({required String size}) => '${size} КБ';

	/// Formatted attachment file size in megabytes ({size})
	@override String filesSizeMb({required String size}) => '${size} МБ';

	@override String get filesTitle => 'Файлы и документы';
	@override String get filesUploading => 'Загрузка файла…';
	@override String get fillMissing => 'Дополнить данные…';

	/// Cancel button in Fill Missing Data modal
	@override String get fillMissingCancel => 'Отмена';

	@override String get fillMissingDone => 'Пустые поля дополнены из источника.';
	@override String get fillMissingHint => 'Заполнит только пустые поля из выбранного источника. Уже заполненное не изменится.';
	@override String get fillMissingRunning => 'Дополняю поля…';
	@override String get fillMissingSource => 'Источник';
	@override String get fillMissingSourcesFailed => 'Не удалось загрузить список источников.';
	@override String get fillMissingTitle => 'Дополнить данные';
	@override String get formatAnime => 'Аниме';
	@override String get formatBook => 'Книга';
	@override String get formatGame => 'Игра';
	@override String get formatLabel => 'Формат';
	@override String get formatManga => 'Манга';
	@override String get formatMovie => 'Фильм';
	@override String get formatSeries => 'Сериал';
	@override late final _Translations$detail$formats$ru formats = _Translations$detail$formats$ru._(_root);

	/// Sequence badge on a franchise timeline entry ({part})
	@override String franchisePart({required num part}) => 'Часть ${part}';

	@override String get franchisePrequel => 'Преквел';
	@override String get franchiseSequel => 'Сиквел';
	@override String get franchiseTitle => 'Франшиза и хронология';
	@override String get galleryCopyFailed => 'Не удалось скопировать картинку';
	@override String get galleryCopyImage => 'Скопировать картинку в буфер';
	@override String get galleryCopyUrl => 'Скопировать ссылку';
	@override String get galleryDelete => 'Удалить из галереи';
	@override String get galleryDeleteConfirm => 'Удалить этот скриншот из галереи?';

	/// Confirm button in gallery screenshot delete dialog
	@override String get galleryDeleteConfirmBtn => 'Удалить';

	@override String get galleryDeleteFailed => 'Не удалось удалить скриншот';
	@override String get galleryDeleted => 'Скриншот удалён';
	@override String get galleryDownloadFailed => 'Не удалось скачать изображение';
	@override String get galleryDownloadImage => 'Скачать изображение';
	@override String get galleryEmpty => 'Галерея пуста. Нажмите Ctrl+V, чтобы вставить скриншот из буфера обмена.';
	@override String get galleryImageCopied => 'Картинка скопирована в буфер обмена';
	@override String get galleryPasteHint => 'Совет: скриншот можно вставить прямо из буфера обмена — Ctrl+V';
	@override String get galleryReveal => 'Открыть файл в проводнике';
	@override String get galleryRevealFailed => 'Не удалось открыть папку в проводнике';
	@override String get galleryScreenshotAdded => 'Скриншот добавлен в галерею!';
	@override String get gallerySetCover => 'Сделать обложкой тайтла';
	@override String get gallerySetCoverDone => 'Обложка обновлена';
	@override String get gallerySetCoverFailed => 'Не удалось назначить обложку';
	@override String get galleryUpload => 'Загрузить картинку';
	@override String get galleryUploadFailed => 'Не удалось добавить скриншот';
	@override String get galleryUploading => 'Обработка скриншота…';
	@override String get galleryUrlCopied => 'Ссылка скопирована';
	@override String get galleryViewFull => 'Открыть в полном размере';
	@override String get genresLabel => 'Жанры';

	/// Overflow chip showing how many additional genres are hidden ({count})
	@override String genresMore({required num count}) => '+ ещё ${count}';

	@override String get groupAdaptations => 'Адаптации и Манга';
	@override String get groupMain => 'Основные истории (Сиквелы и Приквелы)';
	@override String get groupOthers => 'Рекапы и Другое';
	@override String get groupSpinoffs => 'Спин-оффы и Истории';
	@override String get hideSupporting => 'Скрыть второстепенных';
	@override String get historyTitle => 'Ваша история';
	@override String get hoursLabel => 'Время в игре';
	@override late final _Translations$detail$gameAchievements$ru gameAchievements = _Translations$detail$gameAchievements$ru._(_root);
	@override String get largeViewTooltip => 'Крупный вид';
	@override String get linkedSourcesAdd => 'Добавить';
	@override String get linkedSourcesAdded => 'Источник привязан';
	@override String get linkedSourcesEmpty => 'Привяжите MangaLib, AniList или другой источник, чтобы держать все записи о тайтле в одном месте.';

	/// Chip showing how many metadata fields were pulled from a linked source ({count})
	@override String linkedSourcesFieldsCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} поля',
		many: '${count} полей',
		one: '${count} поле',
		other: '${count} поля',
		zero: '${count} полей',
	);

	@override String get linkedSourcesIdLabel => 'ID или ссылка';
	@override String get linkedSourcesKinopoisk => 'Кинопоиск';
	@override String get linkedSourcesLink => 'Привязать';
	@override String get linkedSourcesLoadError => 'Не удалось загрузить источники';
	@override String get linkedSourcesMakePrimary => 'Сделать основным';
	@override String get linkedSourcesOpen => 'Открыть на сайте';
	@override String get linkedSourcesPrimarySource => 'Основной источник';

	/// Button to rebind a linked external source to another entry
	@override String get linkedSourcesRelink => 'Сменить';

	/// Button to unlink an external source from this title
	@override String get linkedSourcesRemove => 'Удалить';

	@override String get linkedSourcesSourceLabel => 'Источник';
	@override String get linkedSourcesTakenLabel => 'Взятые данные:';
	@override String get linkedSourcesTitle => 'Внешние источники';
	@override String get linkedSourcesUpdated => 'Источники обновлены';
	@override Map<String, String> get bookFormats => {
		'light_novel': 'Ранобэ',
		'web_novel': 'Веб-новелла',
		'graphic_novel': 'Графический роман',
		'comics': 'Комикс',
		'ebook': 'Электронная книга',
		'audiobook': 'Аудиокнига',
		'hardcover': 'Твёрдый переплёт',
		'paperback': 'Мягкий переплёт',
	};
	@override late final _Translations$detail$mangaFormats$ru mangaFormats = _Translations$detail$mangaFormats$ru._(_root);
	@override String get markFavorite => 'Добавить в избранное';
	@override String get markRead => 'Отметить как прочитано';
	@override String get markSeasonWatched => 'Отметить сезон';
	@override String get markVolumeComplete => 'Отметить том прочитанным';
	@override String get markWatched => 'Отметить просмотренной';
	@override String get metadataMergeKept => 'Пустые поля обновлены, ваши правки сохранены.';
	@override String get metadataUpdated => 'Метаданные обновлены.';
	@override String get minPerEp => 'мин. / эп.';
	@override String get minShort => 'мин.';

	/// Formatted episode runtime ({minutes})
	@override String minutesPerEpisodeValue({required num minutes}) => '${minutes} мин. / эп.';

	@override String get noRecommendations => 'Рекомендации отсутствуют.';
	@override String get noSynopsis => 'Описание отсутствует.';
	@override String get notFound => 'Тайтл не найден.';
	@override String get notesHint => 'Личные мысли, впечатления и черновик отзыва.';
	@override String get notesPlaceholder => 'У вас пока нет личных заметок по этому тайтлу. Нажмите, чтобы записать впечатления или черновик отзыва...';
	@override String get notesSaved => 'Заметки сохранены.';
	@override String get notesShort => 'Заметки';
	@override String get restoreNotes => 'Развернуть заметки';
	@override String get restoreQuotes => 'Развернуть цитаты';
	@override String get resizeQuotesNotes => 'Изменить ширину цитат и заметок';
	@override String get originalLanguage => 'Язык';
	@override String get originalTitle => 'Оригинальное название';
	@override String get overviewBadge => 'Обзор';

	/// Cancel button in Overwrite Confirm modal
	@override String get overwriteCancel => 'Отмена';

	@override String get overwriteFull => 'Перезаписать всё из источника';
	@override String get overwriteHint => 'Что сделать с данными, которые вы изменяли вручную?';
	@override String get overwriteSafe => 'Обновить только пустые (сохранить мои правки)';
	@override String get overwriteTitle => 'Обнаружены ваши ручные изменения';
	@override String get pagesLabel => 'Страницы';
	@override String get platformNotSelected => 'Не выбрана';
	@override String get playLocationLabel => 'Место прохождения';
	@override String get playLocationPlaceholder => 'Выбрать или ввести';
	@override String get playLocationPiratedCopy => 'Пиратская копия';
	@override late final _Translations$detail$previewModal$ru previewModal = _Translations$detail$previewModal$ru._(_root);
	@override String get progressShort => 'Прогресс';
	@override String get progressTitle => 'Ваш прогресс';
	@override String get progressUnsupported => 'Для этого типа прогресс не ведётся.';

	/// Label for the selected external provider in source details
	@override String get providerLabel => 'Провайдер';

	@override String get quickFacts => 'Быстрые факты';
	@override String get quotesAdd => 'Добавить цитату';
	@override String get quotesCancel => 'Отмена';
	@override String get quotesContextPlaceholder => 'Страница или глава (напр. стр. 84)';

	/// Delete button on a quote item
	@override String get quotesDelete => 'Удалить';

	/// Confirm button in quote delete dialog
	@override String get quotesDeleteConfirmBtn => 'Удалить';

	@override String get quotesEmpty => 'У вас пока нет сохранённых цитат. Нажмите +, чтобы выписать любимый отрывок из книги.';
	@override String get quotesPlaceholder => 'Введите цитату или запоминающийся отрывок...';
	@override String get quotesSave => 'Сохранить цитату';
	@override String get quotesShort => 'Цитаты';
	@override String get quotesTitle => 'Цитаты и выписки';

	/// Button opening the rating popover on the detail sidebar
	@override String get rateButton => 'Оценить';

	/// Formatted 10-point rating display ({score})
	@override String ratingValue({required num score}) => '${score} / 10';

	@override String get readMore => 'Читать далее';
	@override String get readingFormatLabel => 'Формат чтения';

	/// Preset reading format chips shown in the detail sidebar
	@override List<String> get readingFormatPresets => [
		'Электронная',
		'Печатная',
		'Аудиокнига',
	];

	@override String get relatedEmpty => 'Этот тайтл не входит ни в одну франшизу.';
	@override String get relatedMissingTitle => 'Название';
	@override String get relatedUnknownTitle => 'Неизвестно';
	@override late final _Translations$detail$relatedPreview$ru relatedPreview = _Translations$detail$relatedPreview$ru._(_root);
	@override String get relatedSubtitle => 'Связанные части франшизы, сиквелы, спин-оффы и адаптации';
	@override String get relatedTitle => 'Связанные тайтлы';
	@override late final _Translations$detail$relations$ru relations = _Translations$detail$relations$ru._(_root);
	@override String get releaseDateLabel => 'Дата релиза';
	@override late final _Translations$detail$releaseStatuses$ru releaseStatuses = _Translations$detail$releaseStatuses$ru._(_root);
	@override String get resetSeason => 'Сбросить сезон';
	@override String get roleMain => 'Главный';
	@override String get roleSupporting => 'Второстепенный';
	@override String get romajiTitle => 'Название на ромадзи';
	@override String get saveCriteriaOnly => 'Только критерии';

	/// Submit button showing the calculated average score ({score})
	@override String saveDetailedScore({required num score}) => 'Сохранить (${score} ★)';

	@override String get saveNotes => 'Сохранить заметки';

	/// Toggle label to display the original untranslated synopsis
	@override String get showOriginal => 'Оригинал';

	@override String get showSupporting => 'Показать второстепенных';
	@override String get sortAsc => 'С начала';
	@override String get sortDesc => 'С конца';

	/// Metadata row label for the primary external data provider
	@override String get source => 'Источник данных';

	/// Accessibility label for rating star button {score}
	@override String starAria({required num score}) => 'Поставить оценку ${score}';

	@override String get startDateLabel => 'Дата начала';
	@override String get startedLabel => 'Начало';
	@override String get statusAnnounced => 'Анонс';
	@override String get statusFinished => 'Завершён';
	@override String get statusOngoing => 'Онгоинг';

	/// Status row or toast showing {status}
	@override String statusWithValue({required String status}) => 'Статус: ${status}';

	@override String get synopsisTitle => 'Синопсис';
	@override String get tabEpisodes => 'Эпизоды';
	@override String get tabGallery => 'Галерея';
	@override String get tabOverview => 'Обзор';
	@override String get tabRecommendations => 'Рекомендации';
	@override String get tabRelatedMedia => 'Связанное';
	@override String get tabVolumes => 'Тома';
	@override String get tagsLabel => 'Теги';
	@override String get trailerNotFound => 'Трейлер не найден';
	@override String get trailerAgeRestriction => 'У видео есть возрастное ограничение';
	@override String get trailerPlaybackFailed => 'Не удалось загрузить трейлер';
	@override String get trailerOpenBrowser => 'Открыть в браузере';
	@override String get trailerTitle => 'Трейлер';

	/// Button to translate the synopsis into the UI language
	@override String get translate => 'Перевести';

	@override String get translating => 'Перевод…';
	@override String get unmarkFavorite => 'Убрать из избранного';

	/// Button to unmark a book/manga as completed
	@override String get unmarkRead => 'Отменить отметку';

	/// Button to unmark a movie/show as watched
	@override String get unwatchAction => 'Отменить просмотр';

	@override String get updateMetadata => 'Обновить метаданные';
	@override String get updatingMetadata => 'Обновление…';
	@override String get userScoreLabel => 'Ваша оценка';
	@override String get viewGrid => 'Сетка';
	@override String get viewGrouped => 'По группам';
	@override String get viewTimeline => 'Хронология';
	@override String get voiceActorsTitle => 'Актёры озвучки (сэйю)';
	@override String get voiceStudioLabel => 'Студия озвучки';

	/// Preset voice/dub studio suggestions for anime titles
	@override List<String> get voiceStudioPresetsAnime => [
		'AniLibria',
		'Студийная Банда',
		'AniDUB',
		'Оригинал',
		'Субтитры',
		'HDRezka',
	];

	/// Preset voice/dub studio suggestions for live-action TV shows
	@override List<String> get voiceStudioPresetsOther => [
		'Netflix',
		'Кинопоиск',
		'HDRezka',
		'LostFilm',
		'Оригинал',
		'Субтитры',
		'Amazon Prime Video',
	];

	@override String get volumeLabel => 'Текущий том';
	@override String get volumeProgress => 'Прогресс тома';
	@override String get volumesLabel => 'Тома';

	/// Volumes summary badge in external detail preview ({count})
	@override String volumesWithCount({required num count}) => 'Тома: ${count}';

	/// Number of user votes backing an external rating ({count})
	@override String votes({required num count}) => 'Голосов: ${count}';

	@override String get watchAction => 'Отметить как просмотрено';
	@override String get watchedOnLabel => 'Где смотрено';
	@override String get watchedOnPlaceholder => 'Выберите или введите';
	@override String get yourNotes => 'Ваши заметки и мысли';
	@override String get yourRating => 'Ваша личная оценка';

	/// Tooltip showing user score ({score})
	@override String yourRatingWithScore({required num score}) => 'Ваша личная оценка: ${score}';
}

// Path: detailFlow
class _Translations$detailFlow$ru extends Translations$detailFlow$en {
	_Translations$detailFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get galleryActions => 'Действия со скриншотом';
	@override String get metadataQueued => 'Обновление метаданных в очереди';
	@override String get reloadFailed => 'Не удалось загрузить обновлённую карточку';
}

// Path: detailModal
class _Translations$detailModal$ru extends Translations$detailModal$en {
	_Translations$detailModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get author => 'Автор';
	@override String get dateEmpty => '—';
	@override String get delete => 'Удалить';
	@override String get director => 'Режиссёр';
	@override String get edit => 'Редактировать';
	@override String get finishedAt => 'Завершение';
	@override String get network => 'Сеть';
	@override String get platform => 'Платформа';
	@override String get scoreEmpty => 'Без оценки';
	@override String get startedAt => 'Начало';
	@override String get studio => 'Студия';
	@override String get typeLabel => 'Тип';
	@override String get valueEmpty => '—';
}

// Path: detailedScore
class _Translations$detailedScore$ru extends Translations$detailedScore$en {
	_Translations$detailedScore$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get gameplay => 'Геймплей';
	@override String get storyAndLore => 'Сюжет и мир';
	@override String get visualsAndArt => 'Графика и арт';
	@override String get musicAndSound => 'Музыка и звук';
	@override String get enjoyment => 'Удовольствие';
	@override String get story => 'Сюжет';
	@override String get characters => 'Персонажи';
	@override String get writingStyle => 'Слог и стиль';
	@override String get pacing => 'Динамика';
	@override String get impact => 'Впечатление';
	@override String get art => 'Рисовка';
	@override String get atmosphere => 'Атмосфера';
	@override String get visuals => 'Визуал';
	@override String get soundAndSoundtrack => 'Звук и ОСТ';
	@override String clearCriterion({required String criterion}) => 'Очистить ${criterion}';
}

// Path: dropReason
class _Translations$dropReason$ru extends Translations$dropReason$en {
	_Translations$dropReason$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get badgePrefix => 'Причина: ';
	@override String get changeReason => 'Изменить причину';
	@override String get deleteReason => 'Удалить причину';
	@override String get modalTitle => 'Почему вы решили бросить?';
	@override String get notesPlaceholder => 'Короткая заметка (опционально)...';
	@override String get reasonLabel => 'Причина';
	@override late final _Translations$dropReason$reasons$ru reasons = _Translations$dropReason$reasons$ru._(_root);
	@override String get save => 'Сохранить';
	@override String get skip => 'Пропустить';
}

// Path: editWorkspace
class _Translations$editWorkspace$ru extends Translations$editWorkspace$en {
	_Translations$editWorkspace$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get resetLayout => 'Сбросить раскладку';
}

// Path: editorFlow
class _Translations$editorFlow$ru extends Translations$editorFlow$en {
	_Translations$editorFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get tags => 'Теги';
	@override String get tagsHint => 'Разделяйте теги запятыми или переносами строк.';
	@override String get tagsLines => 'По одному тегу на строку. Запятые входят в состав этих тегов.';
}

// Path: episodes
class _Translations$episodes$ru extends Translations$episodes$en {
	_Translations$episodes$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Cancel button when confirming episode progress reset
	@override String get cancelReset => 'Отмена';

	@override String get confirmReset => 'Точно сбросить?';

	/// Episode list filter showing both watched and unwatched episodes
	@override String get filterAll => 'Все';

	@override String get filterUnwatched => 'Не просмотрены';
	@override String get filterWatched => 'Просмотрены';

	/// Button to mark all episodes in a show as watched
	@override String get markAll => 'Всё';

	@override String get markSeason => 'Отметить сезон';
	@override String get markUpTo => 'все до этой';
	@override String get nextBadge => 'Следующая';
	@override String get noEpisodes => 'Список серий недоступен';

	/// Pace label before episodes-per-day badge
	@override String get paceLabelColon => 'Темп:';

	@override String get perDay => 'эп./день';
	@override String get resetAll => 'Сбросить всё';

	/// Header above the seasons list showing total number of seasons ({n})
	@override String seriesHeading({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Сериал · ${n} сезона',
		many: 'Сериал · ${n} сезонов',
		one: 'Сериал · ${n} сезон',
		other: 'Сериал · ${n} сезона',
		zero: 'Сериал · ${n} сезонов',
	);

	@override String get sortNewFirst => 'Сначала новые';
	@override String get sortOldFirst => 'Сначала старые';
	@override String get sortTitle => 'Порядок серий';
	@override String get titlePrefixPattern => '^(?:Episode|Ep\\.?|Серия|Эпизод)\\s*\\d+\\s*[-–—:.]\\s*';

	/// Total episode suffix next to watched counter ({total})
	@override String totalEpProgress({required int total}) => '  / ${total} эп.';

	@override String get unmarkSeason => 'Снять сезон';
}

// Path: errors
class _Translations$errors$ru extends Translations$errors$en {
	_Translations$errors$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get connectionError => 'Не удалось подключиться к локальному серверу Tsundoku.';
	@override String get connectionTimeout => 'Превышено время ожидания подключения к серверу.';
	@override String get forbidden => 'Недостаточно прав токена';
	@override String get receiveTimeout => 'Сервер не успел завершить операцию вовремя. Попробуйте повторить запрос или выбрать меньше сайтов.';
	@override String get requestCancelled => 'Запрос был отменён.';
	@override String get requestFailed => 'Не удалось выполнить запрос.';
	@override String get coverBlurUnavailable => 'Обновите подключённый сервер Tsundoku, чтобы включить размытие обложек.';
	@override String get unexpected => 'Произошла непредвиденная ошибка.';
	@override String get invalidJsonc => 'Файл не является корректным JSON/JSONC.';
}

// Path: franchise
class _Translations$franchise$ru extends Translations$franchise$en {
	_Translations$franchise$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get editGrouping => 'Изменить группировку';
	@override String get ungroup => 'Разгруппировать всё';
	@override String get ungroupConfirm => 'Разгруппировать все тайтлы?';
	@override String get ungroupHint => 'Тайтлы вернутся в библиотеку с прогрессом, оценками, заметками и файлами.';
	@override String get loadingFailed => 'Не удалось загрузить франшизу';
	@override String get markPrimaryCover => 'Сделать обложкой группы';
	@override String get primaryCover => 'Главная';
	@override String get expandAll => 'Развернуть всё';
	@override String get collapseAll => 'Свернуть всё';
	@override String get allParts => 'Все';
	@override String get characteristics => 'Характеристики';
	@override String partCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: '${count} часть',
		few: '${count} части',
		many: '${count} частей',
		other: '${count} части',
	);
	@override String get progressTitle => 'Прогресс группы';
	@override String get progressUnits => 'Единицы прогресса';
	@override String get titles => 'Тайтлы';
	@override String get hours => 'Часы';
	@override String membersCompleted({required int current, required int total}) => 'Завершено ${current} из ${total}';
	@override String get timeSpent => 'Затраченное время';
	@override String decreaseProgress({required String title}) => 'Уменьшить прогресс — ${title}';
	@override String increaseProgress({required String title}) => 'Увеличить прогресс — ${title}';
	@override String get startedAt => 'Дата начала';
	@override String get completedAt => 'Дата завершения';
	@override String get releaseStatus => 'Статус выхода';
	@override String get authors => 'Авторы';
	@override String get staff => 'Команда';
	@override String get cast => 'Актёры';
	@override String get people => 'Авторы и команда';
	@override String get ratings => 'Оценки';
	@override String get averageRatings => 'Средние оценки группы';
	@override String get memberRatings => 'Оценки по частям';
	@override String get userAverage => 'Средняя личная оценка';
	@override String get userOverride => 'Личная оценка группы';
	@override String get addNote => 'Добавить заметку';
	@override String get editNote => 'Редактировать заметку';
	@override String get deleteNote => 'Удалить заметку этого тайтла?';
	@override String get editQuote => 'Редактировать цитату';
	@override String get deleteQuote => 'Удалить цитату этого тайтла?';
	@override String get chooseMember => 'Выберите тайтл';
	@override String get addRecommendation => 'Добавить во франшизу';
	@override String get blacklistRecommendation => 'Больше не предлагать тайтл';
	@override String get noGallery => 'У тайтлов пока нет изображений';
	@override String get noFiles => 'У тайтлов пока нет файлов';
}

// Path: franchiseDialog
class _Translations$franchiseDialog$ru extends Translations$franchiseDialog$en {
	_Translations$franchiseDialog$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get manualTitle => 'Объединить в группу';
	@override String get editTitle => 'Редактировать группу';
	@override String get newGroup => 'Новая группа';
	@override String get existingGroup => 'Существующая группа';
	@override String get groupTitle => 'Название группы';
	@override String get searchItems => 'Поиск по библиотеке';
	@override String get searchGroups => 'Поиск по группам';
	@override String get recommendedMatches => 'Рекомендуемые совпадения';
	@override String get allTitles => 'Все тайтлы';
	@override String get noItems => 'Подходящих тайтлов без группы нет.';
	@override String get noGroups => 'Подходящих групп нет.';
	@override String get createGroup => 'Создать группу';
	@override String createGroupWithCount({required int count}) => 'Создать группу (${count})';
	@override String get addToGroup => 'Добавить в группу';
	@override String get addMembers => 'Добавить тайтлы';
	@override String get removeMember => 'Убрать из группы';
	@override String get reorderMember => 'Перетащите для изменения порядка';
	@override String get fewMembers => 'В группе останется меньше двух тайтлов. Разгруппируйте её, чтобы вернуть все тайтлы в библиотеку.';
	@override String get ungroup => 'Разгруппировать';
}

// Path: franchiseNavigation
class _Translations$franchiseNavigation$ru extends Translations$franchiseNavigation$en {
	_Translations$franchiseNavigation$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get groupTitle => 'Группа франшизы';
	@override String memberCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: '${count} участник',
		few: '${count} участника',
		many: '${count} участников',
		other: '${count} участника',
	);
	@override String inGroup({required Object title}) => 'В группе «${title}»';
	@override String partOfGroup({required Object title}) => 'Часть группы «${title}»';
	@override String get manualGrouping => 'Объединить в группу…';
	@override String get libraryResults => 'Медиатека';
	@override String get activityDate => 'Последняя активность';
}

// Path: genres
class _Translations$genres$ru extends Translations$genres$en {
	_Translations$genres$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override Map<String, String> get genres => {
		'action': 'Боевик',
		'adventure': 'Приключения',
		'animals': 'Животные',
		'animation': 'Анимация',
		'anime': 'Аниме',
		'arcade': 'Аркада',
		'art_and_design': 'Искусство и дизайн',
		'biography': 'Биография',
		'board_and_card': 'Настольные и карточные',
		'book': 'Книга',
		'boys_love': 'Яой',
		'business_economics': 'Бизнес и экономика',
		'casual': 'Казуальная',
		'classic': 'Классика',
		'comedy': 'Комедия',
		'comics': 'Комикс',
		'crime': 'Криминал',
		'cyberpunk': 'Киберпанк',
		'dark_fantasy': 'Тёмное фэнтези',
		'demons': 'Демоны',
		'detective': 'Сыщик',
		'documentary': 'Документальное',
		'donghua': 'Дунхуа',
		'doujinshi': 'Додзинси',
		'drama': 'Драма',
		'early_access': 'Ранний доступ',
		'ecchi': 'Этти',
		'education': 'Образование',
		'erotica': 'Эротика',
		'fairy_tale': 'Сказка',
		'family': 'Семейное',
		'fantasy': 'Фэнтези',
		'fighting': 'Файтинг',
		'film_noir': 'Фильм-нуар',
		'folklore': 'Фольклор',
		'free_to_play': 'Бесплатные',
		'game_show': 'Игровое шоу',
		'gender_bender': 'Смена пола',
		'girls_love': 'Юри',
		'gore': 'Жестокость',
		'gourmet': 'Кулинария',
		'graphic_novel': 'Графический роман',
		'gun_fu': 'Ган-фу',
		'harem': 'Гарем',
		'hentai': 'Хентай',
		'historical': 'Историческое',
		'horror': 'Ужасы',
		'indie': 'Инди',
		'isekai': 'Исекай',
		'josei': 'Дзёсэй',
		'kids': 'Детский',
		'light_novel': 'Ранобэ',
		'mahou_shoujo': 'Махо-сёдзё',
		'manga': 'Манга',
		'manhua': 'Маньхуа',
		'manhwa': 'Манхва',
		'martial_arts': 'Боевые искусства',
		'mecha': 'Меха',
		'medical': 'Медицина',
		'military': 'Милитари',
		'mmo': 'ММО',
		'music': 'Музыка',
		'mystery': 'Детектив',
		'news': 'Новости',
		'one_shot': 'Ваншот',
		'parody': 'Пародия',
		'philosophical': 'Философское',
		'platformer': 'Платформер',
		'poetry': 'Поэзия',
		'political': 'Политика',
		'post_apocalypse': 'Постапокалиптика',
		'programming_it': 'Программирование',
		'psychological': 'Психологическое',
		'puzzle': 'Головоломка',
		'racing': 'Гонки',
		'reality_tv': 'Реалити-шоу',
		'religion': 'Религия',
		'roguelike': 'Рогалик',
		'romance': 'Романтика',
		'rpg': 'Ролевая игра',
		'sandbox': 'Песочница',
		'school': 'Школа',
		'sci_fi': 'Фантастика',
		'science': 'Наука',
		'seinen': 'Сэйнэн',
		'self_help': 'Саморазвитие',
		'shooter': 'Шутер',
		'short': 'Короткометражка',
		'shoujo': 'Сёдзё',
		'shounen': 'Сёнэн',
		'simulation': 'Симулятор',
		'slice_of_life': 'Повседневность',
		'space': 'Космос',
		'space_opera': 'Космоопера',
		'sports': 'Спорт',
		'steampunk': 'Стимпанк',
		'strategy': 'Стратегия',
		'superhero': 'Супергерои',
		'supernatural': 'Сверхъестественное',
		'survival': 'Выживание',
		'talk_show': 'Ток-шоу',
		'thriller': 'Триллер',
		'time_travel': 'Путешествия во времени',
		'tv_movie': 'ТВ-фильм',
		'urban_fantasy': 'Городское фэнтези',
		'utilities_software': 'Утилиты',
		'vampire': 'Вампиры',
		'visual_novel': 'Визуальная новелла',
		'war': 'Военное',
		'web_comic': 'Веб-комикс',
		'webtoon': 'Вебтун',
		'western': 'Вестерн',
		'work_life': 'Работа',
		'zombies': 'Зомби',
	};
}

// Path: goalCycles
class _Translations$goalCycles$ru extends Translations$goalCycles$en {
	_Translations$goalCycles$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get metric => 'Что учитывать для цели';
	@override String get current => 'Тайтлы со статусом «Завершено»';
	@override String get unique => 'Уникальные тайтлы за год';
	@override String get all => 'Все завершения, включая повторы';
	@override String get dated => 'Учитываются только известные даты завершения за выбранный год. Годы выпуска необязательны.';
	@override String get unsupported => 'Обновите сервер, чтобы учитывать повторы в целях.';
	@override String get previewFailed => 'Не удалось рассчитать прогресс. Изменения не сохранены.';
	@override String credit({required num year, required num count}) => 'Начальный прогресс за ${year} год — ${count}. Создать цель?';
	@override String compare({required num previous, required num year, required num count}) => 'Сейчас зачтено ${previous}. По новым правилам за ${year} год будет зачтено ${count}. Сохранить изменения?';
}

// Path: goals
class _Translations$goals$ru extends Translations$goals$en {
	_Translations$goals$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get completedBadge => 'Выполнено';

	/// Confirm button when deleting a goal
	@override String get confirmDeleteBtn => 'Удалить';

	@override String get createGoal => 'Новая цель';

	/// Confirmation prompt before deleting goal {title}
	@override String deleteConfirm({required String title}) => 'Удалить цель «${title}»?';

	@override String get deleteGoal => 'Удалить цель';
	@override String get deleted => 'Цель удалена';
	@override String get empty => 'На этот год целей пока нет — создайте первую!';
	@override String get finishHint => 'Завершайте тайтлы — прогресс обновится сам';
	@override String get loadFailed => 'Не удалось загрузить цели';
	@override late final _Translations$goals$modal$ru modal = _Translations$goals$modal$ru._(_root);
	@override String get noMatches => 'Пока ни одного тайтла в зачёте';
	@override String get overallProgress => 'Общий прогресс';

	/// Aggregated progress across all goals: {current} of {target} steps ({percent}%)
	@override String stepsSummary({required num current, required num target, required num percent}) => 'Всего шагов: ${current} из ${target} (${percent}%)';

	/// Header summary showing {done} completed out of {total} goals
	@override String summaryOf({required num total, required num done}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total,
		few: 'Выполнено ${done} из ${total} целей',
		many: 'Выполнено ${done} из ${total} целей',
		one: 'Выполнено ${done} из ${total} цели',
		other: 'Выполнено ${done} из ${total} целей',
		zero: 'Выполнено ${done} из ${total} целей',
	);

	@override String get yearLabel => 'Год';
}

// Path: goalsFlow
class _Translations$goalsFlow$ru extends Translations$goalsFlow$en {
	_Translations$goalsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get chooseYear => 'Выбрать год';
	@override String get invalidYear => 'Укажите год от 1900 до 2200.';
	@override String get invalidTarget => 'Укажите целевое число от 1 до 100 000.';
	@override String get edit => 'Изменить цель';
	@override String get failed => 'Не удалось сохранить изменения.';
	@override String get unsupported => 'Сервер не поддерживает изменение целей. Обновите сервер и повторите попытку.';
	@override String get missing => 'Цель не найдена. Обновите список целей.';
	@override String get from => 'Год выхода от';
	@override String get to => 'Год выхода до';
	@override String get conditions => 'Год цели определяет, когда завершён тайтл. Годы выхода можно не указывать.';
	@override String get extra => 'Остальные условия отбора сохранятся.';
	@override String get range => 'Укажите годы выхода от 1 до 9999 в порядке возрастания.';
}

// Path: gridFlow
class _Translations$gridFlow$ru extends Translations$gridFlow$en {
	_Translations$gridFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get emptyLibrary => 'В библиотеке пока нет тайтлов';
	@override String get findTitle => 'Найти тайтл';
	@override String get importTitles => 'Импортировать';
	@override String get clearFilters => 'Сбросить фильтры';
	@override String get chapterPaceUnknown => 'Время на главу неизвестно';
	@override String unknownCount({required int count}) => 'Без оценки времени на главу — ${count}';
}

// Path: grouping
class _Translations$grouping$ru extends Translations$grouping$en {
	_Translations$grouping$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Grouping selector option meaning no grouping is applied
	@override String get all => 'Все';

	@override String get byFranchise => 'По франшизе';
	@override String get byStatus => 'По статусу';
	@override String get label => 'Группировка';
	@override String get noFranchise => 'Без франшизы';
}

// Path: header
class _Translations$header$ru extends Translations$header$en {
	_Translations$header$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get addButton => 'Добавить';
	@override String get description => 'Личный трекер игр, фильмов, книг и сериалов';

	/// Tooltip for the power/exit button in the top app bar
	@override String get exit => 'Выход / Управление работой';

	@override String get language => 'Язык интерфейса';
	@override String get offlineBadgeText => 'Офлайн';
	@override String get offlineBadgeTooltip => 'Включён офлайн-режим: внешние сети заблокированы, поиск идёт только по локальным базам';
	@override String get searchButton => 'Поиск тайтлов';
	@override String get searchTooltip => 'Поиск тайтлов — Ctrl+K';
	@override String get updatingData => 'Обновление данных...';
}

// Path: holdToDelete
class _Translations$holdToDelete$ru extends Translations$holdToDelete$en {
	_Translations$holdToDelete$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get deleting => 'Удаление…';
	@override String get hint => 'Удерживайте 1 сек';
}

// Path: home
class _Translations$home$ru extends Translations$home$en {
	_Translations$home$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get allCategories => 'Все категории';
	@override String get categories => 'Категории';
	@override String get groupByStatus => 'По статусу';
	@override String get groupByType => 'По типу медиа';
	@override String get groupNone => 'Без группировки';
	@override String get grouping => 'Группировка';
	@override String get showAllRows => 'Показать все (сейчас до 6 рядов)';
	@override String get limitToSixRows => 'Ограничить до 6 рядов';
	@override String get randomEmpty => 'Нет тайтлов для выбора — измените фильтры';
	@override String get randomPick => 'Случайный тайтл';

	/// Toast announcing the randomly picked backlog title {title}
	@override String randomPickToast({required String title}) => 'Выбор пал на: ${title} 🎲';

	@override String get resetFilters => 'Сбросить фильтры';
	@override String get searchPlaceholder => 'Поиск на главной...';
}

// Path: iconFlow
class _Translations$iconFlow$ru extends Translations$iconFlow$en {
	_Translations$iconFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get desktopIconTitle => 'Иконка окна на компьютере';
	@override String get desktopIconDescription => 'Выберите иконку окна Tsundoku для Windows и Linux. Значок приложения на Android останется прежним.';
}

// Path: importModal
class _Translations$importModal$ru extends Translations$importModal$en {
	_Translations$importModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get addToList => 'Добавить импортированные тайтлы в список';
	@override String get anilistFileTab => 'Загрузить JSON-файл';
	@override String get anilistProfileTab => 'По никнейму профиля';
	@override String get anilistUsername => 'Никнейм AniList';
	@override String get anilistUsernameError => 'Введите никнейм пользователя AniList.';
	@override String get anilistUsernamePlaceholder => 'Например, Mai-kun';
	@override String get animeLibSub => 'Аниме';
	@override String get anixartFavoritesCheckbox => 'Создать кастомный список «Избранное» для избранных тайтлов';
	@override String get anixartUnwatchingStatusLabel => 'Статус для тайтлов с пометкой "Не смотрю" (только в Избранном)';
	@override String get bookmarkletButton => 'Кнопка-букмарклет для браузера';
	@override String get bookmarkletButtonText => '📥 Tsundoku Импорт (перетащите в закладки)';
	@override String get bookmarkletDragAlert => '📌 Перетащите эту кнопку мышкой на панель закладок браузера (Ctrl+Shift+B)!\n\nИли нажмите «Скопировать ссылку букмарклета» справа и создайте закладку вручную.';
	@override String get bookmarkletDragHint => '← зажмите и потяните на панель закладок';
	@override String get bookmarkletDragTooltip => 'Зажмите и перетащите на панель закладок браузера (Ctrl+Shift+B)';
	@override String get bookmarkletInstruction => 'Перетащите эту кнопку на панель закладок вашего браузера';
	@override String get bookmarkletInstructionSuffix => '. Затем откройте любую страницу MangaLib, AnimeLib или RanobeLib и просто кликните по закладке!';
	@override String get changeFile => 'Сменить файл';
	@override String get checkProfile => 'Проверить';
	@override String get chooseListError => 'Выберите список.';
	@override String get clipboardEmpty => 'Буфер обмена пуст. Сначала скопируйте скрипт, выполните его в консоли любого Lib-сайта, а затем нажмите эту кнопку.';
	@override String get clipboardNoJson => 'В буфере обмена нет JSON данных закладок. Убедитесь, что скрипт в консоли завершил сбор.';
	@override String get clipboardUnavailable => 'Буфер обмена недоступен в вашем браузере. Выберите способ «Файл» и загрузите сохраненный tsundoku-sociallib.json.';

	/// Close button on the import modal/panel
	@override String get close => 'Закрыть';

	@override String get collectViaScript => 'Собрать закладки через скрипт браузера (100% обход Cloudflare)';
	@override String get completed => 'Прочитано';
	@override String get continueImport => 'Продолжить импорт';
	@override String get copyBookmarkletFailed => 'Не удалось скопировать букмарклет в буфер обмена';
	@override String get copyBookmarkletLink => 'Скопировать ссылку букмарклета';
	@override String get copyCollectorScript => 'Скопировать скрипт сбора';
	@override String get copyScriptFailed => 'Не удалось скопировать скрипт в буфер обмена';
	@override String get copyTemplate => 'Скопировать пример JSON';

	/// Title count badge next to a custom SocialLib folder ({count})
	@override String customFolderCountLabel({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} тайтла',
		many: '${count} тайтлов',
		one: '${count} тайтл',
		other: '${count} тайтла',
		zero: '${count} тайтлов',
	);

	@override String get customFolderDefaultName => 'Пользовательская папка';
	@override String get customFolders => 'Пользовательские папки';

	/// Checkbox label to create a list named {folder} for imported titles
	@override String customFoldersCreateListFor({required String folder}) => 'Создать список «${folder}» в Tsundoku и добавить туда эти тайтлы';

	@override String get customFoldersCreateLists => 'Создать такие же списки в Tsundoku и добавить туда эти тайтлы';
	@override String get customFoldersExplanation => 'В импорте найдены тайтлы из пользовательских папок SocialLib. Выберите статус и настройки создания списков для каждой папки:';
	@override String get customFoldersStatusLabel => 'Статус в медиатеке';
	@override String get customFoldersTitle => 'Настройка пользовательских списков';
	@override String get customTitle => 'Свой файл';

	/// Default placeholder name for a new list imported from {provider}
	@override String defaultList({required String provider}) => 'Импорт ${provider}';

	@override String get description => 'Перенесите прогресс, оценки и списки из популярных сервисов или своих файлов.';
	@override String get downloadBookmarksDump => '💾 Скачать копию закладок (.json)';
	@override String get dropFile => 'Перетащите файл сюда или нажмите для выбора';
	@override String get dropped => 'Брошено';
	@override String get droppedRemoved => 'Брошено / Удалено';

	/// Summary line listing duplicate titles skipped during import ({titles})
	@override String duplicatesWithTitles({required String titles}) => 'Дубликаты: ${titles}';

	@override String get existingList => 'В существующий список';
	@override String get failed => 'Не удалось выполнить импорт.';
	@override String get favorites => 'Любимые';
	@override String get fileJsonCsv => 'Файл .json / .csv';
	@override String get fileLabel => 'Файл или профиль';
	@override String get fileSelected => 'Файл выбран';

	/// Hint line listing accepted file extensions ({formats})
	@override String formats({required String formats}) => 'Поддерживаемые форматы: ${formats}';

	@override String get helpAnilist => 'Введите никнейм профиля AniList — списки загрузятся через публичный API.';
	@override String get helpAnixart => 'Экспортируйте закладки из мобильного приложения Anixart в формате CSV и загрузите файл сюда.';
	@override String get helpCustom => 'Импортируйте собственный JSON или CSV с колонками: title, type, status, score, progress, totalCount, author / studio / director, releaseYear.';
	@override String get helpGoodreads => 'Goodreads: My Books → Import and Export → Export Library.';
	@override String get helpLetterboxd => 'Letterboxd: Settings → Data → Export your data (diary.csv / watched.csv / ratings.csv).';
	@override String get helpMal => 'MyAnimeList: Profile → Anime List / Manga List → Export. Поддерживаются XML и JSON.';
	@override String get helpMangalib => 'Быстрый импорт закладок всей экосистемы SocialLib (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib)';
	@override String get helpShikimori => 'Shikimori: экспорт списка из профиля в XML или JSON.';
	@override String get helpSteam => 'Профиль и игры должны быть открыты. Steam Web API key можно получить здесь.';
	@override String get hentaiLibSub => '18+';
	@override String get hideTemplate => 'Скрыть пример шаблона';
	@override String get import => 'Импортировать';
	@override String get importAnother => 'Импортировать ещё';
	@override String get imported => 'Успешно импортировано';
	@override String get importing => 'Импорт…';
	@override String get importingStatus => 'Импортируем...';
	@override String get instantCollector => 'Мгновенный сборщик закладок';
	@override String get instantCollectorDesc => 'Обходит ограничения Cloudflare, моментально извлекая закладки со всех выбранных сайтов Lib с прогрессом, оценками и статусами.';
	@override String get instantCollectorTitle => 'Сбор закладок за 1 секунду прямо из браузера';
	@override String get invalidFile => 'Формат файла не поддерживается для этого источника.';
	@override String get linkCopied => 'Ссылка скопирована!';
	@override String get listNameError => 'Введите название нового списка.';
	@override String get listsToImport => 'Какие списки импортировать';
	@override String get mangaLibSub => 'Манга';
	@override late final _Translations$importModal$mangalibAuth$ru mangalibAuth = _Translations$importModal$mangalibAuth$ru._(_root);
	@override String get newList => 'Создать новый список';
	@override String get newListName => 'Название нового списка';
	@override String get jsonFile => 'Файл JSON';
	@override String get openJobs => 'Открыть задачи';
	@override String get onHoldWaiting => 'Отложено / Жду';
	@override String get oneClickNoF12 => '1 клик без F12';
	@override String get openList => 'Перейти в список';
	@override String get options => '3. Настройки импорта';
	@override String get optionsTitle => 'Опции импорта';
	@override String get pasteAndImport => 'Вставить из буфера и импортировать';
	@override String get pasteBookmarks => 'Вставить JSON с закладками';
	@override String get pasteBookmarksHint => 'Вставьте содержимое файла с закладками SocialLib';
	@override String get planned => 'В планах';
	@override String get profileValid => 'Формат SteamID64 или профиля корректен.';
	@override String get ranobeLibSub => 'Ранобэ / Книги';
	@override String get reading => 'Читаю';
	@override String get readingWatching => 'Читаю / Смотрю';
	@override String get recommended => 'Рекомендуется';
	@override String get saveSteamKey => 'Сохранить ключ в настройках';
	@override String get scriptCopied => 'Скрипт скопирован!';
	@override String get selectFileError => 'Выберите файл для импорта.';
	@override String get selectList => 'Выберите список…';

	/// Selection counter showing {selected} chosen out of {total} items
	@override String selectedOf({required num selected, required num total}) => 'Выбрано: ${selected} из ${total}';

	@override String get showTemplate => 'Показать пример шаблона';
	@override String get skipDuplicates => 'Пропускать уже существующие тайтлы';
	@override String get skipped => 'Пропущено дубликатов';
	@override String get clarificationCard => 'Требуют уточнения';
	@override String get openCard => 'Открыть карточку';
	@override String get openClarify => 'В «Уточнить»';
	@override String get emptyCategoryList => 'Нет тайтлов в этой категории.';
	@override String alreadyInLibraryPercent({required String title, required num percent}) => 'уже в библиотеке как «${title}» (${percent}%)';
	@override String alreadyInLibrarySimple({required String title}) => 'уже в библиотеке как «${title}»';
	@override String similarToPercent({required String title, required num percent}) => 'похож на «${title}» (${percent}%)';
	@override String get badgeImported => 'Импортирован';
	@override String get badgeSkipped => 'Пропущен';
	@override String get badgeMerged => 'Объединён';
	@override String get badgeClarification => 'На уточнении';

	/// Result banner line showing how many duplicate entries were skipped ({count})
	@override String skippedDuplicatesWithCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: 'Пропущено ${count} дубликата',
		many: 'Пропущено ${count} дубликатов',
		one: 'Пропущен ${count} дубликат',
		other: 'Пропущено ${count} дубликата',
		zero: 'Пропущено дубликатов: ${count}',
	);

	@override String get slashLibSub => 'Слэш';
	@override String get socialLibLoading => 'Загрузка закладок SocialLib...';
	@override String get socialLibSites => 'Сайты экосистемы SocialLib';
	@override String get source => 'Выберите источник';
	@override String get sourceTitle => 'Выбор источника';
	@override String get start => 'Начать импорт';
	@override String get statusCompleted => 'Просмотрено';
	@override String get statusDropped => 'Брошено';
	@override String get statusInProgress => 'В процессе';
	@override String get statusOnHold => 'На паузе';
	@override String get statusPlanned => 'В планах';
	@override String get statusSkip => 'Пропустить';
	@override String get steamAchievementsNeedKey => 'Для синхронизации достижений нужен Steam Web API key';
	@override String get steamApiKey => 'Steam Web API key (необязательно, если настроен на сервере)';
	@override String get steamApiKeyLinkLabel => 'Получить API-ключ Steam: steamcommunity.com/dev/apikey';
	@override String get steamFileTab => 'JSON-файл';
	@override String get steamKeyConfigured => '✓ API-ключ настроен на сервере';
	@override String get steamProfile => 'SteamID64 или ссылка на публичный профиль';
	@override String get steamProfilePlaceholder => 'https://steamcommunity.com/id/... или 76561198...';
	@override String linkedAccountId({required String id}) => 'ID: ${id}';
	@override String get steamProfileTab => 'Публичный профиль';
	@override String get steamRequired => 'Введите SteamID64 или ссылку на профиль.';
	@override String get steamSkipShortSessions => 'Пропускать игры с временем менее 2 часов';
	@override String get steamSyncAchievements => 'Подтянуть выбитые достижения из Steam профиля';
	@override String get step1Text => 'Откройте страницу своего профиля или закладок на любом сайте Lib';
	@override String get step2TextMid => ', вставьте скрипт и нажмите';
	@override String get step2TextPost => '). Букмарклет моментально выгрузит закладки.';
	@override String get step2TextPre => 'Нажмите на закладку в браузере (или откройте консоль';
	@override String get step3TextBtn => '«Вставить из буфера и импортировать»';
	@override String get step3TextPost => 'ниже.';
	@override String get step3TextPre => 'Если прямое сохранение заблокировано браузером — данные уже скопированы в буфер обмена: просто нажмите';
	@override String get subtitleAnilist => 'Профиль пользователя';
	@override String get subtitleAnixart => 'Экспорт аниме в CSV';
	@override String get subtitleCustom => 'Универсальный JSON / CSV';
	@override String get subtitleMangalib => 'MangaLib / AnimeLib / RanobeLib';
	@override String get subtitleSteam => 'Игры / Профиль';
	@override String get success => 'Импорт завершён';
	@override String get supportsMangaLibFiles => 'Поддерживаются файлы tsundoku-sociallib.json';
	@override String get templateCopied => 'Пример скопирован';
	@override String get templateCopyFailed => 'Не удалось скопировать пример.';
	@override String get templateCsvLabel => 'CSV-заголовки';
	@override String get templateJsonLabel => 'Пример JSON';
	@override String get title => 'Импорт медиатеки';
	@override String get total => 'Всего найдено';
	@override late final _Translations$importModal$preview$ru preview = _Translations$importModal$preview$ru._(_root);
}

// Path: importsFlow
class _Translations$importsFlow$ru extends Translations$importsFlow$en {
	_Translations$importsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get letterboxdWarning => 'По умолчанию все выбранные фильмы будут отмечены как просмотренные. Поддерживаются выгрузки дневника, просмотров и оценок. Список «Буду смотреть» не поддерживается.';
	@override String get letterboxdWatchlist => 'Похоже, это список «Буду смотреть». Выберите diary.csv, watched.csv или ratings.csv.';
	@override String get steamFile => 'Выберите JSON из Steam GetOwnedGames. В массиве response.games или games укажите для каждой игры appid и name. Время в минутах можно передать в playtime_forever. Для подготовленного CSV выберите «Свой файл» и добавьте столбцы title и type со значением game в type.';
	@override String get fileFormat => 'Выберите формат файла';
	@override String get emptyFile => 'Названия не найдены. Проверьте формат выгрузки и выберите другой файл.';
	@override String summary({required int total, required int accepted, required int rejected}) => 'В файле ${total} · Принято ${accepted} · Отклонено ${rejected}';
	@override String get report => 'Проверка файла';
	@override String csv({required int position, required String reason}) => 'Запись CSV ${position} · ${reason}';
	@override String json({required int position, required String reason}) => 'Индекс JSON ${position} · ${reason}';
	@override String get csvHint => 'Первая запись после заголовка имеет номер 1. Пустые строки не учитываются.';
	@override String get jsonHint => 'Первый элемент массива имеет индекс 0.';
	@override String get missingTitle => 'Нет названия';
	@override String get unknownType => 'Тип медиа не указан или неизвестен';
	@override String get invalidRecord => 'Ожидается объект JSON';
	@override String get invalidRow => 'Некорректная запись';
	@override String limited({required int count}) => 'Показаны первые ${count} отклонённых записей.';
	@override String get retry => 'Выбрать исправленный файл';
	@override String get review => 'Проверить принятые записи';
}

// Path: jobsFlow
class _Translations$jobsFlow$ru extends Translations$jobsFlow$en {
	_Translations$jobsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get removed => 'Убрано из группы';
	@override String get restore => 'Вернуть';
	@override String get additions => 'Добавятся';
	@override String get existing => 'Уже в группе';
	@override String get sending => 'Запрашиваем отмену…';
	@override String get requested => 'Отмена запрошена. Ждём результата.';
	@override String get noResponse => 'Нет ответа на запрос отмены.';
	@override String get jobGone => 'Сервер не нашёл задачу для отмены.';
	@override String get denied => 'Нет прав для отмены этой задачи.';
	@override String rejected({required int status}) => 'Не удалось подтвердить отмену (HTTP ${status}).';
	@override String get unverified => 'Ждём обновления статуса задачи.';
	@override String get retry => 'Повторить отмену';
}

// Path: library
class _Translations$library$ru extends Translations$library$en {
	_Translations$library$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get collectionLabel => 'Медиатека';
	@override String get emptyHint => 'Попробуйте изменить фильтры или добавьте первый тайтл.';
	@override String get emptyTitle => 'Ничего не найдено';
	@override String get filtersLabel => 'Фильтры библиотеки';
	@override String get searchPlaceholder => 'Поиск по библиотеке';

	/// Toolbar badge showing total matching library titles ({count})
	@override String resultCount({required num count}) => 'Всего: ${count}';

	/// Toolbar badge showing {total} total titles and {shown} currently rendered
	@override String resultCountWithShown({required num total, required num shown}) => 'Всего: ${total} (показано ${shown})';
}

// Path: mediaDetailUi
class _Translations$mediaDetailUi$ru extends Translations$mediaDetailUi$en {
	_Translations$mediaDetailUi$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override Map<String, String> get languageNames => {
		'en': 'English',
		'ja': 'Japanese',
		'ko': 'Korean',
		'zh': 'Chinese',
		'ru': 'Russian',
		'fr': 'French',
		'es': 'Spanish',
		'de': 'German',
		'it': 'Italian',
		'pt': 'Portuguese',
	};
	@override Map<String, String> get countryNames => {
		'US': 'США',
		'JP': 'Япония',
		'KR': 'Южная Корея',
		'CN': 'Китай',
		'RU': 'Россия',
		'FR': 'Франция',
		'ES': 'Испания',
		'DE': 'Германия',
		'IT': 'Италия',
		'PT': 'Португалия',
		'GB': 'Великобритания',
		'CA': 'Канада',
	};
	@override String get sections => 'Разделы';
	@override String episodeNumber({required int episode}) => 'E${episode}';
	@override String seasonEpisodeNumber({required int season, required int episode}) => 'S${season}E${episode}';
	@override String get aniListName => 'AniList';
	@override String get linkedSourceIdExample => '35160--slug';
	@override String releaseYear({required int year}) => '${year} год';
	@override String get publicationDate => 'Дата публикации';
	@override String get tags => 'Теги';
	@override String get gameComingSoon => 'Скоро выйдет';
	@override String get gameEarlyAccess => 'Ранний доступ';
	@override String get gameFullRelease => 'Релиз';
	@override late final _Translations$mediaDetailUi$bookEdition$ru bookEdition = _Translations$mediaDetailUi$bookEdition$ru._(_root);
	@override late final _Translations$mediaDetailUi$movieStatus$ru movieStatus = _Translations$mediaDetailUi$movieStatus$ru._(_root);
	@override late final _Translations$mediaDetailUi$relations$ru relations = _Translations$mediaDetailUi$relations$ru._(_root);
	@override late final _Translations$mediaDetailUi$relink$ru relink = _Translations$mediaDetailUi$relink$ru._(_root);
	@override late final _Translations$mediaDetailUi$fillMissing$ru fillMissing = _Translations$mediaDetailUi$fillMissing$ru._(_root);
	@override late final _Translations$mediaDetailUi$creator$ru creator = _Translations$mediaDetailUi$creator$ru._(_root);
	@override String get voice => 'сэйю';
}

// Path: navigation
class _Translations$navigation$ru extends Translations$navigation$en {
	_Translations$navigation$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get anime => 'Аниме';
	@override String get appName => 'Tsundoku';
	@override String get book => 'Книги';
	@override String get brand => 'Медиа-трекер';
	@override String get calendar => 'Календарь';
	@override String get create => 'Добавить медиа';
	@override String get game => 'Игры';
	@override String get goals => 'Цели';
	@override String get history => 'История';
	@override String get home => 'Главная';
	@override String get lists => 'Списки';
	@override String get mainLabel => 'Основная навигация';
	@override String get manga => 'Манга';
	@override String get movie => 'Фильмы';
	@override String get seasons => 'Сезоны';
	@override String get settings => 'Настройки';
	@override String get stats => 'Статистика';
	@override String get toolsLabel => 'Инструменты';
	@override String get tvshow => 'Сериалы';
	@override String get presetComics => 'Комиксы';
	@override String get presetLightNovels => 'Ранобэ';
}

// Path: profileFlow
class _Translations$profileFlow$ru extends Translations$profileFlow$en {
	_Translations$profileFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String removeActive({required String name}) => 'Удалить активное подключение «${name}»?';
	@override String get chooseNext => 'Текущий сеанс завершится. Затем можно выбрать другой сервер или ввести адрес.';
	@override String get remoteClose => 'Закрывается только клиент. Сервер продолжает работать.';
	@override String get forbidden => 'Нет доступа';
	@override String get sourcesDenied => 'Нет прав на чтение списка источников.';
}

// Path: progress
class _Translations$progress$ru extends Translations$progress$en {
	_Translations$progress$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get completedBadge => 'Завершено';

	/// Completed duration summary with action {verb} and formatted {minutes}
	@override String doneMinutes({required String verb, required String minutes}) => '${verb} ${minutes} мин';

	/// Duration formatted in whole hours ({hours})
	@override String durationH({required num hours}) => '${hours} ч';

	/// Duration formatted in hours and minutes ({hours}, {minutes})
	@override String durationHM({required num hours, required num minutes}) => '${hours} ч ${minutes} мин';

	/// Duration formatted in minutes ({minutes})
	@override String durationM({required num minutes}) => '${minutes} мин';

	/// Estimated completion date {date} and days remaining ({days})
	@override String finishAt({required String date, required num days}) => 'закончите ~${date} (${days} дн.)';

	@override String get finishedOn => 'Дата окончания';
	@override String get manualInputTitle => 'Нажмите для ручного ввода';
	@override String get minShort => 'мин';

	/// Formatted short duration in minutes ({minutes})
	@override String minutesValue({required num minutes}) => '${minutes} мин';

	@override String get paceLabel => 'Темп';

	/// Reading/watching pace suffix per day ({unit})
	@override String pacePerDay({required String unit}) => '${unit}/день';

	@override String get playedVerb => 'Наиграно';
	@override String get readVerb => 'Прочитано';
	@override String get remainPlayVerb => 'До финала';
	@override String get remainReadVerb => 'Осталось читать';
	@override String get remainWatchVerb => 'Осталось смотреть';

	/// Remaining units text showing {remaining} left out of {total}
	@override String remainingOf({required num remaining, required num total}) => 'Осталось ${remaining} из ${total}';

	@override String get remainingTimeLabel => 'Осталось';

	/// Season label with episode count ({season}, {count})
	@override String seasonEpisodesSummary({required String season, required String count}) => '${season}: ${count}';

	/// Season label with season number {n}
	@override String seasonN({required num n}) => 'Сезон ${n}';

	/// Season header with watched {current} of {total} episodes
	@override String seasonProgressSummary({required String season, required int current, required int total}) => '${season} · ${current}/${total}';

	@override String get startButton => 'Начать';
	@override String get startChapters => 'Начните с 1-й главы';
	@override String get startGeneric => 'Отметьте первый шаг';
	@override String get startHours => 'Запишите первые часы';
	@override String get startPages => 'Начните с 1-й страницы';
	@override String get startSeries => 'Начните с 1-й серии';

	/// Total runtime caption ({time})
	@override String totalDuration({required String time}) => 'всего ${time}';

	@override String get totalTimeLabel => 'Всего';

	/// Unit duration and total runtime caption ({noun}, {unitDuration}, {totalDuration})
	@override String unitAndTotalDuration({required String noun, required String unitDuration, required String totalDuration}) => '${noun} ${unitDuration} · всего ${totalDuration}';

	/// Average duration per unit: unit noun {noun} and formatted duration {minutes}
	@override String unitDuration({required String noun, required String minutes}) => '${noun} ${minutes}';

	@override String get unitNounChapter => 'Глава';
	@override String get unitNounPage => 'Страница';
	@override String get unitNounSeries => 'Серия';
	@override String get unitShortCh => 'гл.';
	@override String get unitShortEp => 'эп.';
	@override String get unitShortH => 'ч';
	@override String get unitShortPg => 'стр.';
	@override String get unitsChapters => 'Главы';
	@override String get unitsEpisodes => 'Серии';
	@override String get unitsHours => 'Часы';
	@override String get unitsPages => 'Страницы';
	@override String get watchedVerb => 'Просмотрено';
}

// Path: recoFlow
class _Translations$recoFlow$ru extends Translations$recoFlow$en {
	_Translations$recoFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get notLoaded => 'Рекомендации ещё не запрашивались.';
	@override String load({required Object source}) => 'Загрузить из ${source}';
	@override String refresh({required Object source}) => 'Обновить из ${source}';
	@override String get failed => 'Не удалось загрузить рекомендации. Попробуйте ещё раз.';
	@override String get offline => 'Для загрузки рекомендаций выйдите из автономного режима.';
	@override String get unavailable => 'Среди включённых источников нет рекомендаций для этого произведения.';
	@override String get sourcesFailed => 'Не удалось проверить доступные источники.';
	@override String get cannotOpen => 'Не удалось открыть рекомендацию.';
}

// Path: searchAliases
class _Translations$searchAliases$ru extends Translations$searchAliases$en {
	_Translations$searchAliases$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Быстрые алиасы поиска';
	@override String description({required String backslash}) => 'Добавьте команду с / или ${backslash} в любом месте запроса. Алиасы категории и источника можно соединить дефисом. Удвойте косую черту в начале слова, чтобы искать её как текст.';
	@override String examples({required String backslash}) => '${backslash}gm-steam Hollow    /an Frieren    ${backslash}steam Hollow    Hollow /game';
	@override String categories({required int count}) => 'Категории (${count})';
	@override String sources({required int count}) => 'Источники (${count})';
	@override String get reset => 'Сбросить';
	@override String get resetHint => 'Восстановить алиасы поиска по умолчанию';
	@override String get autoExternalSearch => 'Автоматический внешний поиск при отсутствии совпадений в библиотеке';
	@override String add({required String target}) => 'Добавить алиас для ${target}';
	@override String remove({required String alias}) => 'Удалить алиас ${alias}';
	@override String get placeholder => 'Алиас';
	@override String get invalid => 'Введите алиас без пробелов, дефисов и косых черт.';
	@override String get duplicate => 'Этот алиас уже используется.';
	@override String get invalidConfig => 'В файле настроек есть некорректные или повторяющиеся алиасы поиска.';
}

// Path: searchFlow
class _Translations$searchFlow$ru extends Translations$searchFlow$en {
	_Translations$searchFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String incomplete({required String categories}) => 'Неполные результаты поиска — ${categories}';
	@override String get retry => 'Повторить только для этих категорий';
	@override String get wait => 'Поиск…';
}

// Path: searchModal
class _Translations$searchModal$ru extends Translations$searchModal$en {
	_Translations$searchModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$searchModal$actions$ru actions = _Translations$searchModal$actions$ru._(_root);
	@override String get added => 'Добавлено';
	@override String get allCategories => 'Все';
	@override String get allSources => 'Все / По приоритету';
	@override String get badgeIsbn => 'ISBN';
	@override String get badgeLink => 'Ссылка';
	@override String get categoriesLabel => 'Категории поиска';

	/// Close button on the external search modal
	@override String get close => 'Закрыть';

	@override String get commandHint => 'Команды поиска';
	@override String get commandSettings => 'Настроить алиасы поиска';
	@override String removeFilter({required String name}) => 'Убрать фильтр «${name}»';
	@override String get quickSearchTitle => 'Быстрый поиск';
	@override String get quickSearchExternal => 'Поиск во внешних источниках';
	@override String searchExternalFor({required String query}) => 'Искать «${query}» во внешних источниках';
	@override String get settingsAndSections => 'Настройки и разделы';
	@override String get settingsScope => 'Только настройки';
	@override String get externalResults => 'Внешние источники';
	@override String get inspectorOpen => 'Enter — Открыть';
	@override String get inspectorDetails => 'Enter — Подробнее';
	@override String get backToLocal => 'Вернуться к поиску в медиатеке';
	@override String get createManually => 'Добавить вручную';
	@override String get quickSearchRecent => 'Недавняя активность';
	@override String get quickSearchShortcuts => '↑↓ выбор · Enter открыть · Tab команда · Shift+Enter внешний поиск · Esc закрыть';
	@override String get quickSearchNoCommands => 'Подходящих команд нет';
	@override String quickSearchMatched({required String title}) => 'Также известно как ${title}';
	@override String get quickSearchReading => 'Читаю';
	@override String get quickSearchWatching => 'Смотрю';
	@override String get quickSearchPlaying => 'Играю';
	@override String quickSearchParts({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: '${count} часть',
		few: '${count} части',
		many: '${count} частей',
		other: '${count} части',
	);
	@override String offlineDatabaseName({required String name}) => '💾 ${name} (Офлайн)';
	@override late final _Translations$searchModal$countUnits$ru countUnits = _Translations$searchModal$countUnits$ru._(_root);

	/// Active creator filter chip label ({name})
	@override String creatorFilter({required String name}) => 'Фильтр по создателю: ${name}';

	@override String get directLinkError => 'Не удалось найти тайтл по прямой ссылке.';
	@override String get duplicateBaseTitle => 'совпадение базового названия';
	@override String get duplicateCancel => 'Отмена';
	@override String get duplicateDescription => 'Похоже, этот тайтл уже добавлен из другого источника. Что сделать?';
	@override String get duplicateExactName => 'совпадение названия';
	@override String get duplicateMerge => 'Дополнить существующую';
	@override String get duplicateSameSource => 'тот же источник и запись';
	@override String get duplicateSeparate => 'Создать отдельную запись';
	@override String get duplicateTitle => 'Тайтл уже есть в библиотеке';
	@override String get emptyHint => 'Попробуйте изменить запрос или выбрать другую категорию.';
	@override String get emptyQueryHint => 'Минимум 2 символа — результаты подтянутся из внешних баз.';
	@override String get emptyQueryTitle => 'Введите название для поиска…';
	@override String get emptyTitle => 'Ничего не найдено';
	@override String get errorHint => 'Проверьте соединение и попробуйте другой запрос.';
	@override String get eyebrow => 'Внешние базы';
	@override String get foundViaDirectLink => '✓ Найдено по прямой ссылке';
	@override String get goToTitle => 'Перейти к тайтлу';
	@override String get inLibrary => 'В библиотеке';
	@override String get inputLabel => 'Поиск тайтла';
	@override String get mergeConflictToast => 'Этот источник уже привязан к существующему тайтлу';
	@override String get mergeToast => 'Источник привязан, данные дополнены';

	/// Search input placeholder parameterized by selected category ({category})
	@override String placeholder({required String category}) => 'Поиск: ${category}…';

	@override String get preview => 'Подробнее';
	@override String get refreshResultsTooltip => 'Принудительно обновить (без кэша)';
	@override String get resetCreatorFilter => 'Вернуться к обычному поиску';
	@override String get searching => 'Идёт поиск…';

	/// Button expanding remaining search results ({count})
	@override String showMoreCount({required num count}) => 'Показать больше (${count})';

	@override String get sourceLabel => 'Источник';
	@override String get title => 'Поиск тайтлов';
	@override String get unknownAuthor => 'Неизвестный автор';
	@override String get unsupportedLinkError => 'Неподдерживаемый домен для прямого поиска по ссылке.';
}

// Path: selectFlow
class _Translations$selectFlow$ru extends Translations$selectFlow$en {
	_Translations$selectFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get select => 'Выбрать тайтлы';
	@override String selected({required int count}) => 'Выбрано — ${count}';
	@override String get individual => 'Выбирайте отдельные тайтлы. Выбор всех тайтлов и разделов учитывает фильтры и включает тайтлы за пределами предпросмотра. Группы недоступны. Скрытые фильтром тайтлы снимаются с выбора.';
	@override String group({required String name}) => 'Группу нельзя выбрать — ${name}';
	@override String get add => 'Добавить в список';
	@override String get choose => 'Выберите обычный список';
	@override String get empty => 'Сначала создайте обычный список в разделе «Списки». Умные списки заполняются по правилам.';
	@override String confirmed({required String name, required int count, required int total}) => 'Подтверждено в списке «${name}» — ${count} из ${total}';
	@override String unconfirmed({required int count}) => 'Без подтверждения — ${count}';
	@override String pending({required int count}) => 'Не отправлено — ${count}';
	@override String get stop => 'Остановить после этого тайтла';
	@override String get stopping => 'Завершаем текущий запрос…';
	@override String get changed => 'Выбор изменился. Закройте окно и проверьте выбранные тайтлы.';
	@override String get matches => 'Все по фильтру';
	@override String section({required String name}) => 'Выбрать раздел — ${name}';
	@override String get waiting => 'Загружаем все совпадения…';
}

// Path: serverConnect
class _Translations$serverConnect$ru extends Translations$serverConnect$en {
	_Translations$serverConnect$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Подключение к серверу Tsundoku';
	@override String get subtitle => 'Выберите сохранённый сервер или укажите его адрес.';
	@override String get savedServers => 'Сохранённые серверы';
	@override String get refreshStatus => 'Обновить статус';
	@override String get editConnection => 'Редактировать подключение';
	@override String get newConnection => 'Новое подключение';
	@override String get cancel => 'Отмена';
	@override String get nameLabel => 'Название (необязательно)';
	@override String get nameExample => 'Например: Домашний NAS';
	@override String get urlLabel => 'Адрес сервера (URL:порт)';
	@override String get localUrlPlaceholder => 'http://192.168.1.50:5000';
	@override String get remoteUrlPlaceholder => 'https://tsundoku.example.org';
	@override String get tokenPlaceholder => 'tsk_live_...';
	@override String get tokenLabel => 'API-токен (необязательно)';
	@override String get connectAndSave => 'Подключиться и сохранить';
	@override String get discover => 'Искать локальный сервер';
	@override String get online => 'Онлайн';
	@override String get needsToken => 'Нужен токен';
	@override String get offline => 'Офлайн';
	@override String get checking => 'Проверка…';
	@override String get connect => 'Подключиться';
	@override String get edit => 'Редактировать';
	@override String get delete => 'Удалить';
	@override String get enterUrl => 'Укажите корректный адрес сервера, например https://tsundoku.example.org.';
	@override String get unavailable => 'Сервер недоступен.';
	@override String profileUnavailable({required String name, required String reason}) => 'Сервер «${name}» недоступен. ${reason}';
	@override String get notFound => 'Локальный сервер не найден.';
	@override String get serverName => 'Сервер Tsundoku';
	@override String get localServer => 'Локальный сервер';
	@override String localPort({required int port}) => 'Порт ${port}';
	@override String get tokenRequired => 'Требуется действительный API-токен.';
	@override String get insecureToken => 'Для передачи API-токена на удалённый сервер требуется HTTPS.';
	@override String serverStatusCode({required int code}) => 'Сервер вернул код ${code}.';
	@override String get serverSwitched => 'Сервер переключён';
	@override String get editServer => 'Редактировать сервер';
	@override String get addTsundokuServer => 'Добавить сервер Tsundoku';
	@override String get serverAddressWithPort => 'Адрес сервера (URL:порт)';
	@override String get connectionSaved => 'Подключение сохранено';
	@override String get activeServerUpdated => 'Активный сервер обновлён.';
	@override String get serversAndConnections => 'Серверы и подключения';
	@override String get serversAndConnectionsDescription => 'Подключайтесь к локальному или удалённому серверу Tsundoku. Переключение сбрасывает кэш и сразу загружает библиотеку выбранного сервера.';
	@override String get addServer => 'Добавить сервер';
	@override String get currentConnection => 'Текущее подключение';
	@override String get activeConnection => 'Активен';
	@override String get switchServer => 'Переключиться';
}

// Path: settings
class _Translations$settings$ru extends Translations$settings$en {
	_Translations$settings$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get storageCheckAgain => 'Проверить снова';
	@override String get storageUnconfirmed => 'Настройки приняты. Сервер ещё не подтвердил выбранную папку.';
	@override String get storageApplying => 'Перезапуск сервера...';
	@override String get storageConfirm => 'Начать';
	@override String get storageCustom => 'Свой путь';
	@override String get storageDefault => 'По умолчанию (Системная папка)';
	@override String get storagePortable => 'Рядом с программой (Portable-режим)';
	@override String get storageSetupRequired => 'Добро пожаловать в Tsundoku! Где хранить ваши данные?';
}

// Path: settingsModal
class _Translations$settingsModal$ru extends Translations$settingsModal$en {
	_Translations$settingsModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$settingsModal$apiTokens$ru apiTokens = _Translations$settingsModal$apiTokens$ru._(_root);
	@override late final _Translations$settingsModal$appearance$ru appearance = _Translations$settingsModal$appearance$ru._(_root);
	@override late final _Translations$settingsModal$backup$ru backup = _Translations$settingsModal$backup$ru._(_root);
	@override late final _Translations$settingsModal$closeBehavior$ru closeBehavior = _Translations$settingsModal$closeBehavior$ru._(_root);
	@override late final _Translations$settingsModal$confirmMemory$ru confirmMemory = _Translations$settingsModal$confirmMemory$ru._(_root);
	@override late final _Translations$settingsModal$exitApp$ru exitApp = _Translations$settingsModal$exitApp$ru._(_root);
	@override late final _Translations$settingsModal$launchMode$ru launchMode = _Translations$settingsModal$launchMode$ru._(_root);
	@override late final _Translations$settingsModal$reading$ru reading = _Translations$settingsModal$reading$ru._(_root);
	@override late final _Translations$settingsModal$search$ru search = _Translations$settingsModal$search$ru._(_root);
	@override late final _Translations$settingsModal$sources$ru sources = _Translations$settingsModal$sources$ru._(_root);
	@override late final _Translations$settingsModal$storage$ru storage = _Translations$settingsModal$storage$ru._(_root);
	@override late final _Translations$settingsModal$tabs$ru tabs = _Translations$settingsModal$tabs$ru._(_root);
	@override String get title => 'Настройки';
	@override late final _Translations$settingsModal$update$ru update = _Translations$settingsModal$update$ru._(_root);
	@override late final _Translations$settingsModal$sections$ru sections = _Translations$settingsModal$sections$ru._(_root);
}

// Path: shellFlow
class _Translations$shellFlow$ru extends Translations$shellFlow$en {
	_Translations$shellFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get storageCheckFailed => 'Не удалось проверить, где сервер хранит библиотеку.';
}

// Path: smartFlow
class _Translations$smartFlow$ru extends Translations$smartFlow$en {
	_Translations$smartFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get loading => 'Проверяем совпадения…';
	@override String get invalid => 'Проверьте значения и диапазоны условий.';
	@override String get unreadable => 'Не удалось прочитать условия. Перед сохранением задайте их заново.';
	@override String get unavailable => 'Предпросмотр недоступен';
}

// Path: sort
class _Translations$sort$ru extends Translations$sort$en {
	_Translations$sort$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get created => 'По дате добавления';

	/// Dropdown label for sorting media cards
	@override String get label => 'Сортировка';

	@override String get newest => 'Сначала новые';
	@override String get oldest => 'Сначала старые';
	@override String get rating => 'По рейтингу';
	@override String get title => 'По алфавиту';
	@override String get updated => 'По активности';
	@override String get priorityTitle => 'Приоритет сортировки';
	@override String get titlesTab => 'Тайтлы';
	@override String get statusGroupsOrder => 'Порядок статусов';
	@override String get reset => 'Сбросить';
	@override String get descending => 'По убыванию';
	@override String get ascending => 'По возрастанию';
	@override late final _Translations$sort$criteria$ru criteria = _Translations$sort$criteria$ru._(_root);
	@override late final _Translations$sort$shortCriteria$ru shortCriteria = _Translations$sort$shortCriteria$ru._(_root);
}

// Path: staleTriage
class _Translations$staleTriage$ru extends Translations$staleTriage$en {
	_Translations$staleTriage$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Triage action button to mark a stale title as Dropped
	@override String get actionDrop => 'Бросить';

	/// Triage action button to return a stale title to active focus
	@override String get actionFocus => 'В фокус';

	@override String get actionOnHold => 'На паузу';
	@override String get actionToPlanned => 'В планы';

	/// Badge showing how many days ({days}) a title has been inactive since {date}
	@override String daysInactive({required num days, required String date}) => '⏱ Без активности: ${days} дн. (с ${date})';

	/// Counter showing how many stale backlog items were found ({count})
	@override String foundCount({required num count}) => 'Найдено висяков: ${count}';

	@override String get staleBadge => 'без активности >180 дн.';

	/// Home toolbar badge showing {count} stale titles inactive >180 days
	@override String staleCountBadge({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} без активности >180 дн.',
		many: '${count} без активности >180 дн.',
		one: '${count} без активности >180 дн.',
		other: '${count} без активности >180 дн.',
		zero: '${count} без активности >180 дн.',
	);

	@override String get staleTriageSubtitle => 'Тайтлы в процессе, к которым вы давно не возвращались. Разгрузите список в 1 клик.';
	@override String get staleTriageTitle => 'Ревизия заброшенного бэклога';
	@override String get threshold180 => '180 дней (полгода)';
	@override String get threshold365 => '1 год (365 дн.)';
	@override String get threshold90 => '90 дней (3 мес)';
	@override String get toastDropped => 'Помечено как брошенное';
	@override String get toastFocus => 'Возвращено в фокус';
	@override String get toastOnHold => 'Отложено на паузу';
	@override String get toastPlanned => 'Перенесено в планы';
	@override String get triageActionLink => 'Провести ревизию заброшенных тайтлов →';

	/// Empty-state message when no titles are inactive for more than {threshold} days
	@override String triageCompleteText({required num threshold}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(threshold,
		few: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.',
		many: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.',
		one: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дня. Внимание свободно для актуальных историй.',
		other: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дня. Внимание свободно для актуальных историй.',
		zero: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.',
	);

	@override String get triageCompleteTitle => 'Отличная работа!';
}

// Path: stats
class _Translations$stats$ru extends Translations$stats$en {
	_Translations$stats$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get achievements => 'Достижения медиатеки';
	@override String get activityStreak => 'Стрик активности';
	@override String get anime => 'Аниме';
	@override String get averageByCategory => 'Средний балл по категориям';
	@override String get averagePrefix => 'Средняя';
	@override String get averageScore => 'Средний балл';

	/// Rating psychology average score pill ({score})
	@override String averageScoreChip({required num score}) => 'Средняя: ${score} ★';

	@override String get backlogTitle => 'Баланс медиатеки (Индекс Цундоку)';
	@override late final _Translations$stats$badges$ru badges = _Translations$stats$badges$ru._(_root);
	@override String get balancedVerdict => '🟡 Здоровый культурный баланс. Коллекция планомерно пополняется и осваивается.';
	@override String get books => 'Книги';
	@override String get booksCompleted => 'Прочитано книг';
	@override String get chapters => 'Глав прочитано';

	/// Chapters metric with formatted {count}
	@override String chaptersFormattedValue({required String count}) => '${count} гл.';

	@override String get chaptersShort => 'гл.';
	@override String get completed => 'Завершено';

	/// Annual total badge on the monthly completions chart ({count})
	@override String completedInYear({required num count}) => '${count} за год';

	@override String get completedItems => 'Завершено';

	/// Monthly completions bar tooltip ({date}, {completedText})
	@override String completedOnDateTooltip({required String date, required String completedText}) => '${date}: ${completedText}';

	/// Chart tooltip suffix showing {count} completed titles in a month
	@override String completedTooltip({required num count}) => '${count} завершено';

	@override String get emptyVerdict => 'Ваша медиатека пока пуста. Добавьте свои первые произведения!';
	@override String get episodes => 'Серий просмотрено';

	/// Episodes metric with formatted {count}
	@override String episodesFormattedValue({required String count}) => '${count} эп.';

	@override String get episodesShort => 'эп.';
	@override String get games => 'Игры';
	@override String get gamesCompleted => 'Пройдено игр';
	@override late final _Translations$stats$genreCategories$ru genreCategories = _Translations$stats$genreCategories$ru._(_root);
	@override String get heatmapTitle => 'Активность за год';

	/// Activity heatmap day tooltip showing {date} and {count} actions
	@override String heatmapTooltip({required num count, required String date}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${date}: ${count} действия',
		many: '${date}: ${count} действий',
		one: '${date}: ${count} действие',
		other: '${date}: ${count} действия',
		zero: '${date}: ${count} действий',
	);

	/// Activity heatmap header showing total {count} actions over the year
	@override String heatmapTotal({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} действия за год',
		many: '${count} действий за год',
		one: '${count} действие за год',
		other: '${count} действия за год',
		zero: '${count} действий за год',
	);

	/// Hero banner subtitle showing total equivalent days spent ({days})
	@override String heroSubtitle({required String days}) => 'Это ${days} дн. непрерывных историй, миров и приключений.';

	/// Hero banner headline summarizing {hours} spent across {titles}
	@override String heroTitle({required String hours, required String titles}) => 'Вы провели ${hours} ч. за ${titles} тайтлами.';

	@override String get hours => 'Часов в играх';

	/// Hours badge with formatted {hours}
	@override String hoursFormattedValue({required String hours}) => '${hours} ч.';

	@override String get hoursShort => 'ч.';

	/// Hours badge with numeric {hours}
	@override String hoursValue({required num hours}) => '${hours} ч.';

	@override String get inProgress => 'В процессе';
	@override String get inProgressItems => 'В процессе';
	@override String get less => 'Меньше';
	@override String get manga => 'Манга';
	@override String get monthlyActivity => 'Активность за 12 месяцев';
	@override late final _Translations$stats$months$ru months = _Translations$stats$months$ru._(_root);
	@override String get more => 'Больше';
	@override String get movies => 'Фильмы';
	@override String get moviesCompleted => 'Просмотрено фильмов';
	@override String get pages => 'Страниц прочитано';

	/// Pages metric with formatted {count}
	@override String pagesFormattedValue({required String count}) => '${count} стр.';

	@override String get pagesShort => 'стр.';
	@override String get planned => 'В планах';
	@override String get plannedItems => 'Запланировано';
	@override String get productiveVerdict => '🟢 Высокая продуктивность! Вы завершаете больше половины того, что начинаете. Бэклог под полным контролем.';
	@override String get progress => 'Прогресс';
	@override String get ratingDistribution => 'Распределение оценок';
	@override String get ratingPsychology => 'Психология оценок';
	@override String get scopeAll => 'Все с прогрессом';
	@override String get scopeCompleted => 'Только завершённые';

	/// Stacked bar tooltip showing category {label}, {count}, and {percent}%
	@override String segmentTooltip({required String label, required num count, required num percent}) => '${label}: ${count} (${percent}%)';

	@override String get series => 'Сериалы';

	/// Hero metric showing consecutive active days ({count})
	@override String streakDays({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} дн. активности подряд',
		many: '${count} дн. активности подряд',
		one: '${count} дн. активности подряд',
		other: '${count} дн. активности подряд',
		zero: '${count} дн. активности подряд',
	);

	@override String get tabSummary => 'Сводка';
	@override String get tabTaste => 'Профиль вкуса';
	@override late final _Translations$stats$taste$ru taste = _Translations$stats$taste$ru._(_root);
	@override String get title => 'Статистика';
	@override String get topGenres => 'Любимые жанры';
	@override String get totalItems => 'Тайтлов в библиотеке';
	@override String get totalTime => 'Всего времени';
	@override String get tsundokuVerdict => 'Истинный дух Цундоку! Стопка запланированного внушительна — библиотека полна будущих открытий. Самое время выбрать тайтл на вечер.';
	@override String get unlocked => 'РАЗБЛОКИРОВАНО ✓';

	/// Achievement counter showing {count} of 6 badges unlocked ({percent}%)
	@override String unlockedCount({required num count, required num percent}) => '${count} из 6 разблокировано (${percent}%)';

	@override String get dropInsightEarly => 'Большинство дропов происходит до 20% прогресса.';
	@override String get dropInsightLate => 'Значительная доля дропов приходится на этап после 70% прогресса.';
	@override String get dropInsightEven => 'Дропы распределены равномерно по мере прохождения.';
	@override String get noGenresInCategory => 'Нет данных о жанрах в этой категории';
}

// Path: statsFlow
class _Translations$statsFlow$ru extends Translations$statsFlow$en {
	_Translations$statsFlow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String unmeasurableDrops({required num count}) => 'Прогресс неизвестен — ${count}';
}

// Path: status
class _Translations$status$ru extends Translations$status$en {
	_Translations$status$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Filter chip showing items of any tracking status
	@override String get all => 'Все';

	@override String get completed => 'Завершено';
	@override String get dropped => 'Брошено';
	@override String get inProgress => 'В процессе';

	/// Section or field label for the media tracking status
	@override String get label => 'Статус';

	/// Media status meaning watching/reading is temporarily on hold
	@override String get paused => 'Отложено';

	/// Media status meaning the user plans to start this title
	@override String get planned => 'В планах';
}

// Path: timeBudget
class _Translations$timeBudget$ru extends Translations$timeBudget$en {
	_Translations$timeBudget$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get applyCustomTime => 'Применить';
	@override String get customTimePlaceholder => 'Время…';

	/// Empty-state hint when no backlog title fits inside {timeLabel}
	@override String emptyHint({required String timeLabel}) => 'За ${timeLabel} не нашлось подходящих тайтлов. Выберите больше времени или добавьте более короткие тайтлы.';

	@override String get emptyTitle => 'Ничего не подошло';
	@override String get filterTitle => 'Сколько есть времени?';
	@override late final _Translations$timeBudget$options$ru options = _Translations$timeBudget$options$ru._(_root);
	@override String get reset => 'Сбросить';

	/// Summary line showing {fitting} matching titles and optional {finishable} finishable now
	@override String summary({required num finishable, required num fitting}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(finishable,
		few: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}',
		many: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}',
		one: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}',
		other: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}',
		zero: 'Подходит тайтлов: ${fitting}',
	);

	@override String get unitHours => 'ч';
	@override String get unitMin => 'мин';
	@override String chipMinutes({required int minutes}) => '${minutes} м';
	@override String chipHours({required String hours}) => '${hours} ч';
	@override String chipHoursMinutes({required int hours, required int minutes}) => '${hours}ч ${minutes}м';
	@override String movieEntire({required int minutes}) => '🔥 Целиком: ${minutes} мин.';
	@override String episodesFinish({required int count, required int minutes}) => '🔥 Добить финал: ${count} эп. (~${minutes} мин.)';
	@override String episodesSession({required int count, required int minutes}) => 'Успеете: ${count} эп. (~${minutes} мин.)';
	@override String oneEpisode({required int minutes}) => '1 эп. (~${minutes} мин.)';
	@override String pagesFinish({required int count, required int minutes}) => '🔥 Дочитать до конца: ${count} стр. (~${minutes} мин.)';
	@override String pagesSession({required int count}) => 'За сессию: ~${count} стр.';
	@override String chaptersFinish({required int count, required int minutes}) => '🔥 Дочитать финал: ${count} гл. (~${minutes} мин.)';
	@override String chaptersSession({required int count}) => 'Успеете: ~${count} гл.';
	@override String oneChapter({required int minutes}) => '~1 гл. (~${minutes} мин.)';
	@override String gameSession({required int minutes}) => 'Игровая сессия: ${minutes} мин.';
}

// Path: toast
class _Translations$toast$ru extends Translations$toast$en {
	_Translations$toast$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get actionFailed => 'Действие не выполнено';

	/// Tooltip for close button on a toast notification
	@override String get close => 'Закрыть';

	@override String get collapse => 'Свернуть';
	@override String get descActionDone => 'Действие выполнено успешно.';
	@override String get descAuth => 'Токен авторизации сохранён, запросы к источнику будут выполняться от вашего аккаунта.';
	@override String get descAuthOff => 'Привязка аккаунта отвязана, источник доступен без авторизации.';
	@override String get descCopied => 'Значение скопировано в буфер обмена.';
	@override String get descCreated => 'Новый элемент добавлен в библиотеку и готов к работе.';
	@override String get descDeleted => 'Элемент удалён из библиотеки безвозвратно.';
	@override String get descNoItems => 'Добавьте хотя бы один тайтл в библиотеку, чтобы получить рекомендацию.';
	@override String get descOpened => 'Файл открыт в системном приложении по умолчанию.';
	@override String get descResolved => 'Выбор применён: дубликат обработан согласно решению.';
	@override String get descRetry => 'Проверьте подключение к серверу и повторите попытку.';
	@override String get descRevealed => 'Папка с файлом открыта в проводнике.';
	@override String get descSaved => 'Изменения сохранены в библиотеке и останутся после перезагрузки страницы.';
	@override String get descUpdated => 'Данные успешно обновлены в библиотеке.';
	@override String get descValidation => 'Проверьте введённые значения и исправьте выделенные поля.';
	@override String get expand => 'Развернуть';
	@override String get keepStatus => 'Не менять статус';

	/// Confirmation action button inside a toast notification
	@override String get ok => 'Ок';

	/// Toast body explaining {title} moved to In Progress after incrementing progress from 0 to 1
	@override String statusAutoChangedDesc({required String title}) => 'Прогресс по тайтлу «${title}» увеличен с 0 до 1, поэтому статус автоматически переведён в «В процессе».';

	@override String get statusAutoChangedTitle => 'Статус изменён на «В процессе»';

	/// Action button inside a toast to revert the last operation
	@override String get undo => 'Откатить';
}

// Path: types
class _Translations$types$ru extends Translations$types$en {
	_Translations$types$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get book => 'Книга';
	@override String get game => 'Игра';
	@override String get manga => 'Манга';
	@override String get movie => 'Фильм';
	@override String get tvshow => 'Сериал';
}

// Path: views
class _Translations$views$ru extends Translations$views$en {
	_Translations$views$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get smartMembershipHint => 'Смарт-списки заполняются автоматически по правилам.';
	@override String get allDays => 'Все дни';
	@override String get backlogSubtitle => 'Успеть к релизу';
	@override String get backlogTitle => 'Дедлайны бэклога';
	@override String get calendarAllDays => 'Все дни';

	/// Backlog deadline pace when < 1 {unit} per day (1 every {days} days)
	@override String calendarBacklogPaceEveryDays({required num days, required String unit}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(days,
		few: 'Темп: 1 ${unit} в ${days} дня',
		many: 'Темп: 1 ${unit} в ${days} дней',
		one: 'Темп: 1 ${unit} в ${days} день',
		other: 'Темп: 1 ${unit} в ${days} дня',
		zero: 'Темп: 1 ${unit} в ${days} дней',
	);

	/// Backlog deadline pace when >= 1 {unit} per day ({rate})
	@override String calendarBacklogPacePerDay({required String rate, required String unit}) => 'Темп: ~${rate} ${unit} в день';

	@override String get calendarCategoryLabel => 'Категория';
	@override String get calendarCellModeIcons => 'Значки';
	@override String get calendarCellModePosters => 'Обложки';
	@override String get calendarCheckNow => 'Проверить';
	@override String get calendarCheckUpdatesTooltip => 'Проверить обновления';
	@override String get calendarChecking => 'Проверка...';
	@override String get calendarCurrentMonth => 'Текущий месяц';
	@override String get calendarEmptyHint => 'Здесь появятся даты автопроверок ваших онгоингов и расписание выхода серий';
	@override String get calendarEmptyTitle => 'В этом месяце нет запланированных событий';
	@override String get calendarEventKindLabel => 'Тип события';

	/// Calendar feed/day panel event counter ({count})
	@override String calendarEventsCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} события',
		many: '${count} событий',
		one: '${count} событие',
		other: '${count} события',
		zero: '${count} событий',
	);

	@override String get calendarExportIcs => 'Экспорт .ICS';
	@override String get calendarExportIcsTitle => 'Скачать календарь в формате iCalendar (Apple Calendar, Google Calendar, Thunderbird)';
	@override String get calendarFilterAirDate => 'Выход серий';
	@override String get calendarFilterAll => 'Все события';
	@override String get calendarFilterAllCategories => 'Все категории';
	@override String get calendarFilterAllEvents => 'Все события';
	@override String get calendarFilterAutoRefresh => 'Автопроверки';
	@override String get calendarFilterNoAutoRefresh => 'Без автопроверок (только релизы и серии)';
	@override String get calendarFilterOnlyAirDate => 'Выход серий';
	@override String get calendarFilterOnlyAutoRefresh => 'Только автопроверки';
	@override String get calendarFilterOnlyRelease => 'Премьеры и релизы';
	@override String get calendarFilterRelease => 'Релизы';

	/// Calendar feed card badge for auto-refresh check events
	@override String get calendarKindCheck => 'Проверка';

	/// Calendar feed card badge for upcoming episode events
	@override String get calendarKindEpisode => 'Эпизод';

	/// Calendar feed card badge for release/other events
	@override String get calendarKindEvent => 'Событие';

	/// Calendar cell overflow link showing {count} additional events
	@override String calendarMoreEvents({required num count}) => '+${count} ещё';

	@override String get calendarNextMonth => 'Следующий месяц';

	/// Selected day panel subtitle when no events exist
	@override String get calendarNoEvents => 'Нет событий';

	/// Empty state message in calendar selected-day panel
	@override String get calendarNoEventsOnDate => 'В этот день нет запланированных событий';

	@override String get calendarPrevMonth => 'Предыдущий месяц';
	@override String get calendarReset => 'Сбросить';

	/// Prompt in calendar side panel before a day is selected
	@override String get calendarSelectDay => 'Выберите день в календаре';

	@override String get calendarSubtitle => 'Расписание выхода серий, премьер и автоматических проверок новых глав';
	@override String get calendarTitle => 'Календарь релизов и обновлений';
	@override String get calendarToday => 'Сегодня';
	@override String get calendarTomorrow => 'Завтра';
	@override String get calendarViewFeed => 'Лента ближайших';
	@override String get calendarViewMonth => 'Сетка месяца';
	@override String get clearHistory => 'Очистить историю';
	@override String get confirmClearHistory => 'Удалить события и даты текущих прохождений? Даты прошлых прохождений сохранятся.';
	@override String get confirmDeleteHistoryEntry => 'Удалить эту запись из истории?';
	@override String get emptyChronicleHint => 'Отметьте тайтлы как завершённые — они появятся здесь по годам.';
	@override String get emptyChronicleTitle => 'Хроника пуста';
	@override String get filterByDate => 'Фильтр по дате';
	@override String get goalsTitle => 'Цели и вызовы';
	@override String get groupByType => 'Группировать по типу';

	/// History event description when achievement {title} is unlocked
	@override String historyAchievementUnlocked({required String title}) => 'Достижения медиатеки ${title}';

	@override String get historyCleared => 'История очищена';

	/// Confirm button when deleting history entries
	@override String get historyConfirmDeleteBtn => 'Удалить';

	@override String get historyEntryDeleted => 'Запись удалена из истории';
	@override String get historyHint => 'Здесь отображаются даты начала и завершения из вашей медиатеки.';

	/// History event description for progress change ({from} to {to})
	@override String historyProgressChange({required String from, required String to}) => 'Прогресс: ${from} → ${to}';

	/// History event description for single progress point ({value})
	@override String historyProgressSingle({required String value}) => 'Прогресс: ${value}';

	/// History event description for page reading progress ({from} to {to})
	@override String historyReadChange({required String from, required String to}) => 'Прочитано: ${from} → ${to}';

	/// History event description for single page reading point ({value})
	@override String historyReadSingle({required String value}) => 'Прочитано: ${value}';

	/// History event description for rating change ({from} to {to})
	@override String historyScoreChange({required String from, required String to}) => 'Оценка: ${from} → ${to}';

	/// History event description for status transition ({from} to {to})
	@override String historyStatusChange({required String from, required String to}) => 'Статус: ${from} → ${to}';

	@override String get historyTitle => 'История активности';
	@override String get homeTitle => 'Моя медиатека';
	@override String get includeInProgress => 'Включая начатые';
	@override String get listAddTo => 'В списки';

	/// Toast confirming item was added to list {name}
	@override String listAdded({required String name}) => 'Добавлено в список «${name}»';

	@override String get listBack => 'Назад к спискам';
	@override String get listColor => 'Цвет';

	/// Confirmation prompt before deleting custom list {name}
	@override String listConfirmDelete({required String name}) => 'Удалить список «${name}»? Тайтлы останутся в медиатеке.';

	/// Confirm button when deleting a custom list
	@override String get listConfirmDeleteBtn => 'Удалить';

	@override String get listCreate => 'Создать список';
	@override String get listCreateFirst => 'Создать первый список';
	@override String get listDelete => 'Удалить список';
	@override String get listDeleted => 'Список удалён';
	@override String get listDescription => 'Описание';
	@override String get listDescriptionPlaceholder => 'О чём эта подборка...';
	@override String get listEdit => 'Редактировать список';
	@override String get listIcon => 'Иконка';
	@override String get listLoadError => 'Не удалось загрузить списки';

	/// List card subtitle combining {titles} count and last updated {date}
	@override String listMetaUpdated({required String titles, required String date}) => '${titles} · Обновлён ${date}';

	@override late final _Translations$views$listModal$ru listModal = _Translations$views$listModal$ru._(_root);
	@override String get listModalHint => 'Подберите название и стиль для вашей коллекции.';
	@override String get listName => 'Название';
	@override String get listNamePlaceholder => 'Напр. Любимая фантастика';
	@override String get listNew => '+ Новый список';
	@override String get listPickerEmpty => 'Списков пока нет';
	@override String get listPickerTitle => 'Добавить в списки';
	@override String get listRemoveItem => 'Убрать из списка';

	/// Toast confirming item was removed from list {name}
	@override String listRemoved({required String name}) => 'Удалено из списка «${name}»';

	/// Subtitle showing how many titles belong to a list ({count})
	@override String listTitles({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} тайтла',
		many: '${count} тайтлов',
		one: '${count} тайтл',
		other: '${count} тайтла',
		zero: '${count} тайтлов',
	);

	@override String get listTypeManual => 'Обычный список';
	@override String get listTypeSmart => 'Умный список';
	@override String get listUpdated => 'Обновлён';
	@override String get listsCreate => '+ Создать список';
	@override String get listsCreateHint => 'Пользовательские списки пока не реализованы — раздел готовится.';
	@override String get listsEmptyHint => 'Собирайте тайтлы в тематические подборки и возвращайтесь к ним в любой момент.';
	@override String get listsEmptyTitle => 'Создайте свою первую коллекцию';
	@override String get listsHint => 'Здесь появятся ваши собственные коллекции: собранные вручную подборки, сезоны, избранное и очереди на просмотр.';
	@override String get listsPresetFavorites => 'Избранное';
	@override String get listsPresetSeason => 'Этот сезон';
	@override String get listsPresetWatchlist => 'Очередь просмотра';
	@override String get listsTitle => 'Списки';
	@override String get noActivity => 'Нет записей активности';
	@override String get noActivityForDate => 'Нет записей активности за выбранный день';
	@override String get noSeasons => 'У этого сериала пока нет сезонов.';
	@override String get progressPrefix => 'Прогресс:';
	@override String get readPrefix => 'Прочитано:';
	@override String get resetDate => 'Сбросить дату';
	@override String get scaleMonths => 'По месяцам';
	@override String get scaleYears => 'По годам';
	@override String get scorePrefix => 'Оценка:';

	/// Back button on the Show Seasons view
	@override String get seasonsBack => 'Назад';

	/// Page title for the seasons management view of {title}
	@override String seasonsOf({required String title}) => 'Сезоны: ${title}';

	@override String get smartBadge => 'Умный';
	@override String get smartCategories => 'Типы медиа';
	@override String get smartCategoryAnime => 'Аниме';
	@override String get smartCategoryBook => 'Книги';
	@override String get smartCategoryGame => 'Игры';
	@override String get smartCategoryManga => 'Манга';
	@override String get smartCategoryMovie => 'Фильмы';
	@override String get smartCategoryTvShow => 'Сериалы';
	@override String get smartCreator => 'Студия, режиссёр или автор';
	@override String get smartCreatorPlaceholder => 'напр. Ghibli';
	@override String get smartEditRules => 'Изменить правила';
	@override String get smartLimit => 'Лимит';
	@override String get smartLimitPlaceholder => 'напр. 50';
	@override String get smartMaxChapters => 'Макс. глав';
	@override String get smartMaxChaptersPlaceholder => 'Макс. глав';
	@override String get smartMaxDuration => 'Макс. минут (фильм/серия)';
	@override String get smartMaxDurationPlaceholder => 'Макс. минут';
	@override String get smartMaxEpisodes => 'Макс. серий';
	@override String get smartMaxEpisodesPlaceholder => 'Макс. серий';
	@override String get smartMaxPages => 'Макс. страниц';
	@override String get smartMaxPagesPlaceholder => 'Макс. страниц';
	@override String get smartMinExternalRating => 'Внешний рейтинг от';
	@override String get smartMinScore => 'Личная оценка от';
	@override String get smartOnlyUnrated => 'Только без моей оценки';
	@override String get smartPresetHighRated => 'Высокий рейтинг в планах (≥ 8.0)';
	@override String get smartPresetMasterpieces => 'Шедевры (9–10 ★)';
	@override String get smartPresetMovieNight => 'Фильмы на вечер (< 100 мин)';
	@override String get smartPresetShortAnime => 'Короткое аниме (≤ 13 эп.)';
	@override String get smartPresetShortBooks => 'Быстрые книги (≤ 250 стр.)';
	@override String get smartPresets => 'Быстрые пресеты';

	/// Live preview badge in the smart-list builder showing matching title count ({n})
	@override String smartPreviewCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Сейчас подходит: ${n} тайтла',
		many: 'Сейчас подходит: ${n} тайтлов',
		one: 'Сейчас подходит: ${n} тайтл',
		other: 'Сейчас подходит: ${n} тайтла',
		zero: 'Сейчас подходит: ${n} тайтлов',
	);

	@override String get smartReleaseStatusAnnounced => 'Анонс / Заморожен';
	@override String get smartReleaseStatusAny => 'Любой';
	@override String get smartReleaseStatusFinished => 'Выпуск завершён (Finished)';
	@override String get smartReleaseStatusLabel => 'Статус релиза произведения';
	@override String get smartReleaseStatusReleasing => 'Онгоинг (Выходит)';
	@override String get smartSectionPeriod => 'Период и авторство';
	@override String get smartSectionQuality => 'Оценки и качество';
	@override String get smartSectionScope => 'Охват библиотеки';
	@override String get smartSectionSort => 'Сортировка и лимит';
	@override String get smartSectionVolumes => 'Объёмы и ограничения';
	@override String get smartSortAsc => 'По возрастанию';
	@override String get smartSortBy => 'Сортировка';
	@override String get smartSortCreatedAt => 'По дате добавления';
	@override String get smartSortDesc => 'По убыванию';
	@override String get smartSortExternalRating => 'По рейтингу баз';
	@override String get smartSortOrder => 'Направление';
	@override String get smartSortReleaseYear => 'По году';
	@override String get smartSortScore => 'По оценке';
	@override String get smartSortTitle => 'По алфавиту';
	@override String get smartStatuses => 'Статусы';
	@override String get smartUnitChapters => 'гл.';
	@override String get smartUnitEpisodes => 'эп.';
	@override String get smartUnitMinutes => 'мин.';
	@override String get smartUnitPages => 'стр.';
	@override String get smartYearFrom => 'Год от';
	@override String get smartYearTo => 'Год до';
	@override String get statusPrefix => 'Статус:';
	@override String get storageMigrate => 'Перенести текущую базу и обложки';
	@override String get storageTitle => 'Где хранить данные?';
	@override String get tabActivity => 'Активность';
	@override String get tabChronicle => 'Хроника';
	@override String get titleAdded => 'Тайтл добавлен';
	@override String get titleDeleted => 'Тайтл удалён';

	/// Chronicle section header for completed titles without a date ({count})
	@override String undatedCompletedTitle({required num count}) => 'Завершено без точной даты (${count})';

	/// Formatted average score chip on a chronicle year group ({score})
	@override String yearAvgScore({required String score}) => '★ ${score}';

	/// Highlight chip naming the top-rated title of a year ({title})
	@override String yearFavorite({required String title}) => 'Топ года: ${title}';

	/// Title count badge on a chronicle year group ({count})
	@override String yearSummaryCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} тайтла',
		many: '${count} тайтлов',
		one: '${count} тайтл',
		other: '${count} тайтла',
		zero: '${count} тайтлов',
	);

	@override String calendarInDays({required int days}) => 'Через ${days} дн.';
	@override String get calendarChapterUnit => 'гл.';
	@override String get calendarEpisodeUnit => 'эп.';
	@override String get calendarSeriesUnit => 'сер.';
	@override String get calendarPageUnit => 'стр.';
	@override String calendarBacklogRemaining({required int count, required String unit}) => 'Осталось ${count} ${unit}';
	@override String calendarFinishFirst({required String title}) => 'Сначала: ${title}';
	@override String get calendarRelease => 'Релиз';
	@override String get calendarEpisodeShort => 'Серия';
	@override String calendarEveryDays({required int days}) => 'раз в ${days} дн.';
	@override String listMaxEpisodes({required int count}) => '≤${count} эп.';
	@override String listMaxDuration({required int count}) => '≤${count} мин';
	@override String listMaxPages({required int count}) => '≤${count} стр.';
	@override String listMaxDurationCompact({required int count}) => '≤${count}м';
}

// Path: createModal.actions
class _Translations$createModal$actions$ru extends Translations$createModal$actions$en {
	_Translations$createModal$actions$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Cancel button on the create/edit media modal
	@override String get cancel => 'Отмена';

	/// Loading label on the create/edit modal save button
	@override String get saving => 'Сохранение…';

	/// Primary submit button when creating a new media entry
	@override String get submitAdd => 'Добавить';

	/// Primary submit button when saving changes to an existing media entry
	@override String get submitSave => 'Сохранить';
}

// Path: createModal.altTitlesModule
class _Translations$createModal$altTitlesModule$ru extends Translations$createModal$altTitlesModule$en {
	_Translations$createModal$altTitlesModule$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get add => 'Добавить';

	/// Cancel adding an alternative title
	@override String get cancel => 'Отмена';

	@override String get empty => 'Пока нет альтернативных названий';
	@override String get quickAddPlaceholder => 'Название 1 / Название 2';

	/// Remove an alternative title chip
	@override String get remove => 'Удалить';
}

// Path: createModal.fields
class _Translations$createModal$fields$ru extends Translations$createModal$fields$en {
	_Translations$createModal$fields$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get altTitles => 'Альтернативные названия';
	@override String get author => 'Автор';
	@override late final _Translations$createModal$fields$bookFormats$ru bookFormats = _Translations$createModal$fields$bookFormats$ru._(_root);
	@override String get coverUrl => 'Обложка';
	@override String get currentVolume => 'Текущий том';
	@override String get durationMinutes => 'Длительность (мин.)';
	@override String get episodes => 'Эпизоды';
	@override String get finishedAt => 'Завершение';
	@override String get format => 'Формат';
	@override String get hoursPlayed => 'Часы';
	@override String get isAnime => 'Это аниме?';
	@override String get network => 'Сеть';
	@override String get notes => 'Заметки';
	@override String get platform => 'Платформа';
	@override String get score => 'Оценка';
	@override String get season => 'Сезон';
	@override String get startedAt => 'Начало';
	@override String get studio => 'Студия';
	@override String get title => 'Название';
	@override String get totalChapters => 'Главы';
	@override String get totalPages => 'Страницы';
	@override String get totalVolumes => 'Тома';
	@override String get type => 'Тип';
}

// Path: createModal.imagesModule
class _Translations$createModal$imagesModule$ru extends Translations$createModal$imagesModule$en {
	_Translations$createModal$imagesModule$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get createModeHint => 'Загрузка файлов и галерея обложек станут доступны после создания записи';
	@override String get dropHere => 'Нажмите или перетащите изображения сюда';
	@override String get multiUrlsPlaceholder => 'https://… (по одной ссылке в строке)';
}

// Path: createModal.modules
class _Translations$createModal$modules$ru extends Translations$createModal$modules$en {
	_Translations$createModal$modules$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get altTitles => 'Альтернативные названия';
	@override String get base => 'Базовые данные';
	@override String get category => 'Категория';
	@override String get images => 'Обложки и изображения';
	@override String get main => 'Основные данные и категория';
	@override String get notes => 'Заметки';
	@override String get quotes => 'Цитаты и выписки';
}

// Path: createModal.placeholders
class _Translations$createModal$placeholders$ru extends Translations$createModal$placeholders$en {
	_Translations$createModal$placeholders$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get author => 'Автор';
	@override String get network => 'Стриминг или телеканал';
	@override String get notes => 'Личные заметки';
	@override String get platform => 'PC, PlayStation, Switch';
	@override String get season => 'Название сезона';
	@override String get studio => 'Студия';
	@override String get title => 'Например, The Witcher 3';
}

// Path: createModal.validation
class _Translations$createModal$validation$ru extends Translations$createModal$validation$en {
	_Translations$createModal$validation$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get coverUrlInvalid => 'Обложка: ссылка http(s) или локальный путь, например /media-assets/...';
	@override String get titleRequired => 'Укажите название.';
}

// Path: createModal.workspaceWindow
class _Translations$createModal$workspaceWindow$ru extends Translations$createModal$workspaceWindow$en {
	_Translations$createModal$workspaceWindow$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Collapse an expanded edit module window
	@override String get collapse => 'Свернуть';

	/// Expand a docked edit module window
	@override String get expand => 'Развернуть';
}

// Path: detail.activityModal
class _Translations$detail$activityModal$ru extends Translations$detail$activityModal$en {
	_Translations$detail$activityModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Close button in media activity history modal
	@override String get close => 'Закрыть';

	/// Confirm button when deleting an activity log entry
	@override String get deleteConfirmBtn => 'Удалить';

	/// Label before date picker in activity modal
	@override String get filterByDateLabel => 'Фильтр по дате:';
}

// Path: detail.formats
class _Translations$detail$formats$ru extends Translations$detail$formats$en {
	_Translations$detail$formats$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get manga => 'Манга';
	@override String get movie => 'Фильм';
	@override String get music => 'Клип';
	@override String get novel => 'Ранобэ';
	@override String get ona => 'ONA';
	@override String get oneShot => 'Ваншот';
	@override String get ova => 'OVA';
	@override String get special => 'Спешл';
	@override String get tv => 'Сериал';
}

// Path: detail.gameAchievements
class _Translations$detail$gameAchievements$ru extends Translations$detail$gameAchievements$en {
	_Translations$detail$gameAchievements$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Достижения';
	@override String unlockedCountLabel({required String title, required String count}) => '${title}, Получено: ${count}';
	@override String totalCountLabel({required String title, required String count}) => '${title}, Всего достижений: ${count}';
	@override String get searchPlaceholder => 'Поиск достижений по названию и описанию...';
	@override String get noResults => 'Достижения не найдены';
	@override String get notLoaded => 'Достижения не загружены. Обновите метаданные, чтобы получить их.';
	@override String get clearAll => 'Снять все';
	@override String get clearAllTooltip => 'Снять отметки со всех достижений';
	@override String get markAll => 'Отметить все';
	@override String get markAllTooltip => 'Отметить все достижения';
	@override String get sync => 'Обновить';
	@override String get syncTooltip => 'Синхронизировать достижения со Steam';
	@override String get syncSuccess => 'Достижения Steam синхронизированы';
	@override String get syncFailed => 'Не удалось синхронизировать достижения Steam';
	@override String get syncNotLoaded => 'Синхронизируйте достижения со Steam, чтобы загрузить их.';
	@override String get syncEmpty => 'В Steam у этой игры нет достижений.';
	@override String get unlockedTooltip => 'Получено (нажмите, чтобы снять)';
	@override String get lockedTooltip => 'Не получено (нажмите, чтобы отметить)';
	@override String pageSummary({required int page, required int totalPages, required int visible, required int total}) => 'Страница ${page} из ${totalPages} (показано ${visible} из ${total} достижений)';
	@override String get previousPage => 'Назад';
	@override String get nextPage => 'Вперед';
}

// Path: detail.mangaFormats
class _Translations$detail$mangaFormats$ru extends Translations$detail$mangaFormats$en {
	_Translations$detail$mangaFormats$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get light_novel => 'Ранобэ';
	@override String get manga => 'Манга';
	@override String get manhua => 'Маньхуа';
	@override String get manhwa => 'Манхва';
	@override String get novel => 'Новелла';
	@override String get oel => 'Oel-манга';
	@override String get web_novel => 'Веб-новелла';
}

// Path: detail.previewModal
class _Translations$detail$previewModal$ru extends Translations$detail$previewModal$en {
	_Translations$detail$previewModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get addToLibrary => 'Добавить в библиотеку';
	@override String get addingToLibrary => 'Добавление…';
	@override String get author => 'Автор';

	/// Chapter count badge in the external search preview modal ({count})
	@override String chaptersCount({required num count}) => 'Глав: ${count}';

	/// Close button in external detail preview modal
	@override String get close => 'Закрыть';

	@override String get count => 'Количество';
	@override String get description => 'Описание';

	/// Episode count badge in the external search preview modal ({count})
	@override String episodesCount({required num count}) => 'Эпизодов: ${count}';

	/// Expandable episode list header with total count ({count})
	@override String episodesList({required num count}) => 'Список эпизодов (${count})';

	@override String get initialStatus => 'Начальный статус';

	/// Field label before initial status selector
	@override String get initialStatusLabel => 'Начальный статус:';

	@override String get noData => 'Нет данных';
	@override String get noDescription => 'Описание отсутствует';
	@override String get noRatings => 'Рейтинг: Нет данных';
	@override String get platform => 'Платформа';
	@override String get studio => 'Студия / Сеть';
	@override String get year => 'Год';
}

// Path: detail.relatedPreview
class _Translations$detail$relatedPreview$ru extends Translations$detail$relatedPreview$en {
	_Translations$detail$relatedPreview$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Close button in related media preview modal
	@override String get close => 'Закрыть';
}

// Path: detail.relations
class _Translations$detail$relations$ru extends Translations$detail$relations$en {
	_Translations$detail$relations$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get adaptation => 'Адаптация';
	@override String get alternative => 'Альтернатива';
	@override String get character => 'Спецвыпуск';
	@override String get other => 'Связанное';
	@override String get prequel => 'Приквел';
	@override String get sequel => 'Сиквел';
	@override String get sideStory => 'Спин-офф';
	@override String get spinOff => 'Спин-офф';
	@override String get summary => 'Рекап';
}

// Path: detail.releaseStatuses
class _Translations$detail$releaseStatuses$ru extends Translations$detail$releaseStatuses$en {
	_Translations$detail$releaseStatuses$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get cancelled => 'Отменён';
	@override String get finished => 'Завершён';
	@override String get hiatus => 'Приостановлен';
	@override String get notYetReleased => 'Анонс';
	@override String get releasing => 'Онгоинг';
}

// Path: dropReason.reasons
class _Translations$dropReason$reasons$ru extends Translations$dropReason$reasons$en {
	_Translations$dropReason$reasons$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get abandoned => 'Заброшено автором / Заморожено';
	@override String get annoying_characters => 'Бесячие персонажи / Клише';
	@override String get art_downgrade => 'Испортилась рисовка';
	@override String get bad_perf => 'Баги / Плохая оптимизация';
	@override String get bad_plot => 'Разочаровал сюжет / Слитый финал';
	@override String get bad_translation => 'Ужасный / Машинный перевод';
	@override String get boring => 'Скучно / Затянуто';
	@override String get fillers => 'Филлеры / Вода';
	@override String get grind => 'Унылый гринд / Однообразие';
	@override String get lost_interest => 'Пропал интерес / Остыл';
	@override String get no_time => 'Нехватка времени / Усталость';
	@override String get other => 'Другая причина';
	@override String get too_hard => 'Непроходимо / Слишком сложно';
	@override String get unspecified => 'Не указана';
}

// Path: goals.modal
class _Translations$goals$modal$ru extends Translations$goals$modal$en {
	_Translations$goals$modal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get categoryAll => 'Всё подряд';
	@override String get categoryField => 'Категория';
	@override String get create => 'Создать цель';
	@override String get createFailed => 'Не удалось создать цель';
	@override String get createTitle => 'Новая цель';
	@override String get customTab => 'Своя цель';
	@override String get descriptionField => 'Описание (необязательно)';
	@override String get iconField => 'Иконка';
	@override String get targetField => 'Целевое число';

	/// Quick goal template title: watch {n} anime
	@override String templateAnime({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Посмотреть ${n} аниме',
		many: 'Посмотреть ${n} аниме',
		one: 'Посмотреть ${n} аниме',
		other: 'Посмотреть ${n} аниме',
		zero: 'Посмотреть ${n} аниме',
	);

	/// Quick goal template title: read {n} books
	@override String templateBooks({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Прочитать ${n} книги',
		many: 'Прочитать ${n} книг',
		one: 'Прочитать ${n} книгу',
		other: 'Прочитать ${n} книги',
		zero: 'Прочитать ${n} книг',
	);

	/// Quick goal template title: finish {n} games
	@override String templateGames({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Пройти ${n} игры',
		many: 'Пройти ${n} игр',
		one: 'Пройти ${n} игру',
		other: 'Пройти ${n} игры',
		zero: 'Пройти ${n} игр',
	);

	/// Quick goal template title: watch {n} pre-2000 movies
	@override String templateRetro({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n,
		few: 'Ретро-марафон: ${n} фильма до 2000 года',
		many: 'Ретро-марафон: ${n} фильмов до 2000 года',
		one: 'Ретро-марафон: ${n} фильм до 2000 года',
		other: 'Ретро-марафон: ${n} фильма до 2000 года',
		zero: 'Ретро-марафон: ${n} фильмов до 2000 года',
	);

	@override String get templatesTab => 'Быстрые шаблоны';
	@override String get titleField => 'Название';
	@override String get yearField => 'Год';
}

// Path: importModal.mangalibAuth
class _Translations$importModal$mangalibAuth$ru extends Translations$importModal$mangalibAuth$en {
	_Translations$importModal$mangalibAuth$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get authFailed => 'Не удалось открыть окно авторизации MangaLib';
	@override String get browserTimingHint => 'Если вы только что вошли на сайте, подождите 10–15 секунд или обновите вкладку в Zen Browser, чтобы браузер сохранил сессию на диск.';
	@override String get checking => 'Проверяем сохранённый токен…';
	@override String get connected => 'Аккаунт подключен';

	/// Badge showing the connected SocialLib profile id ({id})
	@override String connectedAs({required String id}) => 'Профиль ${id}';

	@override String get connectedToast => 'MangaLib успешно подключен!';

	/// Connected SocialLib status line including user {id}
	@override String connectedWithId({required String id}) => 'Аккаунт подключен · ID: ${id}';

	@override String get detectButton => 'Подхватить сессию';
	@override String get detectFailedToast => 'Не удалось проверить браузерные профили';
	@override String get detectFromBrowser => 'Подхватить сессию из браузера';
	@override String get detectHint => 'Подхватим сессию из Zen Browser, Firefox или Chromium — токен остаётся на этом устройстве.';
	@override String get detectNotFound => 'Сессия не найдена. Войдите на сайте lib.social и повторите';
	@override String get detectTitle => 'Авторизация MangaLib (SocialLib)';
	@override String get disconnectedToast => 'Аккаунт MangaLib отключён';
	@override String get enterOtherId => 'Ввести другой ID / ссылку';
	@override String get importNow => 'Импортировать закладки';
	@override String get loginShort => 'Войти';
	@override String get logout => 'Выйти';
	@override String get manualTokenPlaceholder => 'Bearer-токен SocialLib (eyJ…)';
	@override String get manualTokenSave => 'Сохранить токен';
	@override String get manualTokenTitle => 'Ввести токен вручную';
	@override String get oneClickHint => 'Токен уже сохранён — закладки скачиваются напрямую с API SocialLib без браузера и Cloudflare.';
	@override String get openLoginPage => 'Войти на lib.social';
	@override String get profileInputLabel => 'ID пользователя или ссылка на профиль MangaLib';
	@override String get profileInputPlaceholder => 'Напр. 123456 или https://mangalib.me/ru/users/123456';
	@override String get reconnect => 'Сменить аккаунт';
	@override String get refreshSession => 'Обновить сессию';
	@override String get saveFailed => 'Не удалось сохранить токен MangaLib';
	@override String get sessionActive => 'Сессия SocialLib активна';
	@override String get sessionReadyHint => 'Токен подключён. Выберите нужные сайты и папки ниже и нажмите «Начать импорт».';
	@override String get userIdRequired => 'Укажите User ID или ссылку на профиль SocialLib.';
}

// Path: importModal.preview
class _Translations$importModal$preview$ru extends Translations$importModal$preview$en {
	_Translations$importModal$preview$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Предпросмотр импорта';
	@override String get subtitle => 'Проверьте список и выберите тайтлы для переноса в медиатеку';
	@override String foundLabel({required num count}) => 'Найдено: ${count}';
	@override String selectedLabel({required num count}) => 'Выбрано к импорту: ${count}';
	@override String existingLabel({required num count}) => 'Уже в медиатеке: ${count}';
	@override String allChip({required num count}) => 'Все (${count})';
	@override String get allSitesChip => 'Все сайты';
	@override String get searchPlaceholder => 'Поиск по названию, оригиналу или автору…';
	@override String get selectAllVisible => 'Выбрать все видимые';
	@override String get deselectAllVisible => 'Снять выбор с видимых';
	@override String get uncheckExisting => 'Снять галочки с уже существующих в медиатеке';
	@override String get alreadyInLibrary => 'Уже в медиатеке';
	@override String alreadyInLibraryNamed({required String title}) => 'Уже в библиотеке: «${title}»';
	@override String newFilterChip({required num count}) => 'Новые (${count})';
	@override String existingFilterChip({required num count}) => 'Уже в библиотеке (${count})';
	@override String clarifyFilterChip({required num count}) => 'Требуют уточнения (${count})';
	@override String get probableDuplicateBadge => 'Возможный дубликат';
	@override String get importSideLabel => 'Импорт:';
	@override String get librarySideLabel => 'В библиотеке:';
	@override String get actionMerge => 'Объединить';
	@override String get actionClarify => 'В «Уточнить»';
	@override String get actionCreateNew => 'Добавить отдельно';
	@override String get actionSkip => 'Пропустить';
	@override String matchPercentBadge({required num percent}) => '${percent}% совпадение';
	@override String ratingLabel({required num score}) => 'Оценка: ${score}';
	@override String get emptyFilter => 'По текущим фильтрам тайтлов не найдено';
	@override String get cancel => 'Отмена';
	@override String commitButton({required num count}) => 'Импортировать выбранные (${count})';
	@override String get committing => 'Импортируем...';
	@override String get presetAll => 'Выбрать всё';
	@override String get presetNone => 'Ничего';
	@override String get presetOnlyCompletedGame => 'Только пройденное';
	@override String get presetOnlyCompletedVideo => 'Только просмотренное';
	@override String get presetOnlyCompletedReading => 'Только прочитанное';
	@override String get presetOnlyCompletedMixed => 'Только завершённое';
	@override String get hintOnlyCompletedGame => 'По умолчанию отмечено «Пройдено». Остальное добавьте вручную.';
	@override String get hintOnlyCompletedVideo => 'По умолчанию отмечено «Просмотрено». Остальное добавьте вручную.';
	@override String get hintOnlyCompletedReading => 'По умолчанию отмечено «Прочитано». Остальное добавьте вручную.';
	@override String get hintOnlyCompletedMixed => 'По умолчанию отмечены завершённые тайтлы. Остальное добавьте вручную.';
	@override late final _Translations$importModal$preview$statuses$ru statuses = _Translations$importModal$preview$statuses$ru._(_root);
	@override String get unnamedList => 'Список';
	@override String hoursShort({required String hours}) => '${hours} ч.';
	@override String get notStarted => 'Не начато';
	@override String get chapterPrefix => 'Гл.';
	@override String get episodePrefix => 'Эп.';
	@override String progressOfTotal({required String unit, required int count, required int total}) => '${unit} ${count} из ${total}';
	@override String visibleSelectionSummary({required int visible, required int selected}) => '${visible} в списке · ${selected} выбрано';
	@override String statusFilter({required String status}) => 'Статус: ${status}';
	@override String siteFilter({required String site}) => 'Сайт: ${site}';
	@override String get sortDefault => 'По умолчанию';
	@override String get sortTitle => 'По названию А–Я';
	@override String get sortSite => 'По сайту';
	@override String get nothingFound => 'Ничего не найдено.';
	@override String get clearFilters => 'Сбросить фильтры';
	@override String get importInstructions => 'Выберите, что перенести в медиатеку. Статусы можно поменять до импорта.';
	@override String get foundCaption => 'Найдено';
	@override String get selectedCaption => 'Выбрано';
	@override String get searchTitleOrOriginal => 'Поиск по названию или оригиналу';
	@override String allSitesCount({required int count}) => 'Все сайты (${count})';
	@override String get filterAll => 'Все';
	@override String get filterOnlyNew => 'Только новые';
	@override String get filterNeedsReview => 'Требует уточнения';
	@override String removedWarning({required String status}) => '⚠ Удалённые будут добавлены как «${status}»';
	@override String importingCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: 'Импортируем… ${count} тайтл',
		few: 'Импортируем… ${count} тайтла',
		many: 'Импортируем… ${count} тайтлов',
		other: 'Импортируем… ${count} тайтлов',
	);
	@override String get nothingSelected => 'Ничего не выбрано';
	@override String willImportCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: 'Будет добавлен ${count} тайтл',
		few: 'Будет добавлено ${count} тайтла',
		many: 'Будет добавлено ${count} тайтлов',
		other: 'Будет добавлено ${count} тайтлов',
	);
	@override String get selectGroupsOrTitles => 'Отметьте группы слева или тайтлы справа';
	@override String importCountButton({required int count}) => 'Импортировать (${count})';
	@override String get quickActions => 'Быстрые действия';
	@override String get chapterUnit => 'гл.';
	@override String get episodeUnit => 'эп.';
}

// Path: mediaDetailUi.bookEdition
class _Translations$mediaDetailUi$bookEdition$ru extends Translations$mediaDetailUi$bookEdition$en {
	_Translations$mediaDetailUi$bookEdition$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get heading => 'Об издании';
	@override String get publisher => 'Издатель';
	@override String get totalPages => 'Всего страниц';
	@override String pageCount({required int count}) => '${count} стр.';
	@override String get published => 'Год публикации';
	@override String get language => 'Язык';
	@override String get defaultFormat => 'Электронная книга';
	@override String get copyIsbn => 'Копировать ISBN';
	@override String get isbnCopied => 'ISBN скопирован';
	@override String get copied => 'Скопировано';
	@override String get copy => 'Копировать';
}

// Path: mediaDetailUi.movieStatus
class _Translations$mediaDetailUi$movieStatus$ru extends Translations$mediaDetailUi$movieStatus$en {
	_Translations$mediaDetailUi$movieStatus$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get heading => 'Хронометраж и статус';
	@override String minutes({required int minutes}) => '${minutes} мин.';
	@override String approximateRuntime({required int hours, required int minutes}) => '~${hours} ч. ${minutes} мин.';
	@override String get quickChange => 'Быстрая смена статуса';
	@override String get watchedOn => 'Где смотрено:';
}

// Path: mediaDetailUi.relations
class _Translations$mediaDetailUi$relations$ru extends Translations$mediaDetailUi$relations$en {
	_Translations$mediaDetailUi$relations$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get chooseSource => 'Выберите источник';
	@override String get loadRelated => 'Загрузить связанные';
	@override String get loadRecommendations => 'Получить рекомендации';
	@override String get relatedSource => 'Источник связанных';
	@override String sourceValue({required String name}) => 'Источник: ${name}';
	@override String get retry => 'Попробовать снова';
	@override String get empty => 'Связанные произведения не найдены.';
	@override String get offline => 'Для загрузки связанных произведений выйдите из автономного режима.';
	@override String get unavailable => 'Среди включённых источников нет связанных произведений для этого тайтла.';
}

// Path: mediaDetailUi.relink
class _Translations$mediaDetailUi$relink$ru extends Translations$mediaDetailUi$relink$en {
	_Translations$mediaDetailUi$relink$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get hint => 'Найдите тот же тайтл в другом провайдере и привяжите его к этой записи.';
	@override String get titlePlaceholder => 'Название тайтла…';
	@override String get searchProvider => 'Искать в сервисе';
	@override String get currentSource => 'Текущий источник';
	@override String get tooShort => 'Введите хотя бы 2 символа.';
	@override String get empty => 'Ничего не найдено. Попробуйте другое название.';
	@override String get link => 'Привязать';
}

// Path: mediaDetailUi.fillMissing
class _Translations$mediaDetailUi$fillMissing$ru extends Translations$mediaDetailUi$fillMissing$en {
	_Translations$mediaDetailUi$fillMissing$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get cover => 'Обложка';
	@override String get found => 'найдено';
	@override String get release => 'Дата выхода';
	@override String get end => 'Дата окончания';
	@override String get duration => 'Хронометраж';
	@override String minutes({required int minutes}) => '${minutes} мин.';
	@override String get pageCount => 'Количество страниц';
	@override String pages({required int count}) => '${count} стр.';
	@override String get chapterCount => 'Количество глав';
	@override String chapters({required int count}) => '${count} гл.';
	@override String get cast => 'Актёры';
	@override String get preview => 'Предпросмотр данных';
	@override String get checking => 'Проверка источника...';
	@override String get allFilled => '✓ Все основные поля тайтла уже заполнены.';
	@override String get noSourceData => 'нет данных в источнике';
	@override String get willFill => 'будет заполнено';
}

// Path: mediaDetailUi.creator
class _Translations$mediaDetailUi$creator$ru extends Translations$mediaDetailUi$creator$en {
	_Translations$mediaDetailUi$creator$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String averageScore({required String score}) => 'Средняя оценка: ${score}';
	@override String get searchOtherWorks => 'Искать другие работы в базе';
	@override String get inLibrary => 'В вашей коллекции:';
	@override String get completed => 'Завершено:';
}

// Path: searchModal.actions
class _Translations$searchModal$actions$ru extends Translations$searchModal$actions$en {
	_Translations$searchModal$actions$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Button on search result card to add title to library
	@override String get addToLibrary => 'Добавить';

	/// Loading label while adding search result to library
	@override String get addingToLibrary => 'Добавление…';
}

// Path: searchModal.countUnits
class _Translations$searchModal$countUnits$ru extends Translations$searchModal$countUnits$en {
	_Translations$searchModal$countUnits$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get anime => 'эп.';
	@override String get book => 'стр.';
	@override String get game => 'ч.';
	@override String get manga => 'гл.';
	@override String get movie => 'мин.';
	@override String get tvshow => 'эп.';
}

// Path: settingsModal.apiTokens
class _Translations$settingsModal$apiTokens$ru extends Translations$settingsModal$apiTokens$en {
	_Translations$settingsModal$apiTokens$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get badgeAllEndpoints => 'Все эндпоинты';

	/// Badge showing excluded endpoint scopes ({scopes})
	@override String badgeExceptPrefix({required String scopes}) => 'Кроме: ${scopes}';

	@override String get badgeFullAccess => 'Полный доступ';
	@override String get badgeNoOps => 'Нет операций';

	/// Badge showing allowed endpoint scopes ({scopes})
	@override String badgeOnlyPrefix({required String scopes}) => 'Только: ${scopes}';

	@override String get cancel => 'Отмена';
	@override String get closeModal => 'Я сохранил токен';
	@override String get copied => 'Скопировано!';
	@override String get copyToken => 'Скопировать';
	@override String get createButton => 'Сгенерировать новый токен';
	@override String get created => 'Создан';

	/// API token creation date metadata ({date})
	@override String createdAtValue({required String date}) => 'Создан: ${date}';

	@override String get createdToast => 'Токен создан';
	@override String get description => 'Используйте токены для интеграции с Home Assistant, Telegram-ботами, скриптами автоматизации и внешними приложениями.';
	@override String get docsButton => 'Документация API (/api/docs)';
	@override String get editButton => 'Изменить права';
	@override String get editModalTitle => 'Настроить права токена';
	@override String get emptyState => 'У вас пока нет активных API-токенов';
	@override String get endpointRuleLabel => 'Доступ к эндпоинтам';
	@override String get expiresAt => 'Истекает';

	/// API token expiration date metadata ({date})
	@override String expiresAtValue({required String date}) => 'Истекает: ${date}';

	@override String get expiresInDaysLabel => 'Срок действия (дней, опционально)';
	@override String get expiresInDaysPlaceholder => 'Бессрочно';
	@override String get generateSubmit => 'Сгенерировать';
	@override String get generating => 'Генерация...';
	@override String get lastUsed => 'Использовался';

	/// API token last-used date metadata ({date})
	@override String lastUsedValue({required String date}) => 'Использовался: ${date}';

	@override String get modalTitle => 'Новый токен доступа';
	@override String get nameLabel => 'Название токена';
	@override String get namePlaceholder => 'Например: Home Assistant в гостиной';
	@override String get neverExpires => 'Бессрочно';
	@override String get neverUsed => 'Никогда';
	@override String get opDelete => 'Удаление (DELETE)';
	@override String get opDeleteShort => 'Удаление';
	@override String get opRead => 'Чтение (GET)';
	@override String get opReadShort => 'Чтение';
	@override String get opWrite => 'Запись и редактирование (POST / PUT / PATCH)';
	@override String get opWriteShort => 'Запись';
	@override String get operationsLabel => 'Разрешённые операции';
	@override String get policyDescription => 'Определяет, для каких сетевых подключений сервер требует заголовок Authorization / X-Api-Key.';
	@override late final _Translations$settingsModal$apiTokens$policyModes$ru policyModes = _Translations$settingsModal$apiTokens$policyModes$ru._(_root);
	@override String get policySavedToast => 'Политика доступа обновлена';
	@override String get policyTitle => 'Режим проверки токенов (Требовать токен)';
	@override String get revokeButton => 'Отозвать';
	@override String get revokeConfirmText => 'Все приложения, использующие этот токен, мгновенно потеряют доступ.';
	@override String get revokeConfirmTitle => 'Отозвать токен?';
	@override String get revokedToast => 'Токен успешно отозван';
	@override String get revoking => 'Отзыв...';
	@override String get ruleAll => 'Все разделы';
	@override String get ruleAllowList => 'Только выбранные';
	@override String get ruleDenyList => 'Все, кроме выбранных';
	@override String get saveChanges => 'Сохранить права';
	@override String get savingChanges => 'Сохранение...';
	@override late final _Translations$settingsModal$apiTokens$scopes$ru scopes = _Translations$settingsModal$apiTokens$scopes$ru._(_root);
	@override String get scopesLabel => 'Разделы API';
	@override String get scopesValidationError => 'Выберите хотя бы один раздел API.';
	@override String get selfLockoutAutoCreateButton => 'Создать токен и привязать к профилю';
	@override String get selfLockoutBoundToast => 'Токен создан и привязан к текущему профилю';
	@override String get selfLockoutConfirmOnlyButton => 'Включить без привязки';
	@override String get selfLockoutDesc => 'В текущем профиле подключения ещё не задан API-токен. Если включить режим «Всегда» без токена, интерфейс потеряет доступ к серверу до ввода токена вручную.';
	@override String get selfLockoutTitle => 'В профиле нет API-токена';
	@override String get title => 'API и доступ';
	@override String get updatedToast => 'Права токена обновлены';
	@override String get warningText => 'Обязательно скопируйте этот токен сейчас. В целях безопасности вы больше никогда не сможете его увидеть!';
	@override String get warningTitle => 'Внимание!';
	@override String get invalidExpirationDays => 'Укажите допустимое количество дней (целое число больше нуля).';
}

// Path: settingsModal.appearance
class _Translations$settingsModal$appearance$ru extends Translations$settingsModal$appearance$en {
	_Translations$settingsModal$appearance$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get blurredCoverSources => 'Скрывать обложки для источников';
	@override String get blurredCoverSourcesDescription => 'Обложки выбранных источников размываются автоматически. Правый клик по обложке позволяет изменить настройку для отдельного тайтла.';
	@override late final _Translations$settingsModal$appearance$coverBlurPicker$ru coverBlurPicker = _Translations$settingsModal$appearance$coverBlurPicker$ru._(_root);
	@override String get quotesNotesTitle => 'Цитаты и заметки';
	@override String get quotesNotesStacked => 'Друг под другом';
	@override String get quotesNotesSideBySide => 'В два столбца (рядом)';
	@override String get editBlurredCoverSources => 'Выбрать источники';
	@override String get accentColorDescription => 'Выбор основной цветовой палитры и акцентов интерфейса';
	@override String get accentColorTitle => 'Акцентный цвет';
	@override String get appIconDescription => 'Выберите иконку для окна приложения или вкладки браузера';
	@override String get appIconTitle => 'Иконка приложения';
	@override String get comingSoon => 'Скоро';
	@override String get description => 'Персонализация интерфейса и оформления приложения';
	@override String get iconAltDescription => 'Второй вариант оформления';
	@override String get iconAltTitle => 'Альтернативная';
	@override String get iconDefaultDescription => 'Классическая фирменная иконка';
	@override String get iconDefaultTitle => 'Основная (Tsundoku)';

	/// Helper text under interface language selector
	@override String get languageDescription => 'Выберите основной язык для элементов управления и навигации';

	/// Section title for selecting interface language in Appearance settings
	@override String get languageTitle => 'Язык интерфейса';

	@override String get title => 'Внешний вид';
	@override String get russianLanguageName => 'Русский';
	@override String get englishLanguageName => 'English';
}

// Path: settingsModal.backup
class _Translations$settingsModal$backup$ru extends Translations$settingsModal$backup$en {
	_Translations$settingsModal$backup$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get cancelButton => 'Отмена';
	@override String get confirmButton => 'Да, восстановить базу';
	@override String get confirmModalTitle => 'Подтверждение восстановления';
	@override String get confirmModalWarning => 'Вы уверены, что хотите восстановить данные из выбранного архива? Текущая база данных и все файлы обложек будут перезаписаны. Это действие необратимо.';
	@override String get confirmationWord => 'УДАЛИТЬ';
	@override String get dangerZone => 'Опасная зона';
	@override String get exportButton => 'Скачать резервную копию';
	@override String get exportCsvButton => 'Скачать CSV';
	@override String get exportDataDescription => 'Выгрузите тайтлы в JSON или CSV и загрузите обратно через «Импорт → Custom». Для сериалов сохраняется общее число просмотренных серий. В таблицу попадает только текущее прохождение. Для сохранения истории повторов, сезонов, обложек и вложений используйте резервную копию ZIP.';
	@override String get exportDataTitle => 'Экспорт таблицы данных';
	@override String get exportDescription => 'Создает полный автономный архив вашей медиатеки: базу данных SQLite и все скачанные обложки в оригинальном качестве.';
	@override String get exportJsonButton => 'Скачать JSON';
	@override String get exportTitle => 'Экспорт резервной копии';
	@override String get exporting => 'Создание архива...';
	@override String get exportingTable => 'Экспорт...';
	@override String get keepApiKeys => 'Сохранить настроенные API-ключи';
	@override String get resetButton => 'Сбросить данные...';
	@override String get resetConfirmButton => 'Удалить всю медиатеку';
	@override String get resetDescription => 'Безвозвратно удалите выбранные категории или очистите всю медиатеку.';
	@override String get resetSuccess => 'Медиатека успешно очищена';
	@override String get resetCategoriesSuccess => 'Выбранные категории очищены';
	@override String get resetBatchRequiresUpdate => 'Обновите сервер, чтобы удалить несколько категорий за один раз.';
	@override String get resetSelectAll => 'Выбрать все категории';
	@override String resetSelectedButton({required int count}) => 'Удалить выбранное (${count})';
	@override String get resetTitle => 'Сброс медиатеки';
	@override String get resetWarning => 'Безвозвратно удаляет все тайтлы, списки, историю и обложки.';
	@override String get resetting => 'Очистка медиатеки...';
	@override String get restoreDescription => 'Восстановление полностью заменит текущую базу данных и сохраненные обложки данными из архива. Рекомендуется сначала сделать свежий бэкап.';
	@override String get restoreSuccess => 'База данных успешно восстановлена. Страница будет перезагружена...';
	@override String get restoreQueued => 'Архив проверен';
	@override String get restoreRestartDescription => 'Перезапустите сервер Tsundoku, чтобы применить бэкап. До перезапуска доступна текущая медиатека.';
	@override String get restoreTitle => 'Восстановление из резервной копии';
	@override String get restoring => 'Восстановление...';
	@override String get selectFileButton => 'Восстановить из файла...';
	@override String get selectedFileLabel => 'Выбранный файл:';
	@override String get title => 'Резервное копирование и восстановление';
	@override String typeToConfirm({required String word}) => 'Введите проверочное слово: ${word}';
	@override String get transferTitle => 'Перенос конфигурации (settings.jsonc)';
	@override String get transferDescription => 'Один файл со всеми настройками приложения: окно, внешний вид, пресеты импорта, темпы, источники и прокси. Экспортируйте его, чтобы перенести настройки на другое устройство (включая телефон), или импортируйте ранее сохранённый файл.';
	@override String get transferExportButton => 'Экспортировать settings.jsonc';
	@override String get transferImportButton => 'Импортировать settings.jsonc';
	@override String get transferExporting => 'Экспорт…';
	@override String get transferImporting => 'Применение…';
	@override String get transferImportSuccess => 'Настройки применены';
	@override String get transferImportSuccessDesc => 'settings.jsonc применён локально и на сервере.';
	@override String get transferImportInvalid => 'Файл не является корректным JSON/JSONC.';
	@override String get emptyArchive => 'Выбранный архив пуст.';
	@override String get transferExport => 'Экспортировать';
	@override String get transferImport => 'Импортировать';
}

// Path: settingsModal.closeBehavior
class _Translations$settingsModal$closeBehavior$ru extends Translations$settingsModal$closeBehavior$en {
	_Translations$settingsModal$closeBehavior$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Radio option title to prompt on window close
	@override String get ask => 'Спрашивать при закрытии (по умолчанию)';

	/// Description for Ask on close behavior
	@override String get askDescription => 'При закрытии окна крестиком показывать выбор: свернуть в трей или выйти.';

	@override String get description => 'Выберите, как Tsundoku должен вести себя при закрытии окна интерфейса';
	@override String get exit => 'Полный выход';
	@override String get exitDescription => 'При закрытии окна крестиком полностью останавливать сервер Tsundoku.';
	@override String get savedToast => 'Настройки приложения сохранены';
	@override String get title => 'Действие при закрытии окна';
	@override String get tray => 'Сворачивать в трей';
	@override String get trayDescription => 'Сервер продолжает работу в системном трее.';
}

// Path: settingsModal.confirmMemory
class _Translations$settingsModal$confirmMemory$ru extends Translations$settingsModal$confirmMemory$en {
	_Translations$settingsModal$confirmMemory$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get clear => 'Сбросить запомненные решения';
	@override String get clearedDesc => 'Все запомненные решения удалены — диалоги подтверждения будут спрашивать снова.';
	@override String get clearedTitle => 'Подтверждения сброшены';

	/// Hint explaining how many confirmation choices are remembered ({count})
	@override String hint({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: 'Запомнено ${count} решения. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.',
		many: 'Запомнено ${count} решений. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.',
		one: 'Запомнено ${count} решение. Кнопка ниже сбрасывает его — диалоги подтверждения будут спрашивать снова.',
		other: 'Запомнено ${count} решения. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.',
		zero: 'Нет запомненных решений: каждое подтверждение спрашивает заново.',
	);

	@override String get title => 'Запомненные подтверждения';
}

// Path: settingsModal.exitApp
class _Translations$settingsModal$exitApp$ru extends Translations$settingsModal$exitApp$en {
	_Translations$settingsModal$exitApp$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get button => 'Остановить Tsundoku (Выход)';
	@override String get closeClient => 'Закрыть Tsundoku';
	@override String get description => 'Полностью останавливает сервер Tsundoku, закрывает окно и выгружает иконку из трея.';
	@override String get title => 'Завершение работы';
}

// Path: settingsModal.launchMode
class _Translations$settingsModal$launchMode$ru extends Translations$settingsModal$launchMode$en {
	_Translations$settingsModal$launchMode$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get appWindow => 'Окно приложения';
	@override String get appWindowDescription => 'Открывает интерфейс в отдельном нативном окне без рамок браузера (144 FPS).';
	@override String get browserTab => 'Вкладка браузера';
	@override String get browserTabDescription => 'Открывает интерфейс как обычную вкладку в вашем браузере по умолчанию.';
	@override String get description => 'Как открывать интерфейс Tsundoku при запуске и из трея.';
	@override String get title => 'Режим отображения интерфейса';
}

// Path: settingsModal.reading
class _Translations$settingsModal$reading$ru extends Translations$settingsModal$reading$en {
	_Translations$settingsModal$reading$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get bookPageMinutes => 'Скорость чтения книг';
	@override String get bookSpeedValidation => 'Скорость чтения книг должна быть от 0.2 до 10.0 мин/стр';
	@override String get description => 'Индивидуальные параметры скорости чтения для расчета оставшегося времени и статистики.';
	@override String get mangaChapterMinutes => 'Скорость чтения манги';
	@override String get mangaSpeedValidation => 'Скорость чтения манги должна быть от 0.5 до 30.0 мин/гл';
	@override String get saveButton => 'Сохранить';
	@override String get savedToast => 'Настройки темпа чтения успешно сохранены';
	@override String get title => 'Темп чтения';
	@override String get bookPageMinutesCaption => 'По умолчанию: 1.5 мин/стр. · Диапазон: 0.2–10.0';
	@override String get bookPageMinutesUnit => 'мин/стр.';
	@override String get mangaChapterMinutesCaption => 'По умолчанию: 6.0 мин/гл. · Диапазон: 0.5–30.0';
	@override String get mangaChapterMinutesUnit => 'мин/гл.';
}

// Path: settingsModal.search
class _Translations$settingsModal$search$ru extends Translations$settingsModal$search$en {
	_Translations$settingsModal$search$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get dragHint => 'Перетащите для изменения порядка';

	/// Fallback priority badge for source position {order}
	@override String fallback({required num order}) => 'Резервный (${order})';

	@override String get moveDown => 'Вниз';
	@override String get moveUp => 'Вверх';
	@override late final _Translations$settingsModal$search$navCategories$ru navCategories = _Translations$settingsModal$search$navCategories$ru._(_root);
	@override String get orderHint => 'Настройте порядок отображения групп категорий при общем поиске.';
	@override String get orderTitle => 'Порядок категорий в поиске «Все»';

	/// Badge marking the #1 primary search provider for a media type
	@override String get primary => 'Основной';

	@override String get prioritySaved => 'Приоритет источников сохранён';
	@override String get saved => 'Порядок сохранён';
	@override String get sourcePriorityHint => 'Отключённые источники сохраняют место в списке. Поиск пропускает их и при отсутствии результатов переходит к следующему источнику.';
	@override String get sourcePriorityTitle => 'Приоритет источников по типам';
	@override String get kinopoisk => 'Кинопоиск';
	@override String get offlineDatabase => 'Офлайн-база';
}

// Path: settingsModal.sources
class _Translations$settingsModal$sources$ru extends Translations$settingsModal$sources$en {
	_Translations$settingsModal$sources$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override Map<String, String> get providerDescriptions => {
		'anilist': 'Каталог и оценки аниме и манги',
		'imdb': 'Каталог фильмов и сериалов',
		'kinopoisk': 'Российские и зарубежные фильмы и сериалы, оценки зрителей',
		'kitsu': 'Оценки аниме и манги от сообщества',
		'livelib': 'Русскоязычный каталог книг и оценки читателей',
		'mangadex': 'Главы, тома и оценки манги и манхвы',
		'mangalib': 'Каталог манги и онлайн-читалка',
		'mangaupdates': 'Каталог и оценки манги и манхвы',
		'openlibrary': 'Каталог книг и оценки читателей',
		'rawg': 'Каталог и оценки видеоигр',
		'shikimori': 'Каталог аниме и манги с оценками сообщества',
		'simkl': 'Каталог аниме, фильмов и сериалов с оценками и историей просмотров',
		'sociallib': 'Общий каталог MangaLib, RanobeLib и AnimeLib',
		'steam': 'Игры для ПК и достижения. Ключ Web API открывает полную базу достижений и синхронизацию по SteamID64.',
		'tmdb': 'Каталог и оценки фильмов и сериалов',
	};
	@override late final _Translations$settingsModal$sources$browserSession$ru browserSession = _Translations$settingsModal$sources$browserSession$ru._(_root);
	@override String get currentKey => 'Текущий ключ:';

	/// Prefix label before masked API key
	@override String get currentKeyColon => 'Текущий ключ: ';

	@override String get description => 'Источники данных для поиска и синхронизации метаданных.';

	/// Button to disable an external metadata source
	@override String get disable => 'Отключить';

	@override String get disabledBadge => 'Отключен';

	/// Button to enable an external metadata source
	@override String get enable => 'Включить';

	@override String get enabledBadge => 'Включен';
	@override String get filterAll => 'Все типы';
	@override String get filterLabel => 'Фильтр по типу';

	/// Label before media type filter chips in Sources tab
	@override String get filterLabelColon => 'Фильтр по типу:';

	@override String get inputPlaceholder => 'Введите API ключ...';
	@override String get keyConfigured => 'Ключ настроен (зашифрован в SQLite)';
	@override String get keyMissing => 'Ключ не задан';
	@override String get keyRequired => 'Требуется API ключ';
	@override String get kindApi => 'Официальные API';
	@override String get kindScrapers => 'Веб-парсеры сайтов';
	@override String get noKeyRequired => 'Ключ не требуется';
	@override late final _Translations$settingsModal$sources$offline$ru offline = _Translations$settingsModal$sources$offline$ru._(_root);
	@override String get optionalKey => 'Ключ необязателен';
	@override String get optionalKeyHint => 'Ключ необязателен (поиск, обложки и достижения работают без него). Нужен только для импорта вашей библиотеки по SteamID';

	/// Count of enabled/available providers for a media type ({count})
	@override String providersCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		few: '${count} источника',
		many: '${count} источников',
		one: '${count} источник',
		other: '${count} источника',
		zero: '${count} источников',
	);

	@override late final _Translations$settingsModal$sources$proxy$ru proxy = _Translations$settingsModal$sources$proxy$ru._(_root);
	@override String get replaceKeyPlaceholder => 'Заменить API ключ...';
	@override String get saveError => 'Ошибка при сохранении ключа';
	@override String get saveKey => 'Сохранить ключ';
	@override String get saved => 'Ключ успешно сохранён и зашифрован в базе данных';

	/// Loading label while saving a source API key
	@override String get savingKey => 'Сохранение…';

	@override String get scraperBadge => 'Веб-парсер (Без API)';
	@override String get scraperEmptyText => 'Веб-парсеры позволяют находить и добавлять тайтлы с площадок, у которых нет публичного API (в стиле расширений Mihon/Tachiyomi). Когда такие источники появятся, они будут перечислены здесь — со своим тумблером и проверкой доступности.';
	@override String get scraperEmptyTitle => 'Веб-парсеров пока нет';

	/// Toast title when {source} is disabled
	@override String sourceDisabledStatus({required String source}) => '${source}: Отключен';

	/// Toast title when {source} is enabled
	@override String sourceEnabledStatus({required String source}) => '${source}: Включен';

	@override String get testConnection => 'Проверить связь';
	@override String get testFailed => 'Ошибка подключения';

	/// Connection test success badge with round-trip latency in ms ({ms})
	@override String testSuccess({required num ms}) => 'Доступен (${ms} мс)';

	@override String get testing => 'Проверка...';
	@override String get title => 'Поддерживаемые источники';
}

// Path: settingsModal.storage
class _Translations$settingsModal$storage$ru extends Translations$settingsModal$storage$en {
	_Translations$settingsModal$storage$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get coversPathLabel => 'Обложки:';
	@override String get customPathLabel => 'Путь к данным';
	@override String get customPathPlaceholder => '/путь/к/данным';
	@override String get dbPathLabel => 'База данных:';
	@override String get description => 'Выберите, где приложение хранит базу данных, обложки и логи. Изменение вступает в силу после перезапуска.';
	@override String get franchiseDoneToast => 'Поиск по библиотеке завершён';
	@override String get franchiseRescanButton => 'Быстрый поиск по библиотеке';
	@override String get franchiseRescanDescription => 'Ищет возможные франшизы по данным библиотеки и сохранённым связям.';
	@override String get franchiseRescanTitle => 'Предложения по франшизам';
	@override String franchiseScanSummary({required num scanned, required num suggestions}) => 'Проверено тайтлов: ${scanned}. Новых предложений: ${suggestions}.';
	@override String get franchiseCountingTitle => 'Подсчёт франшиз в статистике';
	@override String get franchiseCountingDescription => 'Объём чтения и просмотров всегда суммируется по всем тайтлам франшизы.';
	@override String get franchiseCountAsOne => 'Как 1 сущность';
	@override String get franchiseCountMembers => 'Каждый экземпляр отдельно';
	@override String get logsPathLabel => 'Логи:';
	@override String get migrateLabel => 'Перенести существующие данные в новое место';
	@override String get modeCustom => 'Свой путь';
	@override String get modeDefault => 'По умолчанию (системная папка)';
	@override String get modePortable => 'Рядом с программой (portable)';
	@override String get saveButton => 'Сохранить и перезапустить';
	@override String get savedToast => 'Настройки сохранены. Приложение перезапустится...';
	@override String get saving => 'Сохранение...';
	@override String get searchCacheClearButton => 'Очистить кэш поиска';
	@override String get searchCacheClearedToast => 'Кэш поисковых запросов очищен';
	@override String get searchCacheConfirm => 'Очистить кэш поисковых запросов? Все сохранённые ответы будут удалены, а следующие поиски снова обратятся к внешним источникам.';
	@override String get searchCacheDescription => 'Успешные ответы внешних источников поиска и картинки-превью сохраняются на 3 дня (72 часа) в отдельном кэше (search_cache.db и search_cache_images/), чтобы повторные запросы не тратили лимиты API и не ловили капчи. Основная база данных и медиатека не затрагиваются.';

	/// Search cache disk usage line showing {entries}, {images}, and {size}
	@override String searchCacheStats({required num entries, required num images, required String size}) => 'Записей: ${entries} · Картинок: ${images} · На диске: ${size}';

	@override String get searchCacheTitle => 'Кэш поисковых запросов';
	@override String get title => 'Место хранения данных';
	@override String get settingsFile => 'Файл настроек (settings.jsonc)';
	@override String get storageConfigFile => 'Конфигурация хранилища (storage.json)';
	@override String get clientLocalSettings => 'Локальные настройки клиента';
	@override String get maintenance => 'Обслуживание';
	@override String get pathCopied => 'Путь скопирован';
	@override String get copyPathHint => 'Нажмите, чтобы скопировать путь';
	@override String get devSandboxNotice => 'Активен режим разработки (Dev Sandbox): все данные, база, обложки и логи принудительно изолированы в папке data-dev внутри проекта. Запись в системную папку пользователя заблокирована.';
	@override String get currentDataLocation => 'Текущее расположение данных (сейчас):';
	@override String get nextDataLocation => 'Новое расположение (куда переместятся данные после сохранения):';
	@override String searchCacheSummary({required int entries, required int images, required String size}) => '${entries} записей, ${images} картинок (${size})';
}

// Path: settingsModal.tabs
class _Translations$settingsModal$tabs$ru extends Translations$settingsModal$tabs$en {
	_Translations$settingsModal$tabs$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get apiTokens => 'API и доступ';
	@override String get appearance => 'Внешний вид';
	@override String get backup => 'Резервная копия';
	@override String get desktop => 'Приложение';
	@override String get import => 'Импорт';
	@override String get reading => 'Темп чтения';
	@override String get search => 'Поиск';
	@override String get sources => 'Источники';
	@override String get storage => 'Хранилище';
	@override String get update => 'Обновление';
}

// Path: settingsModal.update
class _Translations$settingsModal$update$ru extends Translations$settingsModal$update$en {
	_Translations$settingsModal$update$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get appliedToast => 'Обновление применено, сервер перезапускается...';
	@override String assetSize({required String size}) => 'Размер архива: ${size}';
	@override String get changelogCompareCommits => 'Сравнение коммитов на GitHub';
	@override String changelogCurrentVersionTitle({required String version}) => 'Что нового в текущей версии (v${version})';
	@override String get changelogFallbackHint => 'Описание релиза на GitHub пустое — показаны ключевые изменения текущей версии.';
	@override String get changelogHistoryTitle => 'История релизов';
	@override String changelogNewVersionTitle({required String version}) => 'Что нового в версии ${version}';
	@override String changelogPublishedAt({required String date}) => 'Опубликован: ${date}';
	@override String get changelogTitle => 'Список изменений (Changelog)';
	@override String get checkButton => 'Проверить обновления';
	@override String get checking => 'Проверка обновлений...';
	@override String currentVersion({required String version}) => 'Версия: ${version}';
	@override String get installButton => 'Скачать и установить обновление';
	@override String get installingStatus => 'Скачивание и установка обновления... Приложение автоматически перезапустится';
	@override String get loadFailed => 'Не удалось получить сведения о версии.';
	@override String get openOnGithub => 'Открыть на GitHub';
	@override String get releaseNotesTitle => 'Что нового';
	@override String get restartedToast => 'Сервер успешно перезапущен';
	@override String get retryButton => 'Повторить';
	@override String get stageDownloading => 'Скачивание обновления...';
	@override String get stageExtracting => 'Распаковка файлов...';
	@override String get stageRestarting => 'Применение и перезапуск...';
	@override late final _Translations$settingsModal$update$unavailableReasons$ru unavailableReasons = _Translations$settingsModal$update$unavailableReasons$ru._(_root);
	@override String get upToDate => 'Установлена актуальная версия.';
	@override String updateAvailable({required String current, required String latest}) => 'Доступна версия: ${current} → ${latest}';
	@override String get runningVersionDidNotChange => 'Запущенная версия не изменилась.';
	@override String get noReleaseNotes => 'Описание релиза отсутствует.';
	@override String get preparingUpdate => 'Подготовка обновления…';
}

// Path: settingsModal.sections
class _Translations$settingsModal$sections$ru extends Translations$settingsModal$sections$en {
	_Translations$settingsModal$sections$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$settingsModal$sections$general$ru general = _Translations$settingsModal$sections$general$ru._(_root);
	@override late final _Translations$settingsModal$sections$sources$ru sources = _Translations$settingsModal$sections$sources$ru._(_root);
	@override late final _Translations$settingsModal$sections$data$ru data = _Translations$settingsModal$sections$data$ru._(_root);
	@override late final _Translations$settingsModal$sections$access$ru access = _Translations$settingsModal$sections$access$ru._(_root);
	@override late final _Translations$settingsModal$sections$app$ru app = _Translations$settingsModal$sections$app$ru._(_root);
	@override String get providers => 'Провайдеры';
	@override String get priorityAndOrder => 'Приоритет и порядок';
	@override String get networkAndOfflineDatabases => 'Сеть и офлайн-базы';
	@override String get backupsAndExport => 'Копии и экспорт';
	@override String get searchHint => 'Поиск по настройкам';
	@override String get noSettingsFound => 'Ничего не найдено';
	@override String get clearSearch => 'Очистить поиск';
	@override String get applicationGroup => 'Приложение';
	@override String get contentGroup => 'Контент';
	@override String get systemGroup => 'Система';
	@override String get appearanceSearchTerms => 'яркость тема темы палитра акцент контраст цвет оформление плотность анимация обложка обложки тёмная светлая графит свой hex глубокий чёрный catppuccin малиновая фьорд песочная хвойная монохром язык иконка боковая панель подкатегории размытие размыть размывать скрытие обложек';
	@override String get sourcesSearchTerms => 'источники API ключи парсеры';
	@override String get searchSearchTerms => 'категории поиск порядок источники алиасы команды';
	@override String get networkSearchTerms => 'прокси офлайн режим базы';
	@override String get storageSearchTerms => 'место хранения папка кэш франшизы обслуживание статистика подсчёт как 1 сущность каждый экземпляр отдельно быстрый поиск по библиотеке';
	@override String get backupSearchTerms => 'резервная копия восстановление сброс библиотеки настройки JSON CSV';
	@override String get apiTokensSearchTerms => 'серверы подключение токен авторизация';
	@override String get desktopSearchTerms => 'окно трей выход подтверждения';
	@override String get updateSearchTerms => 'версия установка обновления';
	@override String get readingSearchTerms => 'скорость книги манга чтение';
}

// Path: sort.criteria
class _Translations$sort$criteria$ru extends Translations$sort$criteria$en {
	_Translations$sort$criteria$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get completedAt => 'Дата завершения';
	@override String get title => 'Название';
	@override String get userRating => 'Моя оценка';
	@override String get releaseYear => 'Год выхода';
	@override String get createdAt => 'Дата добавления';
	@override String get progress => 'Прогресс';
}

// Path: sort.shortCriteria
class _Translations$sort$shortCriteria$ru extends Translations$sort$shortCriteria$en {
	_Translations$sort$shortCriteria$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get completedAt => 'Дата завершения';
	@override String get title => 'Название';
	@override String get userRating => 'Оценка';
	@override String get releaseYear => 'Год';
	@override String get createdAt => 'Добавлено';
	@override String get progress => 'Прогресс';
}

// Path: stats.badges
class _Translations$stats$badges$ru extends Translations$stats$badges$en {
	_Translations$stats$badges$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$stats$badges$bibliophile$ru bibliophile = _Translations$stats$badges$bibliophile$ru._(_root);
	@override late final _Translations$stats$badges$hundredClub$ru hundredClub = _Translations$stats$badges$hundredClub$ru._(_root);
	@override late final _Translations$stats$badges$omnivore$ru omnivore = _Translations$stats$badges$omnivore$ru._(_root);
	@override late final _Translations$stats$badges$perfectionist$ru perfectionist = _Translations$stats$badges$perfectionist$ru._(_root);
	@override late final _Translations$stats$badges$streakMaster$ru streakMaster = _Translations$stats$badges$streakMaster$ru._(_root);
	@override late final _Translations$stats$badges$timeKeeper$ru timeKeeper = _Translations$stats$badges$timeKeeper$ru._(_root);
}

// Path: stats.genreCategories
class _Translations$stats$genreCategories$ru extends Translations$stats$genreCategories$en {
	_Translations$stats$genreCategories$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get all => 'Все';
	@override String get anime => 'Аниме';
	@override String get book => 'Книги';
	@override String get game => 'Игры';
	@override String get manga => 'Манга';
	@override String get movie => 'Фильмы';
	@override String get series => 'Сериалы';
}

// Path: stats.months
class _Translations$stats$months$ru extends Translations$stats$months$en {
	_Translations$stats$months$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get apr => 'Апр';
	@override String get aug => 'Авг';
	@override String get dec => 'Дек';
	@override String get feb => 'Фев';
	@override String get jan => 'Янв';
	@override String get jul => 'Июл';
	@override String get jun => 'Июн';
	@override String get mar => 'Мар';
	@override String get may => 'Май';
	@override String get nov => 'Ноя';
	@override String get oct => 'Окт';
	@override String get sep => 'Сен';
}

// Path: stats.taste
class _Translations$stats$taste$ru extends Translations$stats$taste$en {
	_Translations$stats$taste$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get comparisonDivider => 'и';
	@override String get disappointment => 'Главное разочарование';
	@override String get disappointmentHint => 'Мир в восторге, а вы — нет';
	@override String get divergenceBadge => 'Разрыв';
	@override String get divergenceEmpty => 'Пока нет тайтлов с оценкой и внешним рейтингом.';
	@override String get divergenceTitle => 'Я против всего мира';
	@override late final _Translations$stats$taste$dropAnalytics$ru dropAnalytics = _Translations$stats$taste$dropAnalytics$ru._(_root);
	@override String get emptyData => 'Недостаточно данных — добавьте и оцените тайтлы, чтобы профиль вкуса раскрылся.';
	@override String get eraHint => 'Десятилетия ваших любимых произведений (оценка 8+ или завершенные)';
	@override String get eraTitle => 'Золотая эпоха';
	@override Map<String, String> get eras => {
		'1980s': '1980-е',
		'1990s': '1990-е',
		'2000s': '2000-е',
		'2010s': '2010-е',
		'2020s': '2020-е',
		'pre-1980': 'До 1980-х',
	};
	@override String get hiddenGem => 'Мой тайный шедевр';
	@override String get hiddenGemHint => 'Ваша оценка заметно выше мировой';
	@override String get paradoxCompletion => 'Завершение';
	@override String get paradoxDrop => 'Дроп';
	@override String get paradoxTitle => 'Парадокс жанров';
	@override String get personaBadge => 'Архетип вкуса';
	@override late final _Translations$stats$taste$personas$ru personas = _Translations$stats$taste$personas$ru._(_root);
	@override String get radarHint => 'Площадь — доля жанра в библиотеке, ★ — средняя ваша оценка';
	@override String get radarTitle => 'Радар вкуса';

	/// Column header in Critical Divergence table
	@override String get scoreComparisonHeader => 'Ваша оценка · Мировая оценка';

	@override String get sunkCostAdvice => 'Учитываются брошенные тайтлы и оценки 5 и ниже.';

	/// Sunk cost legend row showing {category} and {hours}
	@override String sunkCostCategoryHours({required String category, required num hours}) => '${category}: ${hours} ч.';

	/// Summary showing {hours} and {percent}% of time spent on low-rated/dropped titles
	@override String sunkCostMessage({required String hours, required String percent}) => '${hours} ч. (${percent}% всего времени) ушло на непонравившиеся или брошенные произведения';

	@override String get sunkCostOther => 'Остальное';
	@override String get sunkCostTitle => 'Синдром потерянного времени';

	/// Count of titles in the low-score/dropped red zone ({count})
	@override String sunkCostTitlesCount({required num count}) => 'тайтлов в убыточной зоне: ${count}';

	@override late final _Translations$stats$taste$traits$ru traits = _Translations$stats$taste$traits$ru._(_root);
	@override String get worldScore => 'Мировая оценка';
	@override String get yourScore => 'Ваша оценка';
}

// Path: timeBudget.options
class _Translations$timeBudget$options$ru extends Translations$timeBudget$options$en {
	_Translations$timeBudget$options$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get all => 'Все';
	@override String get h1 => '1 ч';
	@override String get h1_5 => '1.5 ч';
	@override String get h2_plus => '2 ч+';
	@override String get m15 => '15 м';
	@override String get m30 => '30 м';
	@override String get m45 => '45 м';
}

// Path: views.listModal
class _Translations$views$listModal$ru extends Translations$views$listModal$en {
	_Translations$views$listModal$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations

	/// Cancel button on the create/edit list modal
	@override String get cancel => 'Отмена';

	/// Save button on the create/edit list modal
	@override String get save => 'Сохранить';

	/// Saving indicator on the create/edit list modal
	@override String get saving => 'Сохранение…';
}

// Path: createModal.fields.bookFormats
class _Translations$createModal$fields$bookFormats$ru extends Translations$createModal$fields$bookFormats$en {
	_Translations$createModal$fields$bookFormats$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get audiobook => 'Аудиокнига';
	@override String get book => 'Обычная книга';
	@override String get comics => 'Комикс';
	@override String get ebook => 'Электронная книга';
	@override String get light_novel => 'Ранобэ / Лайт-новелла';
	@override String get web_novel => 'Веб-новелла';
}

// Path: importModal.preview.statuses
class _Translations$importModal$preview$statuses$ru extends Translations$importModal$preview$statuses$en {
	_Translations$importModal$preview$statuses$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$importModal$preview$statuses$game$ru game = _Translations$importModal$preview$statuses$game$ru._(_root);
	@override late final _Translations$importModal$preview$statuses$video$ru video = _Translations$importModal$preview$statuses$video$ru._(_root);
	@override late final _Translations$importModal$preview$statuses$reading$ru reading = _Translations$importModal$preview$statuses$reading$ru._(_root);
	@override late final _Translations$importModal$preview$statuses$mixed$ru mixed = _Translations$importModal$preview$statuses$mixed$ru._(_root);
}

// Path: settingsModal.apiTokens.policyModes
class _Translations$settingsModal$apiTokens$policyModes$ru extends Translations$settingsModal$apiTokens$policyModes$en {
	_Translations$settingsModal$apiTokens$policyModes$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get alwaysDesc => 'Максимальная защита: токен требуется для всех запросов, включая этот ПК.';
	@override String get alwaysTitle => 'Всегда (включая этот ПК)';
	@override String get disabledDesc => 'Доступ открыт без токена. Если токен всё же передан, его права проверяются.';
	@override String get disabledTitle => 'Не требовать (Отключено)';
	@override String get externalOnlyDesc => 'Этот ПК (localhost) работает без токена, любые другие устройства требуют токен.';
	@override String get externalOnlyTitle => 'Все внешние подключения (LAN и Интернет)';
	@override String get publicIpOnlyDesc => 'Локальный ПК и домашняя сеть Wi-Fi (LAN) работают без токена, подключения из интернета требуют токен.';
	@override String get publicIpOnlyTitle => 'Только публичные IP (Интернет)';
}

// Path: settingsModal.apiTokens.scopes
class _Translations$settingsModal$apiTokens$scopes$ru extends Translations$settingsModal$apiTokens$scopes$en {
	_Translations$settingsModal$apiTokens$scopes$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get calendar => 'Календарь';
	@override String get external => 'Внешний поиск';
	@override String get goals => 'Цели';
	@override String get history => 'История';
	@override String get jobs => 'Фоновые задачи';
	@override String get lists => 'Списки';
	@override String get media => 'Медиатека';
	@override String get seasons => 'Сезоны и серии';
	@override String get settings => 'Настройки';
	@override String get system => 'Система и логи';
}

// Path: settingsModal.appearance.coverBlurPicker
class _Translations$settingsModal$appearance$coverBlurPicker$ru extends Translations$settingsModal$appearance$coverBlurPicker$en {
	_Translations$settingsModal$appearance$coverBlurPicker$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get selectAdult => 'Выбрать 18+ (HentaiLib, SlashLib)';
	@override String get clearAll => 'Сбросить все';
	@override String selectedCount({required int count}) => 'Выбрано: ${count}';
	@override String get libPlatforms => 'Lib-платформы';
	@override String get animeManga => 'Аниме и манга';
	@override String get otherMedia => 'Кино, игры и книги';
}

// Path: settingsModal.search.navCategories
class _Translations$settingsModal$search$navCategories$ru extends Translations$settingsModal$search$navCategories$en {
	_Translations$settingsModal$search$navCategories$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get addBtn => 'Добавить в навигацию';

	/// Cancel creating a promoted sidebar category
	@override String get cancel => 'Отмена';

	@override String get customOpen => 'Своя категория';
	@override String get emptyText => 'Пока нет вынесенных категорий — добавьте пресет или создайте свою.';
	@override String get hint => 'Подкатегории вроде «Комиксов» или «Ранобэ» показываются отдельным разделом навигации и скрываются из родительской категории, пока активны. Убираете из списка — элементы возвращаются в родителя.';
	@override String get iconLabel => 'Иконка';
	@override String get kindFormat => 'Формат издания';
	@override String get kindGenre => 'Жанру';
	@override String get kindLabel => 'Сопоставлять по';
	@override String get kindTag => 'Тегу';
	@override String get parentLabel => 'Родительская категория';
	@override String get removeBtn => 'Убрать из сайдбара';
	@override String get savedToast => 'Категории навигации обновлены';
	@override String get title => 'Вынесенные категории сайдбара';
	@override String get titleLabel => 'Название';
	@override String get titleLabelPlaceholder => 'Например: Супергерои';
	@override String get valueHint => 'Для формата — точное значение из карточки книги (comics, light_novel...); для жанра/тега — название жанра или тега.';
	@override String get valueLabel => 'Значение';
	@override String get valuePlaceholder => 'comics, light_novel, Комиксы...';
}

// Path: settingsModal.sources.browserSession
class _Translations$settingsModal$sources$browserSession$ru extends Translations$settingsModal$sources$browserSession$en {
	_Translations$settingsModal$sources$browserSession$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get active => 'Сессия активна';
	@override String activeFor({required String source}) => 'Сессия ${source} активна:';
	@override String detected({required String source}) => 'Авторизация ${source} успешно подхвачена из браузера';
	@override String get detect => 'Подхватить сессию из браузера';
	@override String fallbackHint({required String site}) => 'Войдите на сайт ${site} в браузере и повторите попытку';
	@override String get manualInput => 'Ввести токен вручную';
	@override String notFound({required String source}) => 'Сессия ${source} не найдена в браузерах';
	@override String get refresh => 'Обновить сессию из браузера';
	@override String get simklClientId => 'Client ID simkl.com';
	@override String get simklHint => 'Авторизуйтесь на simkl.com в браузере, чтобы подхватить токен сессии автоматически.';
	@override String get socialLibHint => 'Ключ не требуется для поиска. Авторизация нужна только для каталога 18+ и личных закладок.';
	@override String get socialLibToken => 'Bearer-токен (accessToken с lib.social)';
	@override String get socialLibTokenBadge => 'Опциональный токен (18+ / закладки)';
}

// Path: settingsModal.sources.offline
class _Translations$settingsModal$sources$offline$ru extends Translations$settingsModal$sources$offline$en {
	_Translations$settingsModal$sources$offline$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get activeBadge => '✓ Активно (0.3 мс)';

	/// Confirm button when deleting a raw offline dump
	@override String get confirmDeleteBtn => 'Удалить';

	@override String get dbDisableTitle => 'Отключить эту базу из поиска';
	@override String get dbEnableTitle => 'Включить эту базу в поиск';
	@override String get deleteDumpBtn => 'Удалить исходный файл';

	/// Confirmation prompt before deleting raw offline dump file {file}
	@override String deleteDumpConfirm({required String file}) => 'Удалить исходный дамп «${file}»? База .db останется рабочей, но для переиндексации понадобится снова скачать дамп.';

	@override String get deleteDumpDone => 'Исходный дамп удалён';
	@override String get deleteDumpTooltip => 'Удалить исходный файл (освободить место) — индексированная база останется';
	@override String get hint => 'Чтобы подключить свои базы или обновить данные, поместите файлы в папку: data/offline/';
	@override String get inactiveBadge => 'Не активно';
	@override String get offlineModeActive => 'Активен';
	@override String get offlineModeDesc => 'Отключает любые сетевые запросы к внешним серверам. Поиск и метаданные работают только из локальных SQLite баз';
	@override String get offlineModeTitle => 'Режим полной автономии (Только локальные базы)';

	/// Warning banner listing unindexed raw dump files ({files})
	@override String pendingDumpsWarning({required String files}) => 'Обнаружены исходные дампы: ${files}. Нажмите "Пересканировать", чтобы собрать их в быстрые базы данных.';

	@override String get reindexBtn => 'Пересканировать дампы';
	@override String get reindexToast => 'Запущена фоновая переиндексация офлайн-дампов';
	@override String get subtitle => 'Мгновенный автономный поиск без интернета и ограничений по API';

	/// Short button label to run a test search against a local offline database
	@override String get testSearchBtn => 'Тест';

	@override String get testSearchTooltip => 'Тест поиска по базе';
	@override String get title => 'Локальные офлайн-базы (Layer 0)';
	@override String titleCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count,
		one: '${count} тайтл',
		few: '${count} тайтла',
		many: '${count} тайтлов',
		other: '${count} тайтла',
	);
}

// Path: settingsModal.sources.proxy
class _Translations$settingsModal$sources$proxy$ru extends Translations$settingsModal$sources$proxy$en {
	_Translations$settingsModal$sources$proxy$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Выборочное проксирование внешних источников: HTTP/HTTPS/SOCKS5. Локальные адреса никогда не проксируются.';
	@override String get enabledLabel => 'Прокси включен';
	@override String latency({required num value}) => '${value} мс';
	@override String get needsUrlFirst => 'Сначала задайте и сохраните адрес прокси';
	@override String get passwordLabel => 'Пароль (необязательно)';
	@override String get passwordPlaceholder => 'Введите пароль прокси...';
	@override String get passwordStoredHint => 'Пароль сохранён (шифруется в SQLite). Введите новый, чтобы заменить.';
	@override String get perSourceHint => 'Запросы этого источника (API и обложки) пойдут через настроенный прокси';
	@override String get perSourceToggle => 'Через прокси';

	/// Toast title when proxy toggle changes for {source} ({status})
	@override String perSourceToggleStatus({required String source, required String status}) => '${source}: Через прокси ${status}';

	@override String get saveButton => 'Сохранить';
	@override String get savedToast => 'Настройки прокси сохранены — применяются сразу, без рестарта';
	@override String get saving => 'Сохраняю...';
	@override String get testButton => 'Проверить прокси';
	@override String get testFailed => 'Прокси не отвечает';
	@override String get testOk => 'Прокси работает';
	@override String get testing => 'Проверяю...';
	@override String get title => 'Сеть и прокси';
	@override String get urlLabel => 'Адрес прокси';
	@override String get urlPlaceholder => 'http://127.0.0.1:2080 или socks5://127.0.0.1:1080';
	@override String get usernameLabel => 'Логин (необязательно)';
}

// Path: settingsModal.update.unavailableReasons
class _Translations$settingsModal$update$unavailableReasons$ru extends Translations$settingsModal$update$unavailableReasons$en {
	_Translations$settingsModal$update$unavailableReasons$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get container => 'В контейнере автообновление отключено — обновите образ вручную';
	@override String get fallback => 'В релизе на GitHub не найден подходящий архив для текущей ОС — скачайте вручную';
	@override String get noAssetLinux => 'В релизе на GitHub не найден архив для Linux — скачайте вручную';
	@override String get noAssetLinuxAppImage => 'В релизе на GitHub не найден AppImage для Linux — скачайте вручную';
	@override String get noAssetWindows => 'В релизе на GitHub не найден архив для Windows — скачайте вручную';
	@override String get readOnly => 'Папка приложения недоступна для записи — скачайте обновление вручную';
	@override String get signatureUnavailable => 'Для автоматической установки нужен доверенный ключ релиза и подписанный архив';
	@override String get unsupportedOs => 'Автообновление не поддерживается на этой ОС — скачайте вручную';
}

// Path: settingsModal.sections.general
class _Translations$settingsModal$sections$general$ru extends Translations$settingsModal$sections$general$en {
	_Translations$settingsModal$sections$general$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Общие';
	@override String get description => 'Язык, оформление, боковая панель и темп чтения.';
}

// Path: settingsModal.sections.sources
class _Translations$settingsModal$sections$sources$ru extends Translations$settingsModal$sections$sources$en {
	_Translations$settingsModal$sections$sources$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Источники и поиск';
	@override String get description => 'Откуда приложение берёт данные и в каком порядке их ищет.';
}

// Path: settingsModal.sections.data
class _Translations$settingsModal$sections$data$ru extends Translations$settingsModal$sections$data$en {
	_Translations$settingsModal$sections$data$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Библиотека и данные';
	@override String get description => 'Где хранится библиотека и как её перенести, сохранить или очистить.';
}

// Path: settingsModal.sections.access
class _Translations$settingsModal$sections$access$ru extends Translations$settingsModal$sections$access$en {
	_Translations$settingsModal$sections$access$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Серверы и доступ';
	@override String get description => 'К какому серверу подключено приложение и кто может обращаться к нему извне.';
}

// Path: settingsModal.sections.app
class _Translations$settingsModal$sections$app$ru extends Translations$settingsModal$sections$app$en {
	_Translations$settingsModal$sections$app$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get title => 'Приложение';
	@override String get description => 'Поведение окна, подтверждения и обновления.';
}

// Path: stats.badges.bibliophile
class _Translations$stats$badges$bibliophile$ru extends Translations$stats$badges$bibliophile$en {
	_Translations$stats$badges$bibliophile$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Прочитать 1,000+ страниц или глав';
	@override String get title => 'Библиофил';
}

// Path: stats.badges.hundredClub
class _Translations$stats$badges$hundredClub$ru extends Translations$stats$badges$hundredClub$en {
	_Translations$stats$badges$hundredClub$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Завершить 100 произведений';
	@override String get title => 'Клуб сотен';
}

// Path: stats.badges.omnivore
class _Translations$stats$badges$omnivore$ru extends Translations$stats$badges$omnivore$en {
	_Translations$stats$badges$omnivore$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Активность хотя бы в 4 форматах медиа';
	@override String get title => 'Культурный омнивор';
}

// Path: stats.badges.perfectionist
class _Translations$stats$badges$perfectionist$ru extends Translations$stats$badges$perfectionist$en {
	_Translations$stats$badges$perfectionist$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Поставить 10 звезд хотя бы 3 тайтлам';
	@override String get title => 'Перфекционист';
}

// Path: stats.badges.streakMaster
class _Translations$stats$badges$streakMaster$ru extends Translations$stats$badges$streakMaster$en {
	_Translations$stats$badges$streakMaster$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Удержать стрик активности от 7 дней';
	@override String get title => 'Мастер стриков';
}

// Path: stats.badges.timeKeeper
class _Translations$stats$badges$timeKeeper$ru extends Translations$stats$badges$timeKeeper$en {
	_Translations$stats$badges$timeKeeper$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Провести суммарно 100+ часов за медиа';
	@override String get title => 'Хранитель времени';
}

// Path: stats.taste.dropAnalytics
class _Translations$stats$taste$dropAnalytics$ru extends Translations$stats$taste$dropAnalytics$en {
	_Translations$stats$taste$dropAnalytics$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String averageProgress({required String value}) => 'ср. ${value}%';

	/// Insight text showing average progress percentage at drop ({avg}%)
	@override String avgDropText({required num avg}) => 'В среднем вы бросаете произведения на ${avg}% пути';

	@override String get earlyDrop => 'Ранний дроп (<20%)';

	/// Early drop legend entry with {count} and {percent}%
	@override String earlyDropStat({required int count, required int percent}) => 'Ранний дроп (<20%): ${count} (${percent}%)';

	@override String get empty => 'Нет брошенных тайтлов — все начатое доведено до конца или отложено.';
	@override String get insight => 'Большинство дропов происходит на раннем этапе (до 20% прогресса).';
	@override String get lateDrop => 'В шаге от финала (>70%)';

	/// Late drop legend entry with {count} and {percent}%
	@override String lateDropStat({required int count, required int percent}) => 'В шаге от финала (>70%): ${count} (${percent}%)';

	@override String get midDrop => 'В середине (20–70%)';

	/// Midway drop legend entry with {count} and {percent}%
	@override String midDropStat({required int count, required int percent}) => 'В середине (20–70%): ${count} (${percent}%)';

	@override String get noReturnTitle => 'Точка невозврата';
	@override String get title => 'Анатомия дропа';
	@override String get topReasonsTitle => 'Топ причин дропа';

	/// Badge showing total dropped titles ({count})
	@override String totalDropped({required num count}) => 'Всего брошено: ${count}';
}

// Path: stats.taste.personas
class _Translations$stats$taste$personas$ru extends Translations$stats$taste$personas$en {
	_Translations$stats$taste$personas$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override late final _Translations$stats$taste$personas$action_junkie$ru action_junkie = _Translations$stats$taste$personas$action_junkie$ru._(_root);
	@override late final _Translations$stats$taste$personas$archivist$ru archivist = _Translations$stats$taste$personas$archivist$ru._(_root);
	@override late final _Translations$stats$taste$personas$bookworm$ru bookworm = _Translations$stats$taste$personas$bookworm$ru._(_root);
	@override late final _Translations$stats$taste$personas$cinephile$ru cinephile = _Translations$stats$taste$personas$cinephile$ru._(_root);
	@override late final _Translations$stats$taste$personas$cozy_hedonist$ru cozy_hedonist = _Translations$stats$taste$personas$cozy_hedonist$ru._(_root);
	@override late final _Translations$stats$taste$personas$critic$ru critic = _Translations$stats$taste$personas$critic$ru._(_root);
	@override late final _Translations$stats$taste$personas$dark_philosopher$ru dark_philosopher = _Translations$stats$taste$personas$dark_philosopher$ru._(_root);
	@override late final _Translations$stats$taste$personas$enthusiast$ru enthusiast = _Translations$stats$taste$personas$enthusiast$ru._(_root);
	@override late final _Translations$stats$taste$personas$gamer$ru gamer = _Translations$stats$taste$personas$gamer$ru._(_root);
	@override late final _Translations$stats$taste$personas$manga_reader$ru manga_reader = _Translations$stats$taste$personas$manga_reader$ru._(_root);
	@override late final _Translations$stats$taste$personas$omnivore$ru omnivore = _Translations$stats$taste$personas$omnivore$ru._(_root);
	@override late final _Translations$stats$taste$personas$otaku$ru otaku = _Translations$stats$taste$personas$otaku$ru._(_root);
	@override late final _Translations$stats$taste$personas$perfectionist$ru perfectionist = _Translations$stats$taste$personas$perfectionist$ru._(_root);
	@override late final _Translations$stats$taste$personas$serial_binger$ru serial_binger = _Translations$stats$taste$personas$serial_binger$ru._(_root);
	@override late final _Translations$stats$taste$personas$tsundoku_master$ru tsundoku_master = _Translations$stats$taste$personas$tsundoku_master$ru._(_root);
	@override late final _Translations$stats$taste$personas$visionary$ru visionary = _Translations$stats$taste$personas$visionary$ru._(_root);
}

// Path: stats.taste.traits
class _Translations$stats$taste$traits$ru extends Translations$stats$taste$traits$en {
	_Translations$stats$taste$traits$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get all_formats => 'Все форматы';
	@override String get anime_focus => 'Фокус на аниме';
	@override String get auteur_cinema => 'Авторское кино';
	@override String get chapter_hunter => 'Охотник за главами';
	@override String get complex_plotlines => 'Сюжетные арки';
	@override String get cozy_vibes => 'Уютная атмосфера';
	@override String get deep_immersion => 'Глубокое погружение';
	@override String get depth_over_speed => 'Глубина, а не скорость';
	@override String get directorial_style => 'Режиссерский почерк';
	@override String get dreamer => 'Мечтатель';
	@override String get eclectic_appetite => 'Энциклопедичность';
	@override String get expansive_horizons => 'Широкий горизонт';
	@override String get fighting_spirit => 'Боевой дух';
	@override String get finisher => 'Доводит до конца';
	@override String get future_genres => 'Жанры будущего';
	@override String get generous_marks => 'Высокие оценки';
	@override String get grim_realism => 'Мрачный реализм';
	@override String get high_standards => 'Высокие стандарты';
	@override String get high_tempo => 'Высокий темп';
	@override String get honest_reviews => 'Честные оценки';
	@override String get infinite_backlog => 'Бесконечный бэклог';
	@override String get intentional_curation => 'Осознанный выбор';
	@override String get interactive_focus => 'Интерактивность';
	@override String get iron_focus => 'Железный фокус';
	@override String get kinetic_spectacle => 'Драйв и зрелищность';
	@override String get manhwa_connoisseur => 'Знаток манхвы';
	@override String get mechanics_master => 'Мастер механик';
	@override String get mindful_pace => 'Спокойный темп';
	@override String get mindful_reading => 'Вдумчивое чтение';
	@override String get no_dnf => 'Не бросает начатое';
	@override String get no_genre_limits => 'Без жанровых рамок';
	@override String get open_heart => 'Открытое сердце';
	@override String get philosophical_nuance => 'Философский подтекст';
	@override String get power_of_prose => 'Сила слова';
	@override String get psychological_depth => 'Психологизм';
	@override String get pure_enthusiasm => 'Искренний восторг';
	@override String get rich_imagination => 'Богатое воображение';
	@override String get sakuga_lover => 'Сакуга-эстет';
	@override String get season_binger => 'Запоем по сезонам';
	@override String get serial_enthusiast => 'Телеман';
	@override String get stress_free_comfort => 'Антистресс';
	@override String get studio_connoisseur => 'Знаток студий';
	@override String get tech_and_space => 'Технологии и космос';
	@override String get treasure_hunter => 'Охотник за сокровищами';
	@override String get uncompromising_taste => 'Неподкупный вкус';
	@override String get visual_language => 'Визуальный язык';
	@override String get visual_pacing => 'Визуальный темп';
	@override String get warmhearted_tales => 'Доброта историй';
}

// Path: importModal.preview.statuses.game
class _Translations$importModal$preview$statuses$game$ru extends Translations$importModal$preview$statuses$game$en {
	_Translations$importModal$preview$statuses$game$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get inProgress => 'Играю';
	@override String get completed => 'Пройдено';
	@override String get planned => 'В планах';
	@override String get onHold => 'Отложено';
	@override String get dropped => 'Брошено';
}

// Path: importModal.preview.statuses.video
class _Translations$importModal$preview$statuses$video$ru extends Translations$importModal$preview$statuses$video$en {
	_Translations$importModal$preview$statuses$video$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get inProgress => 'Смотрю';
	@override String get completed => 'Просмотрено';
	@override String get planned => 'В планах';
	@override String get onHold => 'Отложено';
	@override String get dropped => 'Брошено';
}

// Path: importModal.preview.statuses.reading
class _Translations$importModal$preview$statuses$reading$ru extends Translations$importModal$preview$statuses$reading$en {
	_Translations$importModal$preview$statuses$reading$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get inProgress => 'Читаю';
	@override String get completed => 'Прочитано';
	@override String get planned => 'В планах';
	@override String get onHold => 'Отложено';
	@override String get dropped => 'Брошено';
}

// Path: importModal.preview.statuses.mixed
class _Translations$importModal$preview$statuses$mixed$ru extends Translations$importModal$preview$statuses$mixed$en {
	_Translations$importModal$preview$statuses$mixed$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get inProgress => 'Читаю / Смотрю';
	@override String get completed => 'Завершено';
	@override String get planned => 'В планах';
	@override String get onHold => 'Отложено';
	@override String get dropped => 'Брошено';
}

// Path: stats.taste.personas.action_junkie
class _Translations$stats$taste$personas$action_junkie$ru extends Translations$stats$taste$personas$action_junkie$en {
	_Translations$stats$taste$personas$action_junkie$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'В вашей библиотеке преобладают боевики, сёнэн и триллеры.';
	@override String get title => 'Адреналиновый искатель';
	@override List<String> get traits => [
		'Высокий темп',
		'Драйв и зрелищность',
		'Боевой дух',
	];
}

// Path: stats.taste.personas.archivist
class _Translations$stats$taste$personas$archivist$ru extends Translations$stats$taste$personas$archivist$en {
	_Translations$stats$taste$personas$archivist$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Коллекция собрана без перекоса в один жанр или формат.';
	@override String get title => 'Вдумчивый архивариус';
	@override List<String> get traits => [
		'Спокойный темп',
		'Глубина, а не скорость',
		'Осознанный выбор',
	];
}

// Path: stats.taste.personas.bookworm
class _Translations$stats$taste$personas$bookworm$ru extends Translations$stats$taste$personas$bookworm$en {
	_Translations$stats$taste$personas$bookworm$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Основная доля времени и завершённых тайтлов приходится на книги.';
	@override String get title => 'Литературный эстет';
	@override List<String> get traits => [
		'Сила слова',
		'Вдумчивое чтение',
		'Богатое воображение',
	];
}

// Path: stats.taste.personas.cinephile
class _Translations$stats$taste$personas$cinephile$ru extends Translations$stats$taste$personas$cinephile$en {
	_Translations$stats$taste$personas$cinephile$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Полнометражные фильмы занимают основную долю вашего просмотра.';
	@override String get title => 'Киноман-эстет';
	@override List<String> get traits => [
		'Визуальный язык',
		'Авторское кино',
		'Режиссерский почерк',
	];
}

// Path: stats.taste.personas.cozy_hedonist
class _Translations$stats$taste$personas$cozy_hedonist$ru extends Translations$stats$taste$personas$cozy_hedonist$en {
	_Translations$stats$taste$personas$cozy_hedonist$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Чаще всего вы выбираете повседневность, комедии и романтику.';
	@override String get title => 'Уютный гедонист';
	@override List<String> get traits => [
		'Уютная атмосфера',
		'Доброта историй',
		'Антистресс',
	];
}

// Path: stats.taste.personas.critic
class _Translations$stats$taste$personas$critic$ru extends Translations$stats$taste$personas$critic$en {
	_Translations$stats$taste$personas$critic$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Ваши оценки в среднем строже большинства, высокие баллы получают немногие тайтлы.';
	@override String get title => 'Строгий критик';
	@override List<String> get traits => [
		'Высокие стандарты',
		'Честные оценки',
		'Неподкупный вкус',
	];
}

// Path: stats.taste.personas.dark_philosopher
class _Translations$stats$taste$personas$dark_philosopher$ru extends Translations$stats$taste$personas$dark_philosopher$en {
	_Translations$stats$taste$personas$dark_philosopher$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'В библиотеке преобладают психологические, философские и мрачные сюжеты.';
	@override String get title => 'Сэйнэн-мыслитель';
	@override List<String> get traits => [
		'Мрачный реализм',
		'Психологизм',
		'Философский подтекст',
	];
}

// Path: stats.taste.personas.enthusiast
class _Translations$stats$taste$personas$enthusiast$ru extends Translations$stats$taste$personas$enthusiast$en {
	_Translations$stats$taste$personas$enthusiast$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Вы ставите высокие оценки большинству завершённых произведений.';
	@override String get title => 'Щедрый вдохновитель';
	@override List<String> get traits => [
		'Искренний восторг',
		'Высокие оценки',
		'Открытое сердце',
	];
}

// Path: stats.taste.personas.gamer
class _Translations$stats$taste$personas$gamer$ru extends Translations$stats$taste$personas$gamer$en {
	_Translations$stats$taste$personas$gamer$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Видеоигры занимают основную часть вашего времени в медиатеке.';
	@override String get title => 'Хардкорный геймер';
	@override List<String> get traits => [
		'Глубокое погружение',
		'Мастер механик',
		'Интерактивность',
	];
}

// Path: stats.taste.personas.manga_reader
class _Translations$stats$taste$personas$manga_reader$ru extends Translations$stats$taste$personas$manga_reader$en {
	_Translations$stats$taste$personas$manga_reader$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Основной фокус вашей библиотеки приходится на мангу и манхву.';
	@override String get title => 'Исследователь манги';
	@override List<String> get traits => [
		'Охотник за главами',
		'Знаток манхвы',
		'Визуальный темп',
	];
}

// Path: stats.taste.personas.omnivore
class _Translations$stats$taste$personas$omnivore$ru extends Translations$stats$taste$personas$omnivore$en {
	_Translations$stats$taste$personas$omnivore$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Вы равномерно распределяете время между играми, кино, сериалами, книгами и мангой.';
	@override String get title => 'Культурный омнивор';
	@override List<String> get traits => [
		'Все форматы',
		'Без жанровых рамок',
		'Энциклопедичность',
	];
}

// Path: stats.taste.personas.otaku
class _Translations$stats$taste$personas$otaku$ru extends Translations$stats$taste$personas$otaku$en {
	_Translations$stats$taste$personas$otaku$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Значительную долю вашего просмотра составляет аниме.';
	@override String get title => 'Аниме-синефил';
	@override List<String> get traits => [
		'Фокус на аниме',
		'Знаток студий',
		'Сакуга-эстет',
	];
}

// Path: stats.taste.personas.perfectionist
class _Translations$stats$taste$personas$perfectionist$ru extends Translations$stats$taste$personas$perfectionist$en {
	_Translations$stats$taste$personas$perfectionist$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Вы доводите до конца подавляющее большинство начатых произведений.';
	@override String get title => 'Перфекционист-завершитель';
	@override List<String> get traits => [
		'Доводит до конца',
		'Не бросает начатое',
		'Железный фокус',
	];
}

// Path: stats.taste.personas.serial_binger
class _Translations$stats$taste$personas$serial_binger$ru extends Translations$stats$taste$personas$serial_binger$en {
	_Translations$stats$taste$personas$serial_binger$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Сериалы и длинные многосезонные истории занимают основную часть вашего времени.';
	@override String get title => 'Сериальный марафонец';
	@override List<String> get traits => [
		'Запоем по сезонам',
		'Сюжетные арки',
		'Телеман',
	];
}

// Path: stats.taste.personas.tsundoku_master
class _Translations$stats$taste$personas$tsundoku_master$ru extends Translations$stats$taste$personas$tsundoku_master$en {
	_Translations$stats$taste$personas$tsundoku_master$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Количество запланированных тайтлов заметно превышает число завершённых.';
	@override String get title => 'Хранитель Цундоку';
	@override List<String> get traits => [
		'Бесконечный бэклог',
		'Охотник за сокровищами',
		'Мечтатель',
	];
}

// Path: stats.taste.personas.visionary
class _Translations$stats$taste$personas$visionary$ru extends Translations$stats$taste$personas$visionary$en {
	_Translations$stats$taste$personas$visionary$ru._(TranslationsRu root) : this._root = root, super.internal(root);

	final TranslationsRu _root; // ignore: unused_field

	// Translations
	@override String get description => 'Научная фантастика и киберпанк лидируют среди жанров вашей коллекции.';
	@override String get title => 'Футурист-визионер';
	@override List<String> get traits => [
		'Жанры будущего',
		'Технологии и космос',
		'Широкий горизонт',
	];
}

/// The flat map containing all translations for locale <ru>.
/// Only for edge cases! For simple maps, use the map function of this library.
///
/// The Dart AOT compiler has issues with very large switch statements,
/// so the map is split into smaller functions (512 entries each).
extension on TranslationsRu {
	dynamic _flatMapFunction(String path) {
		return switch (path) {
			'activity.unknownOutcome' => 'Итог неизвестен. Обновите библиотеку.',
			'activity.cancel' => 'Отменить задачу',
			'activity.cancelAria' => ({required String title}) => 'Отменить синхронизацию «${title}»',
			'activity.cancelled' => 'Отменено',
			'activity.completed' => 'Готово',
			'activity.coverMissing' => 'Обложка не найдена',
			'activity.empty' => 'Нет активных задач',
			'activity.emptyHint' => 'Добавьте тайтл из поиска — здесь появится прогресс синхронизации.',
			'activity.failed' => 'Ошибка',
			'activity.label' => 'Фоновые процессы',
			'activity.loadingCover' => 'Загрузка обложки…',
			'activity.loadingSeasons' => 'Загрузка сезонов…',
			'activity.open' => 'Открыть фоновые процессы',
			'activity.queued' => 'В очереди',
			'activity.rateLimitsRefresh' => 'Обновить лимиты',
			'activity.rateLimitsTitle' => 'Лимиты API',
			'activity.rateLimitsUnlimited' => 'Не ограничен',
			'activity.remaining' => ({required num remaining, required num limit}) => 'Осталось: ${remaining} / ${limit}',
			'activity.resetInSeconds' => ({required num sec}) => 'Сброс через ${sec} сек.',
			'activity.resetReady' => 'Сброс готов',
			'activity.syncing' => 'Синхронизация',
			'activity.timedOut' => 'Таймаут выполнения',
			'activity.timeoutError' => 'Превышено время ожидания задачи',
			'appearance.showSecret' => 'Показать секрет',
			'appearance.hideSecret' => 'Скрыть секрет',
			'appearance.increaseValue' => 'Увеличить значение',
			'appearance.decreaseValue' => 'Уменьшить значение',
			'appearance.device' => 'На этом устройстве',
			'appearance.preview' => 'Предпросмотр · есть несохранённые изменения',
			'appearance.discardTitle' => 'Отменить изменения оформления?',
			'appearance.discard' => 'Отменить изменения',
			'appearance.keepEditing' => 'Продолжить редактирование',
			'appearance.resetVisual' => 'Сбросить оформление',
			'appearance.apply' => 'Применить',
			'appearance.saved' => 'Оформление сохранено',
			'appearance.failed' => 'Не удалось сохранить оформление. Попробуйте ещё раз или отмените изменения.',
			'appearance.replaceTitle' => 'Заменить настройки оформления?',
			'appearance.replaceWarning' => 'Эта версия не может прочитать сохранённые настройки оформления. Применение изменений заменит их на этом устройстве.',
			'appearance.replace' => 'Заменить настройки',
			'appearance.brightness' => 'Яркость',
			'appearance.light' => 'Светлая',
			'appearance.dark' => 'Тёмная',
			'appearance.system' => 'Системная',
			'appearance.effective' => ({required Object value}) => 'Сейчас · ${value}',
			'appearance.surface' => 'Поверхности',
			'appearance.neutral' => 'Нейтральные',
			'appearance.tinted' => 'Тонированные',
			'appearance.black' => 'Глубокий чёрный',
			'appearance.darkOnly' => 'В светлой теме вместо глубокого чёрного используется нейтральный фон.',
			'appearance.rememberBlack' => 'Сейчас фон нейтральный. В тёмной теме вернётся глубокий чёрный.',
			'appearance.palette' => 'Палитра',
			'appearance.paired' => 'Предпросмотр с цветом каждой палитры',
			'appearance.graphite' => 'Графит',
			'appearance.lightGreen' => 'Лайм',
			'appearance.logisticOne' => 'Стальной синий',
			'appearance.openprofile' => 'Янтарь',
			'appearance.qrafthive' => 'Медь',
			'appearance.raspberry' => 'Малина',
			'appearance.tiesen' => 'Кобальт',
			'appearance.catppuccin' => 'Catppuccin',
			'appearance.fjord' => 'Фьорд',
			'appearance.sand' => 'Песок',
			'appearance.evergreen' => 'Хвоя',
			'appearance.monochrome' => 'Монохром',
			'appearance.darkFlavor' => 'Тёмный вариант',
			'appearance.latte' => 'В светлой теме используется Latte',
			'appearance.frappe' => 'Frappé',
			'appearance.macchiato' => 'Macchiato',
			'appearance.mocha' => 'Mocha',
			'appearance.custom' => 'Свой',
			'appearance.paletteDefault' => 'Выберите «Палитра», чтобы вернуть её цвет.',
			'appearance.unavailable' => 'Системный цвет недоступен. Используется цвет палитры.',
			'appearance.color' => 'Свой цвет',
			'appearance.inactiveColor' => 'Свой цвет · не используется',
			'appearance.switchColorHint' => 'При изменении цвета акцент переключится на «Свой».',
			'appearance.colorHint' => 'Выберите образец или введите #RRGGBB.',
			'appearance.legacyHint' => 'Графит заменил прежнюю тему. Чтобы вернуть цвет индиго, введите #473BB8.',
			'appearance.invalid' => 'Введите # и шесть шестнадцатеричных цифр.',
			'appearance.hex' => 'Цвет HEX',
			'appearance.swatch' => ({required Object value}) => 'Выбрать ${value}',
			'appearance.effectiveColor' => ({required Object value}) => 'Цвет с учётом контраста · ${value}',
			'appearance.picker' => 'Настроить цвет',
			'appearance.red' => 'Красный',
			'appearance.green' => 'Зелёный',
			'appearance.blue' => 'Синий',
			'appearance.artwork' => 'Цвета обложки',
			'appearance.artworkHint' => 'Только в подробностях о произведении.',
			'appearance.artworkSample' => 'Пример',
			'appearance.density' => 'Плотность',
			'appearance.compact' => 'Компактная',
			'appearance.standard' => 'Обычная',
			'appearance.comfortable' => 'Свободная',
			'appearance.motion' => 'Анимация',
			'appearance.motionHint' => 'Системные ограничения действуют всегда.',
			'appearance.reduced' => 'Минимальная',
			'arrowsFlow.back' => 'Назад — Alt+←',
			'arrowsFlow.forward' => 'Вперёд — Alt+→',
			'backgroundJobs.banner' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: 'Найдено ${count} тайтла, где алгоритм сомневается в точном совпадении', many: 'Найдено ${count} тайтлов, где алгоритм сомневается в точном совпадении', one: 'Найден ${count} тайтл, где алгоритм сомневается в точном совпадении', other: 'Найдено ${count} тайтла, где алгоритм сомневается в точном совпадении', zero: 'Найдено тайтлов, где алгоритм сомневается в точном совпадении: ${count}', ), 
			'backgroundJobs.candidateCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: '${count} вар.', other: '${count} вар.', ), 
			'backgroundJobs.choose' => 'Выбрать',
			'backgroundJobs.close' => 'Закрыть',
			'backgroundJobs.delete' => 'Удалить',
			'backgroundJobs.deletedToast' => 'Тайтл удален из библиотеки',
			'backgroundJobs.details' => 'Подробнее',
			'backgroundJobs.duplicateIntro' => ({required String incoming, required String existing}) => 'Возможный дубликат: добавляемый тайтл «${incoming}» совпадает с уже существующим «${existing}». Объедините их, чтобы источники жили в одной карточке.',
			'backgroundJobs.duplicateKeep' => 'Оставить отдельной записью',
			'backgroundJobs.duplicateKeepToast' => 'Тайтл сохранён как отдельная запись.',
			'backgroundJobs.duplicateMerge' => 'Объединить источники',
			'backgroundJobs.duplicateMergeToast' => 'Источники объединены: дубликат удалён, данные перенесены в существующий тайтл.',
			'backgroundJobs.findManually' => 'Найти вручную',
			'backgroundJobs.franchiseSuggestions' => 'Предложения по франшизам',
			'backgroundJobs.franchiseRelationsJob' => 'Догрузка связей франшиз',
			'backgroundJobs.metadataMatches' => 'Совпадения метаданных',
			'backgroundJobs.proposedFranchise' => 'Предлагаемая группа',
			'backgroundJobs.existingFranchise' => 'Существующая группа',
			'backgroundJobs.franchiseTarget' => ({required Object title}) => 'Добавить в «${title}»',
			'backgroundJobs.combineFranchise' => 'Объединить',
			'backgroundJobs.doNotCombineFranchise' => 'Не объединять',
			'backgroundJobs.gotoReview' => 'Перейти к выбору →',
			'backgroundJobs.hotkeysHint' => '1–4 — выбрать · S или Space — пропустить · Delete — удалить',
			'backgroundJobs.keepAll' => 'Оставить все как есть',
			'backgroundJobs.keepAllHelp' => 'Оставить все тайтлы без привязки',
			'backgroundJobs.keepAsIs' => 'Оставить как есть',
			'backgroundJobs.keptToast' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: 'Оставлено без привязки ${count} тайтла.', many: 'Оставлено без привязки ${count} тайтлов.', one: 'Оставлен без привязки ${count} тайтл.', other: 'Оставлено без привязки ${count} тайтла.', zero: 'Тайтлов оставлено без привязки: ${count}.', ), 
			'backgroundJobs.listSearchPlaceholder' => 'Поиск по списку…',
			'backgroundJobs.matchScore' => ({required num score}) => '${score}% совпадение',
			'backgroundJobs.noCandidates' => 'Точных совпадений не найдено. Воспользуйтесь кнопкой «Найти вручную» или оставьте запись как есть.',
			'backgroundJobs.noListResults' => 'Ничего не найдено',
			'backgroundJobs.openProcesses' => 'Открыть фоновые процессы',
			'backgroundJobs.openWindow' => 'Открыть окно процессов',
			'backgroundJobs.pendingCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: 'Требуют уточнения: ${count}', many: 'Требуют уточнения: ${count}', one: 'Требует уточнения: ${count}', other: 'Требуют уточнения: ${count}', zero: 'Требуют уточнения: ${count}', ), 
			'backgroundJobs.progress' => ({required num current, required num total}) => 'Прогресс: ${current} / ${total}',
			'backgroundJobs.progressPercentFailed' => ({required String percent}) => 'Ошибка · ${percent}%',
			'backgroundJobs.refineBadge' => 'Уточнить',
			'backgroundJobs.remainingMin' => ({required num min}) => '~${min} мин. осталось',
			'backgroundJobs.resolveAllPriority' => 'Авто-выбор по приоритету',
			'backgroundJobs.resolveAllPriorityHelp' => ({required num score}) => 'Автоматически привязать совпадения с оценкой от ${score}%',
			'backgroundJobs.resolvedAsyncToast' => 'Выбор сохранен. Данные обновляются в фоне.',
			'backgroundJobs.resolvedByPriorityToast' => ({required num applied, required num skipped}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(applied, few: 'Автоматически применено ${applied} совпадения. Пропущено тайтлов со слабыми совпадениями: ${skipped}.', many: 'Автоматически применено ${applied} совпадений. Пропущено тайтлов со слабыми совпадениями: ${skipped}.', one: 'Автоматически применено ${applied} совпадение. Пропущено тайтлов со слабыми совпадениями: ${skipped}.', other: 'Автоматически применено ${applied} совпадения. Пропущено тайтлов со слабыми совпадениями: ${skipped}.', zero: 'Автоматически применено 0 совпадений. Пропущено тайтлов со слабыми совпадениями: ${skipped}.', ), 
			'backgroundJobs.resolvedToast' => ({required String title}) => '«${title}» привязан к выбранному источнику.',
			'backgroundJobs.searchPlaceholder' => 'Поиск по названию или вставьте прямую ссылку (AniList, Shikimori, MangaDex...)',
			'backgroundJobs.skipNext' => 'Пропустить (следующий)',
			'backgroundJobs.suggestions' => 'Результаты ручного поиска',
			'backgroundJobs.tabQueue' => 'Очередь задач',
			'backgroundJobs.tabReview' => 'Требуют уточнения',
			'backgroundJobs.throttleNotice' => 'Обогащение выполняется с безопасными паузами (2.5 сек между тайтлами), чтобы AniList, MangaDex и Shikimori не заблокировали ваш IP-адрес за спам запросами. Процесс идет автономно в фоне — вы можете закрыть это окно и продолжать пользоваться трекером.',
			'backgroundJobs.attachReliableMatches' => 'Автоматически привязать кандидатов с надежным совпадением (балл ≥ 50)',
			'backgroundJobs.keepAllWithoutLink' => 'Оставить все как есть (без привязки)',
			'backgroundJobs.keepWithoutLink' => 'Оставить как есть (без привязки)',
			'backgroundJobs.candidateDetailsHint' => 'Нажмите для подробного просмотра',
			'backgroundJobs.deleteFromLibrary' => 'Удалить тайтл из библиотеки',
			'backgroundJobs.searchRussianTitle' => 'Искать по русскому названию',
			'backgroundJobs.searchRomajiTitle' => 'Искать по латинице / Romaji',
			'backgroundJobs.episodeAbbreviation' => 'эп.',
			'backgroundJobs.chapterAbbreviation' => 'гл.',
			'calendarFlow.deadlinesFailed' => 'Не удалось обновить сроки. Данные об отставании могли устареть.',
			'card.chapters' => ({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: '${current} / ${total} гл.', many: '${current} / ${total} гл.', one: '${current} / ${total} гл.', other: '${current} / ${total} гл.', zero: '${current} / — гл.', ), 
			'card.chaptersTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: '${total} гл.', many: '${total} гл.', one: '${total} гл.', other: '${total} гл.', zero: '— гл.', ), 
			'card.confirmDelete' => ({required String title}) => 'Удалить «${title}»?',
			'card.copiedToast' => 'Скопировано!',
			'card.decrement' => 'Уменьшить прогресс',
			'card.deleteAria' => ({required String title}) => 'Удалить ${title}',
			'card.episodes' => ({required num total, required num current}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: '${current} / ${total} эп.', many: '${current} / ${total} эп.', one: '${current} / ${total} эп.', other: '${current} / ${total} эп.', zero: '${current} / — эп.', ), 
			'card.episodesTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: '${total} эп.', many: '${total} эп.', one: '${total} эп.', other: '${total} эп.', zero: '— эп.', ), 
			'card.hours' => ({required num hours}) => '${hours} ч.',
			'card.increment' => 'Увеличить прогресс',
			'card.movie' => ({required num minutes}) => '${minutes} мин.',
			'card.openDetails' => ({required String title}) => 'Открыть ${title}',
			'card.pages' => ({required num current, required num total}) => '${current} / ${total} стр.',
			'card.pagesTotal' => ({required num total}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: '${total} стр.', many: '${total} стр.', one: '${total} стр.', other: '${total} стр.', zero: '—', ), 
			'card.volume' => ({required num volume}) => 'Том ${volume}',
			'chronicleCycles.editHint' => 'Чтобы посмотреть или исправить цикл, откройте тайтл и выберите «История и повторы».',
			'chronicleCycles.more' => 'Показана часть хроники. Загрузить ещё',
			'closeAppModal.apply' => 'Применить',
			'closeAppModal.backgroundDescription' => 'Интерфейс закрывается, сервер продолжает работать в фоне, иконка остаётся в системном трее.',
			'closeAppModal.backgroundTitle' => 'Сворачивать в трей',
			'closeAppModal.backgroundToast' => 'Tsundoku работает в фоне — иконка в системном трее. Можно закрыть вкладку.',
			'closeAppModal.cancel' => 'Отмена',
			'closeAppModal.confirmExit' => 'Выйти',
			'closeAppModal.confirmTray' => 'Свернуть в трей',
			'closeAppModal.exitDescription' => 'Останавливает сервер, закрывает окно и выгружает иконку из трея.',
			'closeAppModal.exitTitle' => 'Полный выход из Tsundoku',
			'closeAppModal.forcePromptHint' => 'Выбор действует один раз. Для кнопки закрытия окна сохраняется правило из раздела «Настройки → Приложение».',
			'closeAppModal.rememberChoice' => 'Запомнить мой выбор',
			'closeAppModal.stoppedDescription' => 'Эту вкладку можно закрыть',
			'closeAppModal.stoppedTitle' => 'Tsundoku успешно остановлен',
			'closeAppModal.title' => 'Управление Tsundoku',
			'common.add' => 'Добавить',
			'common.adding' => 'Добавление…',
			'common.back' => 'Назад',
			'common.cancel' => 'Отмена',
			'common.close' => 'Закрыть',
			'common.collapse' => 'Свернуть',
			'common.comingSoon' => 'Скоро',
			'common.copied' => 'Скопировано!',
			'common.copy' => 'Скопировать',
			'common.delete' => 'Удалить',
			'common.details' => 'Подробнее',
			'common.expand' => 'Развернуть',
			'common.loading' => 'Загрузка…',
			'common.noData' => 'Пока нет данных',
			'common.retry' => 'Повторить',
			'common.save' => 'Сохранить',
			'common.searchShortcut' => 'Ctrl K',
			'common.saving' => 'Сохранение…',
			'common.openInBrowser' => 'Открыть в браузере',
			'common.openTrailerInBrowser' => 'Открыть трейлер в браузере',
			'common.trailerFrameTitle' => ({required String title}) => 'Трейлер — ${title}',
			'confirmDialog.cancel' => 'Отмена',
			'confirmDialog.confirm' => 'Подтвердить',
			'confirmDialog.irreversible' => 'Это действие необратимо.',
			'confirmDialog.rememberForever' => 'Запомнить выбор',
			'confirmDialog.rememberHour' => 'Запомнить выбор на 1 час',
			'contextMenu.backgroundJobs' => 'Фоновые процессы',
			'contextMenu.consoleLogs' => 'Консоль логов',
			'contextMenu.copy' => 'Скопировать',
			'contextMenu.copyCoverUrl' => 'Скопировать ссылку на обложку',
			'contextMenu.copyImage' => 'Скопировать изображение в буфер',
			'contextMenu.copyLink' => 'Скопировать ссылку',
			'contextMenu.copyTitle' => 'Скопировать название',
			'contextMenu.coverHidden' => 'Обложка скрыта',
			'contextMenu.hideCover' => 'Скрыть обложку (Блюр)',
			'contextMenu.showCover' => 'Показать обложку',
			'contextMenu.rating' => 'Оценка',
			'contextMenu.linkCopied' => 'Ссылка скопирована',
			'contextMenu.openDataDir' => 'Открыть папку с данными (data)',
			'contextMenu.openInBrowser' => 'Открыть в браузере (Zen)',
			'contextMenu.openLinkInBrowser' => 'Открыть ссылку в браузере',
			'contextMenu.openOnSource' => ({required String source}) => 'Открыть на ${source}',
			'contextMenu.openTitleFolder' => 'Открыть папку тайтла',
			'contextMenu.posterMissing' => 'Локальный файл постера не найден',
			'contextMenu.randomTitle' => 'Случайный тайтл',
			'contextMenu.reloadPage' => 'Перезагрузить страницу',
			'contextMenu.revealPoster' => 'Открыть файл постера в проводнике',
			'contextMenu.revealed' => 'Открыто в проводнике',
			'contextMenu.savePosterAs' => 'Сохранить постер как…',
			'contextMenu.searchExternal' => 'Искать во внешней базе',
			'contextMenu.searchInLibrary' => 'Искать в библиотеке',
			'contextMenu.title' => 'Контекстное меню',
			'controlsFlow.inheritCoverBlur' => 'Как у источника',
			'coversModal.activeBadge' => 'Активная',
			'coversModal.addAction' => 'Добавить',
			'coversModal.addByUrl' => 'URL',
			'coversModal.addCover' => 'Добавить обложку',
			'coversModal.addCoverWithCount' => ({required int count}) => 'Добавить обложку (${count})',
			'coversModal.addedAt' => 'Добавлена',
			'coversModal.cancel' => 'Отмена',
			'coversModal.chooseFile' => 'Выберите изображение',
			'coversModal.close' => 'Закрыть',
			'coversModal.coverAdded' => 'Обложка добавлена',
			'coversModal.coverDeleted' => 'Обложка удалена',
			'coversModal.coverSelected' => 'Обложка выбрана',
			'coversModal.coverUploaded' => 'Обложка загружена',
			'coversModal.delete' => 'Удалить',
			'coversModal.deleteConfirm' => 'Удалить эту обложку?',
			'coversModal.deleteConfirmBtn' => 'Удалить',
			'coversModal.deleteShortConfirm' => 'Удалить?',
			'coversModal.downloading' => 'Скачивание…',
			'coversModal.fetchVolumes' => 'Обложки томов',
			'coversModal.fetchingVolumes' => 'Загрузка томов…',
			'coversModal.noCovers' => 'Нет сохранённых обложек',
			'coversModal.openCovers' => 'Обложки',
			'coversModal.select' => 'Выбрать',
			'coversModal.selected' => 'Выбрана',
			'coversModal.setAsActive' => 'Сделать активной',
			'coversModal.source' => 'Источник',
			'coversModal.title' => 'Управление обложками',
			'coversModal.uploadFile' => 'Файл',
			'coversModal.uploading' => 'Загрузка…',
			'coversModal.urlPlaceholder' => 'https://example.com/cover.jpg',
			'coversModal.volumesLoaded' => 'Обложки томов загружены',
			'createModal.invalidScore' => 'Введите оценку от 1 до 10 или оставьте поле пустым.',
			'createModal.detailLoadFailed' => 'Не удалось загрузить данные для редактирования.',
			'createModal.actions.cancel' => 'Отмена',
			'createModal.actions.saving' => 'Сохранение…',
			'createModal.actions.submitAdd' => 'Добавить',
			'createModal.actions.submitSave' => 'Сохранить',
			'createModal.addSeason' => 'Добавить сезон',
			'createModal.altTitlesModule.add' => 'Добавить',
			'createModal.altTitlesModule.cancel' => 'Отмена',
			'createModal.altTitlesModule.empty' => 'Пока нет альтернативных названий',
			'createModal.altTitlesModule.quickAddPlaceholder' => 'Название 1 / Название 2',
			'createModal.altTitlesModule.remove' => 'Удалить',
			'createModal.editTitle' => 'Редактировать медиа',
			'createModal.episodesCountLabel' => ({required int count}) => 'Эпизоды: ${count}',
			'createModal.eyebrow' => 'Новая запись',
			'createModal.eyebrowEdit' => 'Редактирование',
			'createModal.fields.altTitles' => 'Альтернативные названия',
			'createModal.fields.author' => 'Автор',
			'createModal.fields.bookFormats.audiobook' => 'Аудиокнига',
			'createModal.fields.bookFormats.book' => 'Обычная книга',
			'createModal.fields.bookFormats.comics' => 'Комикс',
			'createModal.fields.bookFormats.ebook' => 'Электронная книга',
			'createModal.fields.bookFormats.light_novel' => 'Ранобэ / Лайт-новелла',
			'createModal.fields.bookFormats.web_novel' => 'Веб-новелла',
			'createModal.fields.coverUrl' => 'Обложка',
			'createModal.fields.currentVolume' => 'Текущий том',
			'createModal.fields.durationMinutes' => 'Длительность (мин.)',
			'createModal.fields.episodes' => 'Эпизоды',
			'createModal.fields.finishedAt' => 'Завершение',
			'createModal.fields.format' => 'Формат',
			'createModal.fields.hoursPlayed' => 'Часы',
			'createModal.fields.isAnime' => 'Это аниме?',
			'createModal.fields.network' => 'Сеть',
			'createModal.fields.notes' => 'Заметки',
			'createModal.fields.platform' => 'Платформа',
			'createModal.fields.score' => 'Оценка',
			'createModal.fields.season' => 'Сезон',
			'createModal.fields.startedAt' => 'Начало',
			'createModal.fields.studio' => 'Студия',
			'createModal.fields.title' => 'Название',
			'createModal.fields.totalChapters' => 'Главы',
			'createModal.fields.totalPages' => 'Страницы',
			'createModal.fields.totalVolumes' => 'Тома',
			'createModal.fields.type' => 'Тип',
			'createModal.imagesModule.createModeHint' => 'Загрузка файлов и галерея обложек станут доступны после создания записи',
			'createModal.imagesModule.dropHere' => 'Нажмите или перетащите изображения сюда',
			'createModal.imagesModule.multiUrlsPlaceholder' => 'https://… (по одной ссылке в строке)',
			'createModal.modules.altTitles' => 'Альтернативные названия',
			'createModal.modules.base' => 'Базовые данные',
			'createModal.modules.category' => 'Категория',
			'createModal.modules.images' => 'Обложки и изображения',
			'createModal.modules.main' => 'Основные данные и категория',
			'createModal.modules.notes' => 'Заметки',
			'createModal.modules.quotes' => 'Цитаты и выписки',
			'createModal.placeholders.author' => 'Автор',
			'createModal.placeholders.network' => 'Стриминг или телеканал',
			'createModal.placeholders.notes' => 'Личные заметки',
			'createModal.placeholders.platform' => 'PC, PlayStation, Switch',
			'createModal.placeholders.season' => 'Название сезона',
			'createModal.placeholders.studio' => 'Студия',
			'createModal.placeholders.title' => 'Например, The Witcher 3',
			'createModal.removeSeason' => 'Удалить',
			'createModal.seasonNumber' => ({required int number}) => 'Сезон ${number}',
			'createModal.seasonNumberWithTitle' => ({required int number, required String title}) => 'Сезон ${number} — ${title}',
			'createModal.seasonsReadonly' => 'Сезоны редактируются на странице сериала',
			'createModal.title' => 'Добавить медиа',
			'createModal.validation.coverUrlInvalid' => 'Обложка: ссылка http(s) или локальный путь, например /media-assets/...',
			'createModal.validation.titleRequired' => 'Укажите название.',
			'createModal.workspaceWindow.collapse' => 'Свернуть',
			'createModal.workspaceWindow.expand' => 'Развернуть',
			'creator.author' => 'Автор',
			'creator.averageScore' => 'Средний балл',
			'creator.completedOf' => ({required num completed, required num total}) => 'Завершено: ${completed} из ${total}',
			'creator.developer' => 'Разработчик',
			'creator.director' => 'Режиссёр',
			'creator.inLibrary' => 'В вашей медиатеке',
			'creator.loading' => 'Загружаем статистику…',
			'creator.mangaka' => 'Мангака',
			'creator.network' => 'Телесеть',
			'creator.noCreator' => 'Информация о создателе пока недоступна',
			'creator.noOtherItems' => 'Это единственное произведение автора в вашей медиатеке',
			'creator.otherWorks' => 'Другие работы в вашей медиатеке',
			'creator.searchMore' => 'Искать ещё работы',
			'creator.staffHeading' => 'Авторы и создатели',
			'creator.studio' => 'Студия',
			'creator.titlesCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} тайтла', many: '${count} тайтлов', one: '${count} тайтл', other: '${count} тайтла', zero: '${count} тайтлов', ), 
			'cycleStats.title' => 'Завершения и повторы',
			'cycleStats.all' => 'За всё время',
			'cycleStats.year' => 'По годам',
			'cycleStats.previous' => 'Предыдущий год',
			'cycleStats.next' => 'Следующий год',
			'cycleStats.whole' => 'Весь год',
			'cycleStats.works' => 'Уникальные завершённые произведения',
			'cycleStats.cycles' => 'Завершённые циклы',
			'cycleStats.repeated' => 'Повторные завершения',
			'cycleStats.dropped' => 'Брошенные циклы',
			'cycleStats.unknown' => 'Завершения без даты за всё время',
			'cycleStats.help' => 'Каждое произведение учитывается один раз за период. Завершение считается повторным, даже если предыдущее было в другом году. Завершения без даты учитываются только за всё время.',
			'cycleStats.activity' => 'Активность за все циклы',
			'cycleStats.units' => 'Итоги за всё время включают незаконченные и брошенные циклы. Учитываются только записанные данные. Время просмотра рассчитано по известной длительности. Часы Steam учтены один раз для каждой игры.',
			'cycleStats.minutes' => 'Примерное время просмотра (мин)',
			'cycleStats.volumes' => 'Прочитано томов',
			'cycleStats.manual' => 'Время в играх вручную (ч)',
			'cycleStats.steam' => 'Общее время в Steam (ч)',
			'cycles.heading' => 'История и повторы',
			'cycles.read' => 'Читать заново',
			'cycles.watch' => 'Смотреть заново',
			'cycles.play' => 'Играть заново',
			'cycles.watched' => 'Повторный просмотр',
			'cycles.current' => ({required num number}) => 'Текущий цикл ${number}',
			'cycles.latest' => ({required num number}) => 'Последний цикл ${number}',
			'cycles.past' => ({required num number}) => 'Цикл ${number}',
			'cycles.earlier' => 'Предыдущие циклы',
			'cycles.readCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: 'Прочитано ${count} раз', few: 'Прочитано ${count} раза', many: 'Прочитано ${count} раз', other: 'Прочитано ${count} раза', ), 
			'cycles.watchCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: 'Просмотрено ${count} раз', few: 'Просмотрено ${count} раза', many: 'Просмотрено ${count} раз', other: 'Просмотрено ${count} раза', ), 
			'cycles.playCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: 'Пройдено ${count} раз', few: 'Пройдено ${count} раза', many: 'Пройдено ${count} раз', other: 'Пройдено ${count} раза', ), 
			'cycles.includingRepeats' => ({required String summary}) => '${summary} с учётом повторов',
			'cycles.continueHint' => 'Прогресс и статус можно изменить на странице произведения.',
			'cycles.start' => 'Дата начала',
			'cycles.finish' => 'Дата окончания',
			'cycles.unknown' => 'Неизвестно',
			'cycles.clear' => ({required String label}) => 'Очистить поле «${label}»',
			'cycles.startHint' => 'Текущий цикл останется в истории. Прогресс начнётся с нуля, статус сменится на «В процессе». Это может повлиять на фильтры по статусу и текущие цели.',
			'cycles.filmHint' => 'Добавить ещё один завершённый просмотр за выбранный день. Предыдущий просмотр останется в истории.',
			'cycles.sameDay' => 'В этот день уже есть завершение. Подтвердите, чтобы учесть ещё одно.',
			'cycles.editHint' => 'Изменится только этот прошлый цикл. Даты и статус могут повлиять на число завершений и годовые цели.',
			'cycles.remove' => 'Удалить последний повтор',
			'cycles.removeHint' => 'Последний цикл и его прогресс будут удалены. Предыдущий цикл станет текущим. Произведение, заметки и оценка сохранятся.',
			'cycles.restore' => 'Будет восстановлен',
			'cycles.undo' => 'Отменить повтор',
			'cycles.saved' => 'Цикл сохранён',
			'cycles.removed' => 'Предыдущий цикл восстановлен',
			'cycles.older' => 'Более ранние циклы',
			'cycles.newer' => 'Более поздние циклы',
			'cycles.correct' => ({required num number}) => 'Изменить цикл ${number}',
			'cycles.noData' => 'Прогресс не указан',
			'cycles.pages' => 'Страницы',
			'cycles.volumes' => 'Тома',
			'cycles.chapters' => 'Главы',
			'cycles.episodes' => 'Серии',
			'cycles.hours' => 'Часы игры',
			'cycles.steam' => 'Всего часов за все прохождения',
			'cycles.duration' => 'Длительность (мин)',
			'cycles.episodeLength' => 'Длительность серии (мин)',
			'cycles.volume' => ({required num number}) => 'Том ${number}',
			'cycles.season' => ({required num number}) => 'Сезон ${number}',
			'cycles.loadFailed' => 'Не удалось загрузить историю циклов.',
			'cycles.unknownWrite' => 'Не удалось подтвердить изменение. Перед повтором обновите историю.',
			'cycles.stale' => 'Данные изменились. Обновите историю перед повторным изменением.',
			'cycles.invalid' => 'Проверьте прогресс и даты. Циклы должны следовать друг за другом.',
			'cycles.reload' => 'Обновить историю',
			'cycles.unavailable' => 'История недоступна. Проверьте, поддерживает ли сервер повторы и не удалено ли произведение.',
			'cycles.editing' => ({required num number}) => 'Изменить прошлый цикл ${number}',
			'cycles.denied' => 'Сервер отклонил операцию.',
			'cycles.bounds' => 'Введите допустимое целое число',
			'cycles.dismissDraft' => 'Обновить и сбросить изменения',
			'detail.confirmProgressReset' => ({required Object title}) => 'Изменить статус «${title}»?',
			'detail.progressResetWarning' => ({required Object progress}) => 'Весь прогресс будет обнулён. Сейчас отмечено ${progress}.',
			'detail.actionsMore' => 'Другие действия',
			'detail.actionsTitle' => 'Действия',
			'detail.activity' => 'Активность',
			'detail.activityModal.close' => 'Закрыть',
			'detail.activityModal.deleteConfirmBtn' => 'Удалить',
			'detail.activityModal.filterByDateLabel' => 'Фильтр по дате:',
			'detail.addNoteHint' => '+ Добавить личные заметки или впечатления',
			'detail.addToLists' => 'В списки',
			'detail.addVolume' => 'Добавить том',
			'detail.altTitlesLabel' => 'Альтернативные названия',
			'detail.altTitlesLess' => 'Свернуть',
			'detail.altTitlesMore' => ({required num count}) => '+${count} ещё',
			'detail.altTitlesTab' => ({required num count}) => 'Названия (${count})',
			'detail.applyScore' => 'Применить',
			'detail.autoRefreshCheckNow' => 'Проверить обновления',
			'detail.autoRefreshDefault' => 'По умолчанию',
			'detail.autoRefreshDisabled' => 'Отключено',
			'detail.autoRefreshDone' => 'Автопроверка выполнена',
			'detail.autoRefreshFinished' => 'Релиз завершён',
			'detail.autoRefreshFinishedHint' => 'Автопроверка отключена',
			'detail.autoRefreshFixedInterval' => ({required num days}) => 'Раз в ${days} дн.',
			'detail.autoRefreshHiatus' => 'На паузе у автора',
			'detail.autoRefreshInterval' => ({required num days}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(days, few: 'раз в ${days} дн.', many: 'раз в ${days} дн.', one: 'раз в ${days} дн.', other: 'раз в ${days} дн.', zero: 'раз в ${days} дн.', ), 
			'detail.autoRefreshSettings' => 'Настроить автообновление',
			'detail.autoRefreshTitle' => 'Автообновление',
			'detail.backToLibrary' => 'Назад',
			'detail.bannerCompleted' => 'Все серии просмотрены',
			'detail.bannerNextEpisode' => 'Следующая серия',
			'detail.bannerNextEpisodeTag' => ({required int season, required int episode}) => 'Следующая серия S${season}E${episode}',
			'detail.byCriteria' => 'По критериям',
			'detail.cachedForDays' => 'Кэшируется на 30 дней',
			'detail.castTitle' => 'В главных ролях',
			'detail.changeSource' => 'Сменить источник',
			'detail.sourceChanged' => 'Источник изменён.',
			'detail.chaptersLabel' => 'Главы',
			'detail.charactersTitle' => 'Персонажи',
			'detail.clearRating' => 'Сбросить',
			'detail.collapse' => 'Свернуть',
			'detail.comboUseTyped' => ({required String value}) => 'Использовать «${value}»',
			'detail.compactViewTooltip' => 'Компактный вид',
			'detail.countryOfOrigin' => 'Страна',
			'detail.currentTitleBadge' => 'Текущий тайтл',
			'detail.detailedAverage' => 'Среднее',
			'detail.detailedAverageLabel' => 'Среднее:',
			'detail.detailedScoreTitle' => 'Детальная оценка',
			'detail.detailsTitle' => 'Характеристики',
			'detail.durationLabel' => 'Хронометраж',
			'detail.endDateLabel' => 'Дата окончания',
			'detail.endedLabel' => 'Завершение',
			'detail.episodeTitle' => ({required num episode}) => 'Серия ${episode}',
			'detail.episodesLabel' => 'Серии',
			'detail.externalRating' => 'Рейтинг базы',
			'detail.externalRatingEmpty' => 'Нет данных',
			'detail.eyebrow' => 'Карточка медиа',
			'detail.factsChapters' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} главы', many: '${count} глав', one: '${count} глава', other: '${count} главы', zero: '${count} глав', ), 
			'detail.factsEpisodes' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} серии', many: '${count} серий', one: '${count} серия', other: '${count} серии', zero: '${count} серий', ), 
			'detail.factsHours' => ({required num count, required String displayCount}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${displayCount} часа', many: '${displayCount} часов', one: '${displayCount} час', other: '${displayCount} часа', zero: '${displayCount} часов', ), 
			'detail.factsMinPerEp' => ({required int minutes}) => '${minutes} мин. / эп.',
			'detail.factsMinutes' => ({required int minutes}) => '${minutes} мин.',
			'detail.factsPages' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} страницы', many: '${count} страниц', one: '${count} страница', other: '${count} страницы', zero: '${count} страниц', ), 
			'detail.factsVolumes' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} тома', many: '${count} томов', one: '${count} том', other: '${count} тома', zero: '${count} томов', ), 
			'detail.filesAttach' => 'Прикрепить файл',
			'detail.filesAttachFailed' => 'Не удалось прикрепить файл',
			'detail.filesAttached' => 'Файл прикреплён',
			'detail.filesDelete' => 'Удалить файл',
			'detail.filesDeleteConfirm' => ({required String name}) => 'Удалить файл «${name}» с диска?',
			'detail.filesDeleteConfirmBtn' => 'Удалить',
			'detail.filesDeleteFailed' => 'Не удалось удалить файл',
			'detail.filesDeleted' => 'Файл удалён',
			'detail.filesDownload' => 'Скачать',
			'detail.filesDropHere' => 'Отпустите файл, чтобы прикрепить',
			'detail.filesEmpty' => 'Пока нет прикреплённых файлов. Перетащите файл сюда или нажмите «Прикрепить файл».',
			'detail.filesOpen' => 'Открыть в системной программе',
			'detail.filesOpenFailed' => 'Не удалось открыть файл в системной программе',
			'detail.filesOpened' => 'Файл открыт в системной программе',
			'detail.filesSizeBytes' => ({required num bytes}) => '${bytes} Б',
			'detail.filesSizeKb' => ({required String size}) => '${size} КБ',
			'detail.filesSizeMb' => ({required String size}) => '${size} МБ',
			'detail.filesTitle' => 'Файлы и документы',
			'detail.filesUploading' => 'Загрузка файла…',
			'detail.fillMissing' => 'Дополнить данные…',
			'detail.fillMissingCancel' => 'Отмена',
			'detail.fillMissingDone' => 'Пустые поля дополнены из источника.',
			_ => null,
		} ?? switch (path) {
			'detail.fillMissingHint' => 'Заполнит только пустые поля из выбранного источника. Уже заполненное не изменится.',
			'detail.fillMissingRunning' => 'Дополняю поля…',
			'detail.fillMissingSource' => 'Источник',
			'detail.fillMissingSourcesFailed' => 'Не удалось загрузить список источников.',
			'detail.fillMissingTitle' => 'Дополнить данные',
			'detail.formatAnime' => 'Аниме',
			'detail.formatBook' => 'Книга',
			'detail.formatGame' => 'Игра',
			'detail.formatLabel' => 'Формат',
			'detail.formatManga' => 'Манга',
			'detail.formatMovie' => 'Фильм',
			'detail.formatSeries' => 'Сериал',
			'detail.formats.manga' => 'Манга',
			'detail.formats.movie' => 'Фильм',
			'detail.formats.music' => 'Клип',
			'detail.formats.novel' => 'Ранобэ',
			'detail.formats.ona' => 'ONA',
			'detail.formats.oneShot' => 'Ваншот',
			'detail.formats.ova' => 'OVA',
			'detail.formats.special' => 'Спешл',
			'detail.formats.tv' => 'Сериал',
			'detail.franchisePart' => ({required num part}) => 'Часть ${part}',
			'detail.franchisePrequel' => 'Преквел',
			'detail.franchiseSequel' => 'Сиквел',
			'detail.franchiseTitle' => 'Франшиза и хронология',
			'detail.galleryCopyFailed' => 'Не удалось скопировать картинку',
			'detail.galleryCopyImage' => 'Скопировать картинку в буфер',
			'detail.galleryCopyUrl' => 'Скопировать ссылку',
			'detail.galleryDelete' => 'Удалить из галереи',
			'detail.galleryDeleteConfirm' => 'Удалить этот скриншот из галереи?',
			'detail.galleryDeleteConfirmBtn' => 'Удалить',
			'detail.galleryDeleteFailed' => 'Не удалось удалить скриншот',
			'detail.galleryDeleted' => 'Скриншот удалён',
			'detail.galleryDownloadFailed' => 'Не удалось скачать изображение',
			'detail.galleryDownloadImage' => 'Скачать изображение',
			'detail.galleryEmpty' => 'Галерея пуста. Нажмите Ctrl+V, чтобы вставить скриншот из буфера обмена.',
			'detail.galleryImageCopied' => 'Картинка скопирована в буфер обмена',
			'detail.galleryPasteHint' => 'Совет: скриншот можно вставить прямо из буфера обмена — Ctrl+V',
			'detail.galleryReveal' => 'Открыть файл в проводнике',
			'detail.galleryRevealFailed' => 'Не удалось открыть папку в проводнике',
			'detail.galleryScreenshotAdded' => 'Скриншот добавлен в галерею!',
			'detail.gallerySetCover' => 'Сделать обложкой тайтла',
			'detail.gallerySetCoverDone' => 'Обложка обновлена',
			'detail.gallerySetCoverFailed' => 'Не удалось назначить обложку',
			'detail.galleryUpload' => 'Загрузить картинку',
			'detail.galleryUploadFailed' => 'Не удалось добавить скриншот',
			'detail.galleryUploading' => 'Обработка скриншота…',
			'detail.galleryUrlCopied' => 'Ссылка скопирована',
			'detail.galleryViewFull' => 'Открыть в полном размере',
			'detail.genresLabel' => 'Жанры',
			'detail.genresMore' => ({required num count}) => '+ ещё ${count}',
			'detail.groupAdaptations' => 'Адаптации и Манга',
			'detail.groupMain' => 'Основные истории (Сиквелы и Приквелы)',
			'detail.groupOthers' => 'Рекапы и Другое',
			'detail.groupSpinoffs' => 'Спин-оффы и Истории',
			'detail.hideSupporting' => 'Скрыть второстепенных',
			'detail.historyTitle' => 'Ваша история',
			'detail.hoursLabel' => 'Время в игре',
			'detail.gameAchievements.title' => 'Достижения',
			'detail.gameAchievements.unlockedCountLabel' => ({required String title, required String count}) => '${title}, Получено: ${count}',
			'detail.gameAchievements.totalCountLabel' => ({required String title, required String count}) => '${title}, Всего достижений: ${count}',
			'detail.gameAchievements.searchPlaceholder' => 'Поиск достижений по названию и описанию...',
			'detail.gameAchievements.noResults' => 'Достижения не найдены',
			'detail.gameAchievements.notLoaded' => 'Достижения не загружены. Обновите метаданные, чтобы получить их.',
			'detail.gameAchievements.clearAll' => 'Снять все',
			'detail.gameAchievements.clearAllTooltip' => 'Снять отметки со всех достижений',
			'detail.gameAchievements.markAll' => 'Отметить все',
			'detail.gameAchievements.markAllTooltip' => 'Отметить все достижения',
			'detail.gameAchievements.sync' => 'Обновить',
			'detail.gameAchievements.syncTooltip' => 'Синхронизировать достижения со Steam',
			'detail.gameAchievements.syncSuccess' => 'Достижения Steam синхронизированы',
			'detail.gameAchievements.syncFailed' => 'Не удалось синхронизировать достижения Steam',
			'detail.gameAchievements.syncNotLoaded' => 'Синхронизируйте достижения со Steam, чтобы загрузить их.',
			'detail.gameAchievements.syncEmpty' => 'В Steam у этой игры нет достижений.',
			'detail.gameAchievements.unlockedTooltip' => 'Получено (нажмите, чтобы снять)',
			'detail.gameAchievements.lockedTooltip' => 'Не получено (нажмите, чтобы отметить)',
			'detail.gameAchievements.pageSummary' => ({required int page, required int totalPages, required int visible, required int total}) => 'Страница ${page} из ${totalPages} (показано ${visible} из ${total} достижений)',
			'detail.gameAchievements.previousPage' => 'Назад',
			'detail.gameAchievements.nextPage' => 'Вперед',
			'detail.largeViewTooltip' => 'Крупный вид',
			'detail.linkedSourcesAdd' => 'Добавить',
			'detail.linkedSourcesAdded' => 'Источник привязан',
			'detail.linkedSourcesEmpty' => 'Привяжите MangaLib, AniList или другой источник, чтобы держать все записи о тайтле в одном месте.',
			'detail.linkedSourcesFieldsCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} поля', many: '${count} полей', one: '${count} поле', other: '${count} поля', zero: '${count} полей', ), 
			'detail.linkedSourcesIdLabel' => 'ID или ссылка',
			'detail.linkedSourcesKinopoisk' => 'Кинопоиск',
			'detail.linkedSourcesLink' => 'Привязать',
			'detail.linkedSourcesLoadError' => 'Не удалось загрузить источники',
			'detail.linkedSourcesMakePrimary' => 'Сделать основным',
			'detail.linkedSourcesOpen' => 'Открыть на сайте',
			'detail.linkedSourcesPrimarySource' => 'Основной источник',
			'detail.linkedSourcesRelink' => 'Сменить',
			'detail.linkedSourcesRemove' => 'Удалить',
			'detail.linkedSourcesSourceLabel' => 'Источник',
			'detail.linkedSourcesTakenLabel' => 'Взятые данные:',
			'detail.linkedSourcesTitle' => 'Внешние источники',
			'detail.linkedSourcesUpdated' => 'Источники обновлены',
			'detail.bookFormats.light_novel' => 'Ранобэ',
			'detail.bookFormats.web_novel' => 'Веб-новелла',
			'detail.bookFormats.graphic_novel' => 'Графический роман',
			'detail.bookFormats.comics' => 'Комикс',
			'detail.bookFormats.ebook' => 'Электронная книга',
			'detail.bookFormats.audiobook' => 'Аудиокнига',
			'detail.bookFormats.hardcover' => 'Твёрдый переплёт',
			'detail.bookFormats.paperback' => 'Мягкий переплёт',
			'detail.mangaFormats.light_novel' => 'Ранобэ',
			'detail.mangaFormats.manga' => 'Манга',
			'detail.mangaFormats.manhua' => 'Маньхуа',
			'detail.mangaFormats.manhwa' => 'Манхва',
			'detail.mangaFormats.novel' => 'Новелла',
			'detail.mangaFormats.oel' => 'Oel-манга',
			'detail.mangaFormats.web_novel' => 'Веб-новелла',
			'detail.markFavorite' => 'Добавить в избранное',
			'detail.markRead' => 'Отметить как прочитано',
			'detail.markSeasonWatched' => 'Отметить сезон',
			'detail.markVolumeComplete' => 'Отметить том прочитанным',
			'detail.markWatched' => 'Отметить просмотренной',
			'detail.metadataMergeKept' => 'Пустые поля обновлены, ваши правки сохранены.',
			'detail.metadataUpdated' => 'Метаданные обновлены.',
			'detail.minPerEp' => 'мин. / эп.',
			'detail.minShort' => 'мин.',
			'detail.minutesPerEpisodeValue' => ({required num minutes}) => '${minutes} мин. / эп.',
			'detail.noRecommendations' => 'Рекомендации отсутствуют.',
			'detail.noSynopsis' => 'Описание отсутствует.',
			'detail.notFound' => 'Тайтл не найден.',
			'detail.notesHint' => 'Личные мысли, впечатления и черновик отзыва.',
			'detail.notesPlaceholder' => 'У вас пока нет личных заметок по этому тайтлу. Нажмите, чтобы записать впечатления или черновик отзыва...',
			'detail.notesSaved' => 'Заметки сохранены.',
			'detail.notesShort' => 'Заметки',
			'detail.restoreNotes' => 'Развернуть заметки',
			'detail.restoreQuotes' => 'Развернуть цитаты',
			'detail.resizeQuotesNotes' => 'Изменить ширину цитат и заметок',
			'detail.originalLanguage' => 'Язык',
			'detail.originalTitle' => 'Оригинальное название',
			'detail.overviewBadge' => 'Обзор',
			'detail.overwriteCancel' => 'Отмена',
			'detail.overwriteFull' => 'Перезаписать всё из источника',
			'detail.overwriteHint' => 'Что сделать с данными, которые вы изменяли вручную?',
			'detail.overwriteSafe' => 'Обновить только пустые (сохранить мои правки)',
			'detail.overwriteTitle' => 'Обнаружены ваши ручные изменения',
			'detail.pagesLabel' => 'Страницы',
			'detail.platformNotSelected' => 'Не выбрана',
			'detail.playLocationLabel' => 'Место прохождения',
			'detail.playLocationPlaceholder' => 'Выбрать или ввести',
			'detail.playLocationPiratedCopy' => 'Пиратская копия',
			'detail.previewModal.addToLibrary' => 'Добавить в библиотеку',
			'detail.previewModal.addingToLibrary' => 'Добавление…',
			'detail.previewModal.author' => 'Автор',
			'detail.previewModal.chaptersCount' => ({required num count}) => 'Глав: ${count}',
			'detail.previewModal.close' => 'Закрыть',
			'detail.previewModal.count' => 'Количество',
			'detail.previewModal.description' => 'Описание',
			'detail.previewModal.episodesCount' => ({required num count}) => 'Эпизодов: ${count}',
			'detail.previewModal.episodesList' => ({required num count}) => 'Список эпизодов (${count})',
			'detail.previewModal.initialStatus' => 'Начальный статус',
			'detail.previewModal.initialStatusLabel' => 'Начальный статус:',
			'detail.previewModal.noData' => 'Нет данных',
			'detail.previewModal.noDescription' => 'Описание отсутствует',
			'detail.previewModal.noRatings' => 'Рейтинг: Нет данных',
			'detail.previewModal.platform' => 'Платформа',
			'detail.previewModal.studio' => 'Студия / Сеть',
			'detail.previewModal.year' => 'Год',
			'detail.progressShort' => 'Прогресс',
			'detail.progressTitle' => 'Ваш прогресс',
			'detail.progressUnsupported' => 'Для этого типа прогресс не ведётся.',
			'detail.providerLabel' => 'Провайдер',
			'detail.quickFacts' => 'Быстрые факты',
			'detail.quotesAdd' => 'Добавить цитату',
			'detail.quotesCancel' => 'Отмена',
			'detail.quotesContextPlaceholder' => 'Страница или глава (напр. стр. 84)',
			'detail.quotesDelete' => 'Удалить',
			'detail.quotesDeleteConfirmBtn' => 'Удалить',
			'detail.quotesEmpty' => 'У вас пока нет сохранённых цитат. Нажмите +, чтобы выписать любимый отрывок из книги.',
			'detail.quotesPlaceholder' => 'Введите цитату или запоминающийся отрывок...',
			'detail.quotesSave' => 'Сохранить цитату',
			'detail.quotesShort' => 'Цитаты',
			'detail.quotesTitle' => 'Цитаты и выписки',
			'detail.rateButton' => 'Оценить',
			'detail.ratingValue' => ({required num score}) => '${score} / 10',
			'detail.readMore' => 'Читать далее',
			'detail.readingFormatLabel' => 'Формат чтения',
			'detail.readingFormatPresets.0' => 'Электронная',
			'detail.readingFormatPresets.1' => 'Печатная',
			'detail.readingFormatPresets.2' => 'Аудиокнига',
			'detail.relatedEmpty' => 'Этот тайтл не входит ни в одну франшизу.',
			'detail.relatedMissingTitle' => 'Название',
			'detail.relatedUnknownTitle' => 'Неизвестно',
			'detail.relatedPreview.close' => 'Закрыть',
			'detail.relatedSubtitle' => 'Связанные части франшизы, сиквелы, спин-оффы и адаптации',
			'detail.relatedTitle' => 'Связанные тайтлы',
			'detail.relations.adaptation' => 'Адаптация',
			'detail.relations.alternative' => 'Альтернатива',
			'detail.relations.character' => 'Спецвыпуск',
			'detail.relations.other' => 'Связанное',
			'detail.relations.prequel' => 'Приквел',
			'detail.relations.sequel' => 'Сиквел',
			'detail.relations.sideStory' => 'Спин-офф',
			'detail.relations.spinOff' => 'Спин-офф',
			'detail.relations.summary' => 'Рекап',
			'detail.releaseDateLabel' => 'Дата релиза',
			'detail.releaseStatuses.cancelled' => 'Отменён',
			'detail.releaseStatuses.finished' => 'Завершён',
			'detail.releaseStatuses.hiatus' => 'Приостановлен',
			'detail.releaseStatuses.notYetReleased' => 'Анонс',
			'detail.releaseStatuses.releasing' => 'Онгоинг',
			'detail.resetSeason' => 'Сбросить сезон',
			'detail.roleMain' => 'Главный',
			'detail.roleSupporting' => 'Второстепенный',
			'detail.romajiTitle' => 'Название на ромадзи',
			'detail.saveCriteriaOnly' => 'Только критерии',
			'detail.saveDetailedScore' => ({required num score}) => 'Сохранить (${score} ★)',
			'detail.saveNotes' => 'Сохранить заметки',
			'detail.showOriginal' => 'Оригинал',
			'detail.showSupporting' => 'Показать второстепенных',
			'detail.sortAsc' => 'С начала',
			'detail.sortDesc' => 'С конца',
			'detail.source' => 'Источник данных',
			'detail.starAria' => ({required num score}) => 'Поставить оценку ${score}',
			'detail.startDateLabel' => 'Дата начала',
			'detail.startedLabel' => 'Начало',
			'detail.statusAnnounced' => 'Анонс',
			'detail.statusFinished' => 'Завершён',
			'detail.statusOngoing' => 'Онгоинг',
			'detail.statusWithValue' => ({required String status}) => 'Статус: ${status}',
			'detail.synopsisTitle' => 'Синопсис',
			'detail.tabEpisodes' => 'Эпизоды',
			'detail.tabGallery' => 'Галерея',
			'detail.tabOverview' => 'Обзор',
			'detail.tabRecommendations' => 'Рекомендации',
			'detail.tabRelatedMedia' => 'Связанное',
			'detail.tabVolumes' => 'Тома',
			'detail.tagsLabel' => 'Теги',
			'detail.trailerNotFound' => 'Трейлер не найден',
			'detail.trailerAgeRestriction' => 'У видео есть возрастное ограничение',
			'detail.trailerPlaybackFailed' => 'Не удалось загрузить трейлер',
			'detail.trailerOpenBrowser' => 'Открыть в браузере',
			'detail.trailerTitle' => 'Трейлер',
			'detail.translate' => 'Перевести',
			'detail.translating' => 'Перевод…',
			'detail.unmarkFavorite' => 'Убрать из избранного',
			'detail.unmarkRead' => 'Отменить отметку',
			'detail.unwatchAction' => 'Отменить просмотр',
			'detail.updateMetadata' => 'Обновить метаданные',
			'detail.updatingMetadata' => 'Обновление…',
			'detail.userScoreLabel' => 'Ваша оценка',
			'detail.viewGrid' => 'Сетка',
			'detail.viewGrouped' => 'По группам',
			'detail.viewTimeline' => 'Хронология',
			'detail.voiceActorsTitle' => 'Актёры озвучки (сэйю)',
			'detail.voiceStudioLabel' => 'Студия озвучки',
			'detail.voiceStudioPresetsAnime.0' => 'AniLibria',
			'detail.voiceStudioPresetsAnime.1' => 'Студийная Банда',
			'detail.voiceStudioPresetsAnime.2' => 'AniDUB',
			'detail.voiceStudioPresetsAnime.3' => 'Оригинал',
			'detail.voiceStudioPresetsAnime.4' => 'Субтитры',
			'detail.voiceStudioPresetsAnime.5' => 'HDRezka',
			'detail.voiceStudioPresetsOther.0' => 'Netflix',
			'detail.voiceStudioPresetsOther.1' => 'Кинопоиск',
			'detail.voiceStudioPresetsOther.2' => 'HDRezka',
			'detail.voiceStudioPresetsOther.3' => 'LostFilm',
			'detail.voiceStudioPresetsOther.4' => 'Оригинал',
			'detail.voiceStudioPresetsOther.5' => 'Субтитры',
			'detail.voiceStudioPresetsOther.6' => 'Amazon Prime Video',
			'detail.volumeLabel' => 'Текущий том',
			'detail.volumeProgress' => 'Прогресс тома',
			'detail.volumesLabel' => 'Тома',
			'detail.volumesWithCount' => ({required num count}) => 'Тома: ${count}',
			'detail.votes' => ({required num count}) => 'Голосов: ${count}',
			'detail.watchAction' => 'Отметить как просмотрено',
			'detail.watchedOnLabel' => 'Где смотрено',
			'detail.watchedOnPlaceholder' => 'Выберите или введите',
			'detail.yourNotes' => 'Ваши заметки и мысли',
			'detail.yourRating' => 'Ваша личная оценка',
			'detail.yourRatingWithScore' => ({required num score}) => 'Ваша личная оценка: ${score}',
			'detailFlow.galleryActions' => 'Действия со скриншотом',
			'detailFlow.metadataQueued' => 'Обновление метаданных в очереди',
			'detailFlow.reloadFailed' => 'Не удалось загрузить обновлённую карточку',
			'detailModal.author' => 'Автор',
			'detailModal.dateEmpty' => '—',
			'detailModal.delete' => 'Удалить',
			'detailModal.director' => 'Режиссёр',
			'detailModal.edit' => 'Редактировать',
			'detailModal.finishedAt' => 'Завершение',
			'detailModal.network' => 'Сеть',
			'detailModal.platform' => 'Платформа',
			'detailModal.scoreEmpty' => 'Без оценки',
			'detailModal.startedAt' => 'Начало',
			'detailModal.studio' => 'Студия',
			'detailModal.typeLabel' => 'Тип',
			'detailModal.valueEmpty' => '—',
			'detailedScore.gameplay' => 'Геймплей',
			'detailedScore.storyAndLore' => 'Сюжет и мир',
			'detailedScore.visualsAndArt' => 'Графика и арт',
			'detailedScore.musicAndSound' => 'Музыка и звук',
			'detailedScore.enjoyment' => 'Удовольствие',
			'detailedScore.story' => 'Сюжет',
			'detailedScore.characters' => 'Персонажи',
			'detailedScore.writingStyle' => 'Слог и стиль',
			'detailedScore.pacing' => 'Динамика',
			'detailedScore.impact' => 'Впечатление',
			'detailedScore.art' => 'Рисовка',
			'detailedScore.atmosphere' => 'Атмосфера',
			'detailedScore.visuals' => 'Визуал',
			'detailedScore.soundAndSoundtrack' => 'Звук и ОСТ',
			'detailedScore.clearCriterion' => ({required String criterion}) => 'Очистить ${criterion}',
			'dropReason.badgePrefix' => 'Причина: ',
			'dropReason.changeReason' => 'Изменить причину',
			'dropReason.deleteReason' => 'Удалить причину',
			'dropReason.modalTitle' => 'Почему вы решили бросить?',
			'dropReason.notesPlaceholder' => 'Короткая заметка (опционально)...',
			'dropReason.reasonLabel' => 'Причина',
			'dropReason.reasons.abandoned' => 'Заброшено автором / Заморожено',
			'dropReason.reasons.annoying_characters' => 'Бесячие персонажи / Клише',
			'dropReason.reasons.art_downgrade' => 'Испортилась рисовка',
			'dropReason.reasons.bad_perf' => 'Баги / Плохая оптимизация',
			'dropReason.reasons.bad_plot' => 'Разочаровал сюжет / Слитый финал',
			'dropReason.reasons.bad_translation' => 'Ужасный / Машинный перевод',
			'dropReason.reasons.boring' => 'Скучно / Затянуто',
			'dropReason.reasons.fillers' => 'Филлеры / Вода',
			'dropReason.reasons.grind' => 'Унылый гринд / Однообразие',
			'dropReason.reasons.lost_interest' => 'Пропал интерес / Остыл',
			'dropReason.reasons.no_time' => 'Нехватка времени / Усталость',
			'dropReason.reasons.other' => 'Другая причина',
			'dropReason.reasons.too_hard' => 'Непроходимо / Слишком сложно',
			'dropReason.reasons.unspecified' => 'Не указана',
			'dropReason.save' => 'Сохранить',
			'dropReason.skip' => 'Пропустить',
			'editWorkspace.resetLayout' => 'Сбросить раскладку',
			'editorFlow.tags' => 'Теги',
			'editorFlow.tagsHint' => 'Разделяйте теги запятыми или переносами строк.',
			'editorFlow.tagsLines' => 'По одному тегу на строку. Запятые входят в состав этих тегов.',
			'episodes.cancelReset' => 'Отмена',
			'episodes.confirmReset' => 'Точно сбросить?',
			'episodes.filterAll' => 'Все',
			'episodes.filterUnwatched' => 'Не просмотрены',
			'episodes.filterWatched' => 'Просмотрены',
			'episodes.markAll' => 'Всё',
			'episodes.markSeason' => 'Отметить сезон',
			'episodes.markUpTo' => 'все до этой',
			'episodes.nextBadge' => 'Следующая',
			'episodes.noEpisodes' => 'Список серий недоступен',
			'episodes.paceLabelColon' => 'Темп:',
			'episodes.perDay' => 'эп./день',
			'episodes.resetAll' => 'Сбросить всё',
			'episodes.seriesHeading' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Сериал · ${n} сезона', many: 'Сериал · ${n} сезонов', one: 'Сериал · ${n} сезон', other: 'Сериал · ${n} сезона', zero: 'Сериал · ${n} сезонов', ), 
			'episodes.sortNewFirst' => 'Сначала новые',
			'episodes.sortOldFirst' => 'Сначала старые',
			'episodes.sortTitle' => 'Порядок серий',
			'episodes.titlePrefixPattern' => '^(?:Episode|Ep\\.?|Серия|Эпизод)\\s*\\d+\\s*[-–—:.]\\s*',
			'episodes.totalEpProgress' => ({required int total}) => '  / ${total} эп.',
			'episodes.unmarkSeason' => 'Снять сезон',
			'errors.connectionError' => 'Не удалось подключиться к локальному серверу Tsundoku.',
			'errors.connectionTimeout' => 'Превышено время ожидания подключения к серверу.',
			'errors.forbidden' => 'Недостаточно прав токена',
			'errors.receiveTimeout' => 'Сервер не успел завершить операцию вовремя. Попробуйте повторить запрос или выбрать меньше сайтов.',
			'errors.requestCancelled' => 'Запрос был отменён.',
			'errors.requestFailed' => 'Не удалось выполнить запрос.',
			'errors.coverBlurUnavailable' => 'Обновите подключённый сервер Tsundoku, чтобы включить размытие обложек.',
			'errors.unexpected' => 'Произошла непредвиденная ошибка.',
			'errors.invalidJsonc' => 'Файл не является корректным JSON/JSONC.',
			'franchise.editGrouping' => 'Изменить группировку',
			'franchise.ungroup' => 'Разгруппировать всё',
			'franchise.ungroupConfirm' => 'Разгруппировать все тайтлы?',
			'franchise.ungroupHint' => 'Тайтлы вернутся в библиотеку с прогрессом, оценками, заметками и файлами.',
			'franchise.loadingFailed' => 'Не удалось загрузить франшизу',
			'franchise.markPrimaryCover' => 'Сделать обложкой группы',
			'franchise.primaryCover' => 'Главная',
			'franchise.expandAll' => 'Развернуть всё',
			'franchise.collapseAll' => 'Свернуть всё',
			'franchise.allParts' => 'Все',
			'franchise.characteristics' => 'Характеристики',
			'franchise.partCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: '${count} часть', few: '${count} части', many: '${count} частей', other: '${count} части', ), 
			'franchise.progressTitle' => 'Прогресс группы',
			'franchise.progressUnits' => 'Единицы прогресса',
			'franchise.titles' => 'Тайтлы',
			'franchise.hours' => 'Часы',
			'franchise.membersCompleted' => ({required int current, required int total}) => 'Завершено ${current} из ${total}',
			'franchise.timeSpent' => 'Затраченное время',
			'franchise.decreaseProgress' => ({required String title}) => 'Уменьшить прогресс — ${title}',
			'franchise.increaseProgress' => ({required String title}) => 'Увеличить прогресс — ${title}',
			'franchise.startedAt' => 'Дата начала',
			'franchise.completedAt' => 'Дата завершения',
			'franchise.releaseStatus' => 'Статус выхода',
			'franchise.authors' => 'Авторы',
			'franchise.staff' => 'Команда',
			'franchise.cast' => 'Актёры',
			'franchise.people' => 'Авторы и команда',
			'franchise.ratings' => 'Оценки',
			'franchise.averageRatings' => 'Средние оценки группы',
			'franchise.memberRatings' => 'Оценки по частям',
			'franchise.userAverage' => 'Средняя личная оценка',
			'franchise.userOverride' => 'Личная оценка группы',
			'franchise.addNote' => 'Добавить заметку',
			'franchise.editNote' => 'Редактировать заметку',
			'franchise.deleteNote' => 'Удалить заметку этого тайтла?',
			'franchise.editQuote' => 'Редактировать цитату',
			'franchise.deleteQuote' => 'Удалить цитату этого тайтла?',
			'franchise.chooseMember' => 'Выберите тайтл',
			'franchise.addRecommendation' => 'Добавить во франшизу',
			'franchise.blacklistRecommendation' => 'Больше не предлагать тайтл',
			'franchise.noGallery' => 'У тайтлов пока нет изображений',
			'franchise.noFiles' => 'У тайтлов пока нет файлов',
			'franchiseDialog.manualTitle' => 'Объединить в группу',
			'franchiseDialog.editTitle' => 'Редактировать группу',
			'franchiseDialog.newGroup' => 'Новая группа',
			'franchiseDialog.existingGroup' => 'Существующая группа',
			'franchiseDialog.groupTitle' => 'Название группы',
			'franchiseDialog.searchItems' => 'Поиск по библиотеке',
			'franchiseDialog.searchGroups' => 'Поиск по группам',
			'franchiseDialog.recommendedMatches' => 'Рекомендуемые совпадения',
			'franchiseDialog.allTitles' => 'Все тайтлы',
			'franchiseDialog.noItems' => 'Подходящих тайтлов без группы нет.',
			'franchiseDialog.noGroups' => 'Подходящих групп нет.',
			'franchiseDialog.createGroup' => 'Создать группу',
			'franchiseDialog.createGroupWithCount' => ({required int count}) => 'Создать группу (${count})',
			'franchiseDialog.addToGroup' => 'Добавить в группу',
			'franchiseDialog.addMembers' => 'Добавить тайтлы',
			'franchiseDialog.removeMember' => 'Убрать из группы',
			'franchiseDialog.reorderMember' => 'Перетащите для изменения порядка',
			'franchiseDialog.fewMembers' => 'В группе останется меньше двух тайтлов. Разгруппируйте её, чтобы вернуть все тайтлы в библиотеку.',
			'franchiseDialog.ungroup' => 'Разгруппировать',
			'franchiseNavigation.groupTitle' => 'Группа франшизы',
			'franchiseNavigation.memberCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: '${count} участник', few: '${count} участника', many: '${count} участников', other: '${count} участника', ), 
			'franchiseNavigation.inGroup' => ({required Object title}) => 'В группе «${title}»',
			'franchiseNavigation.partOfGroup' => ({required Object title}) => 'Часть группы «${title}»',
			'franchiseNavigation.manualGrouping' => 'Объединить в группу…',
			'franchiseNavigation.libraryResults' => 'Медиатека',
			'franchiseNavigation.activityDate' => 'Последняя активность',
			'genres.genres.action' => 'Боевик',
			'genres.genres.adventure' => 'Приключения',
			'genres.genres.animals' => 'Животные',
			'genres.genres.animation' => 'Анимация',
			'genres.genres.anime' => 'Аниме',
			'genres.genres.arcade' => 'Аркада',
			'genres.genres.art_and_design' => 'Искусство и дизайн',
			'genres.genres.biography' => 'Биография',
			'genres.genres.board_and_card' => 'Настольные и карточные',
			'genres.genres.book' => 'Книга',
			'genres.genres.boys_love' => 'Яой',
			'genres.genres.business_economics' => 'Бизнес и экономика',
			'genres.genres.casual' => 'Казуальная',
			'genres.genres.classic' => 'Классика',
			'genres.genres.comedy' => 'Комедия',
			'genres.genres.comics' => 'Комикс',
			'genres.genres.crime' => 'Криминал',
			'genres.genres.cyberpunk' => 'Киберпанк',
			'genres.genres.dark_fantasy' => 'Тёмное фэнтези',
			'genres.genres.demons' => 'Демоны',
			'genres.genres.detective' => 'Сыщик',
			'genres.genres.documentary' => 'Документальное',
			'genres.genres.donghua' => 'Дунхуа',
			'genres.genres.doujinshi' => 'Додзинси',
			'genres.genres.drama' => 'Драма',
			'genres.genres.early_access' => 'Ранний доступ',
			'genres.genres.ecchi' => 'Этти',
			'genres.genres.education' => 'Образование',
			'genres.genres.erotica' => 'Эротика',
			'genres.genres.fairy_tale' => 'Сказка',
			'genres.genres.family' => 'Семейное',
			'genres.genres.fantasy' => 'Фэнтези',
			'genres.genres.fighting' => 'Файтинг',
			'genres.genres.film_noir' => 'Фильм-нуар',
			'genres.genres.folklore' => 'Фольклор',
			'genres.genres.free_to_play' => 'Бесплатные',
			'genres.genres.game_show' => 'Игровое шоу',
			'genres.genres.gender_bender' => 'Смена пола',
			'genres.genres.girls_love' => 'Юри',
			'genres.genres.gore' => 'Жестокость',
			'genres.genres.gourmet' => 'Кулинария',
			'genres.genres.graphic_novel' => 'Графический роман',
			'genres.genres.gun_fu' => 'Ган-фу',
			'genres.genres.harem' => 'Гарем',
			'genres.genres.hentai' => 'Хентай',
			'genres.genres.historical' => 'Историческое',
			'genres.genres.horror' => 'Ужасы',
			'genres.genres.indie' => 'Инди',
			'genres.genres.isekai' => 'Исекай',
			'genres.genres.josei' => 'Дзёсэй',
			'genres.genres.kids' => 'Детский',
			'genres.genres.light_novel' => 'Ранобэ',
			'genres.genres.mahou_shoujo' => 'Махо-сёдзё',
			'genres.genres.manga' => 'Манга',
			'genres.genres.manhua' => 'Маньхуа',
			'genres.genres.manhwa' => 'Манхва',
			'genres.genres.martial_arts' => 'Боевые искусства',
			'genres.genres.mecha' => 'Меха',
			'genres.genres.medical' => 'Медицина',
			'genres.genres.military' => 'Милитари',
			'genres.genres.mmo' => 'ММО',
			'genres.genres.music' => 'Музыка',
			'genres.genres.mystery' => 'Детектив',
			'genres.genres.news' => 'Новости',
			'genres.genres.one_shot' => 'Ваншот',
			'genres.genres.parody' => 'Пародия',
			'genres.genres.philosophical' => 'Философское',
			'genres.genres.platformer' => 'Платформер',
			'genres.genres.poetry' => 'Поэзия',
			'genres.genres.political' => 'Политика',
			'genres.genres.post_apocalypse' => 'Постапокалиптика',
			'genres.genres.programming_it' => 'Программирование',
			'genres.genres.psychological' => 'Психологическое',
			'genres.genres.puzzle' => 'Головоломка',
			'genres.genres.racing' => 'Гонки',
			'genres.genres.reality_tv' => 'Реалити-шоу',
			'genres.genres.religion' => 'Религия',
			'genres.genres.roguelike' => 'Рогалик',
			'genres.genres.romance' => 'Романтика',
			'genres.genres.rpg' => 'Ролевая игра',
			'genres.genres.sandbox' => 'Песочница',
			'genres.genres.school' => 'Школа',
			'genres.genres.sci_fi' => 'Фантастика',
			'genres.genres.science' => 'Наука',
			_ => null,
		} ?? switch (path) {
			'genres.genres.seinen' => 'Сэйнэн',
			'genres.genres.self_help' => 'Саморазвитие',
			'genres.genres.shooter' => 'Шутер',
			'genres.genres.short' => 'Короткометражка',
			'genres.genres.shoujo' => 'Сёдзё',
			'genres.genres.shounen' => 'Сёнэн',
			'genres.genres.simulation' => 'Симулятор',
			'genres.genres.slice_of_life' => 'Повседневность',
			'genres.genres.space' => 'Космос',
			'genres.genres.space_opera' => 'Космоопера',
			'genres.genres.sports' => 'Спорт',
			'genres.genres.steampunk' => 'Стимпанк',
			'genres.genres.strategy' => 'Стратегия',
			'genres.genres.superhero' => 'Супергерои',
			'genres.genres.supernatural' => 'Сверхъестественное',
			'genres.genres.survival' => 'Выживание',
			'genres.genres.talk_show' => 'Ток-шоу',
			'genres.genres.thriller' => 'Триллер',
			'genres.genres.time_travel' => 'Путешествия во времени',
			'genres.genres.tv_movie' => 'ТВ-фильм',
			'genres.genres.urban_fantasy' => 'Городское фэнтези',
			'genres.genres.utilities_software' => 'Утилиты',
			'genres.genres.vampire' => 'Вампиры',
			'genres.genres.visual_novel' => 'Визуальная новелла',
			'genres.genres.war' => 'Военное',
			'genres.genres.web_comic' => 'Веб-комикс',
			'genres.genres.webtoon' => 'Вебтун',
			'genres.genres.western' => 'Вестерн',
			'genres.genres.work_life' => 'Работа',
			'genres.genres.zombies' => 'Зомби',
			'goalCycles.metric' => 'Что учитывать для цели',
			'goalCycles.current' => 'Тайтлы со статусом «Завершено»',
			'goalCycles.unique' => 'Уникальные тайтлы за год',
			'goalCycles.all' => 'Все завершения, включая повторы',
			'goalCycles.dated' => 'Учитываются только известные даты завершения за выбранный год. Годы выпуска необязательны.',
			'goalCycles.unsupported' => 'Обновите сервер, чтобы учитывать повторы в целях.',
			'goalCycles.previewFailed' => 'Не удалось рассчитать прогресс. Изменения не сохранены.',
			'goalCycles.credit' => ({required num year, required num count}) => 'Начальный прогресс за ${year} год — ${count}. Создать цель?',
			'goalCycles.compare' => ({required num previous, required num year, required num count}) => 'Сейчас зачтено ${previous}. По новым правилам за ${year} год будет зачтено ${count}. Сохранить изменения?',
			'goals.completedBadge' => 'Выполнено',
			'goals.confirmDeleteBtn' => 'Удалить',
			'goals.createGoal' => 'Новая цель',
			'goals.deleteConfirm' => ({required String title}) => 'Удалить цель «${title}»?',
			'goals.deleteGoal' => 'Удалить цель',
			'goals.deleted' => 'Цель удалена',
			'goals.empty' => 'На этот год целей пока нет — создайте первую!',
			'goals.finishHint' => 'Завершайте тайтлы — прогресс обновится сам',
			'goals.loadFailed' => 'Не удалось загрузить цели',
			'goals.modal.categoryAll' => 'Всё подряд',
			'goals.modal.categoryField' => 'Категория',
			'goals.modal.create' => 'Создать цель',
			'goals.modal.createFailed' => 'Не удалось создать цель',
			'goals.modal.createTitle' => 'Новая цель',
			'goals.modal.customTab' => 'Своя цель',
			'goals.modal.descriptionField' => 'Описание (необязательно)',
			'goals.modal.iconField' => 'Иконка',
			'goals.modal.targetField' => 'Целевое число',
			'goals.modal.templateAnime' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Посмотреть ${n} аниме', many: 'Посмотреть ${n} аниме', one: 'Посмотреть ${n} аниме', other: 'Посмотреть ${n} аниме', zero: 'Посмотреть ${n} аниме', ), 
			'goals.modal.templateBooks' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Прочитать ${n} книги', many: 'Прочитать ${n} книг', one: 'Прочитать ${n} книгу', other: 'Прочитать ${n} книги', zero: 'Прочитать ${n} книг', ), 
			'goals.modal.templateGames' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Пройти ${n} игры', many: 'Пройти ${n} игр', one: 'Пройти ${n} игру', other: 'Пройти ${n} игры', zero: 'Пройти ${n} игр', ), 
			'goals.modal.templateRetro' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Ретро-марафон: ${n} фильма до 2000 года', many: 'Ретро-марафон: ${n} фильмов до 2000 года', one: 'Ретро-марафон: ${n} фильм до 2000 года', other: 'Ретро-марафон: ${n} фильма до 2000 года', zero: 'Ретро-марафон: ${n} фильмов до 2000 года', ), 
			'goals.modal.templatesTab' => 'Быстрые шаблоны',
			'goals.modal.titleField' => 'Название',
			'goals.modal.yearField' => 'Год',
			'goals.noMatches' => 'Пока ни одного тайтла в зачёте',
			'goals.overallProgress' => 'Общий прогресс',
			'goals.stepsSummary' => ({required num current, required num target, required num percent}) => 'Всего шагов: ${current} из ${target} (${percent}%)',
			'goals.summaryOf' => ({required num total, required num done}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(total, few: 'Выполнено ${done} из ${total} целей', many: 'Выполнено ${done} из ${total} целей', one: 'Выполнено ${done} из ${total} цели', other: 'Выполнено ${done} из ${total} целей', zero: 'Выполнено ${done} из ${total} целей', ), 
			'goals.yearLabel' => 'Год',
			'goalsFlow.chooseYear' => 'Выбрать год',
			'goalsFlow.invalidYear' => 'Укажите год от 1900 до 2200.',
			'goalsFlow.invalidTarget' => 'Укажите целевое число от 1 до 100 000.',
			'goalsFlow.edit' => 'Изменить цель',
			'goalsFlow.failed' => 'Не удалось сохранить изменения.',
			'goalsFlow.unsupported' => 'Сервер не поддерживает изменение целей. Обновите сервер и повторите попытку.',
			'goalsFlow.missing' => 'Цель не найдена. Обновите список целей.',
			'goalsFlow.from' => 'Год выхода от',
			'goalsFlow.to' => 'Год выхода до',
			'goalsFlow.conditions' => 'Год цели определяет, когда завершён тайтл. Годы выхода можно не указывать.',
			'goalsFlow.extra' => 'Остальные условия отбора сохранятся.',
			'goalsFlow.range' => 'Укажите годы выхода от 1 до 9999 в порядке возрастания.',
			'gridFlow.emptyLibrary' => 'В библиотеке пока нет тайтлов',
			'gridFlow.findTitle' => 'Найти тайтл',
			'gridFlow.importTitles' => 'Импортировать',
			'gridFlow.clearFilters' => 'Сбросить фильтры',
			'gridFlow.chapterPaceUnknown' => 'Время на главу неизвестно',
			'gridFlow.unknownCount' => ({required int count}) => 'Без оценки времени на главу — ${count}',
			'grouping.all' => 'Все',
			'grouping.byFranchise' => 'По франшизе',
			'grouping.byStatus' => 'По статусу',
			'grouping.label' => 'Группировка',
			'grouping.noFranchise' => 'Без франшизы',
			'header.addButton' => 'Добавить',
			'header.description' => 'Личный трекер игр, фильмов, книг и сериалов',
			'header.exit' => 'Выход / Управление работой',
			'header.language' => 'Язык интерфейса',
			'header.offlineBadgeText' => 'Офлайн',
			'header.offlineBadgeTooltip' => 'Включён офлайн-режим: внешние сети заблокированы, поиск идёт только по локальным базам',
			'header.searchButton' => 'Поиск тайтлов',
			'header.searchTooltip' => 'Поиск тайтлов — Ctrl+K',
			'header.updatingData' => 'Обновление данных...',
			'holdToDelete.deleting' => 'Удаление…',
			'holdToDelete.hint' => 'Удерживайте 1 сек',
			'home.allCategories' => 'Все категории',
			'home.categories' => 'Категории',
			'home.groupByStatus' => 'По статусу',
			'home.groupByType' => 'По типу медиа',
			'home.groupNone' => 'Без группировки',
			'home.grouping' => 'Группировка',
			'home.showAllRows' => 'Показать все (сейчас до 6 рядов)',
			'home.limitToSixRows' => 'Ограничить до 6 рядов',
			'home.randomEmpty' => 'Нет тайтлов для выбора — измените фильтры',
			'home.randomPick' => 'Случайный тайтл',
			'home.randomPickToast' => ({required String title}) => 'Выбор пал на: ${title} 🎲',
			'home.resetFilters' => 'Сбросить фильтры',
			'home.searchPlaceholder' => 'Поиск на главной...',
			'iconFlow.desktopIconTitle' => 'Иконка окна на компьютере',
			'iconFlow.desktopIconDescription' => 'Выберите иконку окна Tsundoku для Windows и Linux. Значок приложения на Android останется прежним.',
			'importModal.addToList' => 'Добавить импортированные тайтлы в список',
			'importModal.anilistFileTab' => 'Загрузить JSON-файл',
			'importModal.anilistProfileTab' => 'По никнейму профиля',
			'importModal.anilistUsername' => 'Никнейм AniList',
			'importModal.anilistUsernameError' => 'Введите никнейм пользователя AniList.',
			'importModal.anilistUsernamePlaceholder' => 'Например, Mai-kun',
			'importModal.animeLibSub' => 'Аниме',
			'importModal.anixartFavoritesCheckbox' => 'Создать кастомный список «Избранное» для избранных тайтлов',
			'importModal.anixartUnwatchingStatusLabel' => 'Статус для тайтлов с пометкой "Не смотрю" (только в Избранном)',
			'importModal.bookmarkletButton' => 'Кнопка-букмарклет для браузера',
			'importModal.bookmarkletButtonText' => '📥 Tsundoku Импорт (перетащите в закладки)',
			'importModal.bookmarkletDragAlert' => '📌 Перетащите эту кнопку мышкой на панель закладок браузера (Ctrl+Shift+B)!\n\nИли нажмите «Скопировать ссылку букмарклета» справа и создайте закладку вручную.',
			'importModal.bookmarkletDragHint' => '← зажмите и потяните на панель закладок',
			'importModal.bookmarkletDragTooltip' => 'Зажмите и перетащите на панель закладок браузера (Ctrl+Shift+B)',
			'importModal.bookmarkletInstruction' => 'Перетащите эту кнопку на панель закладок вашего браузера',
			'importModal.bookmarkletInstructionSuffix' => '. Затем откройте любую страницу MangaLib, AnimeLib или RanobeLib и просто кликните по закладке!',
			'importModal.changeFile' => 'Сменить файл',
			'importModal.checkProfile' => 'Проверить',
			'importModal.chooseListError' => 'Выберите список.',
			'importModal.clipboardEmpty' => 'Буфер обмена пуст. Сначала скопируйте скрипт, выполните его в консоли любого Lib-сайта, а затем нажмите эту кнопку.',
			'importModal.clipboardNoJson' => 'В буфере обмена нет JSON данных закладок. Убедитесь, что скрипт в консоли завершил сбор.',
			'importModal.clipboardUnavailable' => 'Буфер обмена недоступен в вашем браузере. Выберите способ «Файл» и загрузите сохраненный tsundoku-sociallib.json.',
			'importModal.close' => 'Закрыть',
			'importModal.collectViaScript' => 'Собрать закладки через скрипт браузера (100% обход Cloudflare)',
			'importModal.completed' => 'Прочитано',
			'importModal.continueImport' => 'Продолжить импорт',
			'importModal.copyBookmarkletFailed' => 'Не удалось скопировать букмарклет в буфер обмена',
			'importModal.copyBookmarkletLink' => 'Скопировать ссылку букмарклета',
			'importModal.copyCollectorScript' => 'Скопировать скрипт сбора',
			'importModal.copyScriptFailed' => 'Не удалось скопировать скрипт в буфер обмена',
			'importModal.copyTemplate' => 'Скопировать пример JSON',
			'importModal.customFolderCountLabel' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} тайтла', many: '${count} тайтлов', one: '${count} тайтл', other: '${count} тайтла', zero: '${count} тайтлов', ), 
			'importModal.customFolderDefaultName' => 'Пользовательская папка',
			'importModal.customFolders' => 'Пользовательские папки',
			'importModal.customFoldersCreateListFor' => ({required String folder}) => 'Создать список «${folder}» в Tsundoku и добавить туда эти тайтлы',
			'importModal.customFoldersCreateLists' => 'Создать такие же списки в Tsundoku и добавить туда эти тайтлы',
			'importModal.customFoldersExplanation' => 'В импорте найдены тайтлы из пользовательских папок SocialLib. Выберите статус и настройки создания списков для каждой папки:',
			'importModal.customFoldersStatusLabel' => 'Статус в медиатеке',
			'importModal.customFoldersTitle' => 'Настройка пользовательских списков',
			'importModal.customTitle' => 'Свой файл',
			'importModal.defaultList' => ({required String provider}) => 'Импорт ${provider}',
			'importModal.description' => 'Перенесите прогресс, оценки и списки из популярных сервисов или своих файлов.',
			'importModal.downloadBookmarksDump' => '💾 Скачать копию закладок (.json)',
			'importModal.dropFile' => 'Перетащите файл сюда или нажмите для выбора',
			'importModal.dropped' => 'Брошено',
			'importModal.droppedRemoved' => 'Брошено / Удалено',
			'importModal.duplicatesWithTitles' => ({required String titles}) => 'Дубликаты: ${titles}',
			'importModal.existingList' => 'В существующий список',
			'importModal.failed' => 'Не удалось выполнить импорт.',
			'importModal.favorites' => 'Любимые',
			'importModal.fileJsonCsv' => 'Файл .json / .csv',
			'importModal.fileLabel' => 'Файл или профиль',
			'importModal.fileSelected' => 'Файл выбран',
			'importModal.formats' => ({required String formats}) => 'Поддерживаемые форматы: ${formats}',
			'importModal.helpAnilist' => 'Введите никнейм профиля AniList — списки загрузятся через публичный API.',
			'importModal.helpAnixart' => 'Экспортируйте закладки из мобильного приложения Anixart в формате CSV и загрузите файл сюда.',
			'importModal.helpCustom' => 'Импортируйте собственный JSON или CSV с колонками: title, type, status, score, progress, totalCount, author / studio / director, releaseYear.',
			'importModal.helpGoodreads' => 'Goodreads: My Books → Import and Export → Export Library.',
			'importModal.helpLetterboxd' => 'Letterboxd: Settings → Data → Export your data (diary.csv / watched.csv / ratings.csv).',
			'importModal.helpMal' => 'MyAnimeList: Profile → Anime List / Manga List → Export. Поддерживаются XML и JSON.',
			'importModal.helpMangalib' => 'Быстрый импорт закладок всей экосистемы SocialLib (MangaLib, AnimeLib, RanobeLib, SlashLib, HentaiLib)',
			'importModal.helpShikimori' => 'Shikimori: экспорт списка из профиля в XML или JSON.',
			'importModal.helpSteam' => 'Профиль и игры должны быть открыты. Steam Web API key можно получить здесь.',
			'importModal.hentaiLibSub' => '18+',
			'importModal.hideTemplate' => 'Скрыть пример шаблона',
			'importModal.import' => 'Импортировать',
			'importModal.importAnother' => 'Импортировать ещё',
			'importModal.imported' => 'Успешно импортировано',
			'importModal.importing' => 'Импорт…',
			'importModal.importingStatus' => 'Импортируем...',
			'importModal.instantCollector' => 'Мгновенный сборщик закладок',
			'importModal.instantCollectorDesc' => 'Обходит ограничения Cloudflare, моментально извлекая закладки со всех выбранных сайтов Lib с прогрессом, оценками и статусами.',
			'importModal.instantCollectorTitle' => 'Сбор закладок за 1 секунду прямо из браузера',
			'importModal.invalidFile' => 'Формат файла не поддерживается для этого источника.',
			'importModal.linkCopied' => 'Ссылка скопирована!',
			'importModal.listNameError' => 'Введите название нового списка.',
			'importModal.listsToImport' => 'Какие списки импортировать',
			'importModal.mangaLibSub' => 'Манга',
			'importModal.mangalibAuth.authFailed' => 'Не удалось открыть окно авторизации MangaLib',
			'importModal.mangalibAuth.browserTimingHint' => 'Если вы только что вошли на сайте, подождите 10–15 секунд или обновите вкладку в Zen Browser, чтобы браузер сохранил сессию на диск.',
			'importModal.mangalibAuth.checking' => 'Проверяем сохранённый токен…',
			'importModal.mangalibAuth.connected' => 'Аккаунт подключен',
			'importModal.mangalibAuth.connectedAs' => ({required String id}) => 'Профиль ${id}',
			'importModal.mangalibAuth.connectedToast' => 'MangaLib успешно подключен!',
			'importModal.mangalibAuth.connectedWithId' => ({required String id}) => 'Аккаунт подключен · ID: ${id}',
			'importModal.mangalibAuth.detectButton' => 'Подхватить сессию',
			'importModal.mangalibAuth.detectFailedToast' => 'Не удалось проверить браузерные профили',
			'importModal.mangalibAuth.detectFromBrowser' => 'Подхватить сессию из браузера',
			'importModal.mangalibAuth.detectHint' => 'Подхватим сессию из Zen Browser, Firefox или Chromium — токен остаётся на этом устройстве.',
			'importModal.mangalibAuth.detectNotFound' => 'Сессия не найдена. Войдите на сайте lib.social и повторите',
			'importModal.mangalibAuth.detectTitle' => 'Авторизация MangaLib (SocialLib)',
			'importModal.mangalibAuth.disconnectedToast' => 'Аккаунт MangaLib отключён',
			'importModal.mangalibAuth.enterOtherId' => 'Ввести другой ID / ссылку',
			'importModal.mangalibAuth.importNow' => 'Импортировать закладки',
			'importModal.mangalibAuth.loginShort' => 'Войти',
			'importModal.mangalibAuth.logout' => 'Выйти',
			'importModal.mangalibAuth.manualTokenPlaceholder' => 'Bearer-токен SocialLib (eyJ…)',
			'importModal.mangalibAuth.manualTokenSave' => 'Сохранить токен',
			'importModal.mangalibAuth.manualTokenTitle' => 'Ввести токен вручную',
			'importModal.mangalibAuth.oneClickHint' => 'Токен уже сохранён — закладки скачиваются напрямую с API SocialLib без браузера и Cloudflare.',
			'importModal.mangalibAuth.openLoginPage' => 'Войти на lib.social',
			'importModal.mangalibAuth.profileInputLabel' => 'ID пользователя или ссылка на профиль MangaLib',
			'importModal.mangalibAuth.profileInputPlaceholder' => 'Напр. 123456 или https://mangalib.me/ru/users/123456',
			'importModal.mangalibAuth.reconnect' => 'Сменить аккаунт',
			'importModal.mangalibAuth.refreshSession' => 'Обновить сессию',
			'importModal.mangalibAuth.saveFailed' => 'Не удалось сохранить токен MangaLib',
			'importModal.mangalibAuth.sessionActive' => 'Сессия SocialLib активна',
			'importModal.mangalibAuth.sessionReadyHint' => 'Токен подключён. Выберите нужные сайты и папки ниже и нажмите «Начать импорт».',
			'importModal.mangalibAuth.userIdRequired' => 'Укажите User ID или ссылку на профиль SocialLib.',
			'importModal.newList' => 'Создать новый список',
			'importModal.newListName' => 'Название нового списка',
			'importModal.jsonFile' => 'Файл JSON',
			'importModal.openJobs' => 'Открыть задачи',
			'importModal.onHoldWaiting' => 'Отложено / Жду',
			'importModal.oneClickNoF12' => '1 клик без F12',
			'importModal.openList' => 'Перейти в список',
			'importModal.options' => '3. Настройки импорта',
			'importModal.optionsTitle' => 'Опции импорта',
			'importModal.pasteAndImport' => 'Вставить из буфера и импортировать',
			'importModal.pasteBookmarks' => 'Вставить JSON с закладками',
			'importModal.pasteBookmarksHint' => 'Вставьте содержимое файла с закладками SocialLib',
			'importModal.planned' => 'В планах',
			'importModal.profileValid' => 'Формат SteamID64 или профиля корректен.',
			'importModal.ranobeLibSub' => 'Ранобэ / Книги',
			'importModal.reading' => 'Читаю',
			'importModal.readingWatching' => 'Читаю / Смотрю',
			'importModal.recommended' => 'Рекомендуется',
			'importModal.saveSteamKey' => 'Сохранить ключ в настройках',
			'importModal.scriptCopied' => 'Скрипт скопирован!',
			'importModal.selectFileError' => 'Выберите файл для импорта.',
			'importModal.selectList' => 'Выберите список…',
			'importModal.selectedOf' => ({required num selected, required num total}) => 'Выбрано: ${selected} из ${total}',
			'importModal.showTemplate' => 'Показать пример шаблона',
			'importModal.skipDuplicates' => 'Пропускать уже существующие тайтлы',
			'importModal.skipped' => 'Пропущено дубликатов',
			'importModal.clarificationCard' => 'Требуют уточнения',
			'importModal.openCard' => 'Открыть карточку',
			'importModal.openClarify' => 'В «Уточнить»',
			'importModal.emptyCategoryList' => 'Нет тайтлов в этой категории.',
			'importModal.alreadyInLibraryPercent' => ({required String title, required num percent}) => 'уже в библиотеке как «${title}» (${percent}%)',
			'importModal.alreadyInLibrarySimple' => ({required String title}) => 'уже в библиотеке как «${title}»',
			'importModal.similarToPercent' => ({required String title, required num percent}) => 'похож на «${title}» (${percent}%)',
			'importModal.badgeImported' => 'Импортирован',
			'importModal.badgeSkipped' => 'Пропущен',
			'importModal.badgeMerged' => 'Объединён',
			'importModal.badgeClarification' => 'На уточнении',
			'importModal.skippedDuplicatesWithCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: 'Пропущено ${count} дубликата', many: 'Пропущено ${count} дубликатов', one: 'Пропущен ${count} дубликат', other: 'Пропущено ${count} дубликата', zero: 'Пропущено дубликатов: ${count}', ), 
			'importModal.slashLibSub' => 'Слэш',
			'importModal.socialLibLoading' => 'Загрузка закладок SocialLib...',
			'importModal.socialLibSites' => 'Сайты экосистемы SocialLib',
			'importModal.source' => 'Выберите источник',
			'importModal.sourceTitle' => 'Выбор источника',
			'importModal.start' => 'Начать импорт',
			'importModal.statusCompleted' => 'Просмотрено',
			'importModal.statusDropped' => 'Брошено',
			'importModal.statusInProgress' => 'В процессе',
			'importModal.statusOnHold' => 'На паузе',
			'importModal.statusPlanned' => 'В планах',
			'importModal.statusSkip' => 'Пропустить',
			'importModal.steamAchievementsNeedKey' => 'Для синхронизации достижений нужен Steam Web API key',
			'importModal.steamApiKey' => 'Steam Web API key (необязательно, если настроен на сервере)',
			'importModal.steamApiKeyLinkLabel' => 'Получить API-ключ Steam: steamcommunity.com/dev/apikey',
			'importModal.steamFileTab' => 'JSON-файл',
			'importModal.steamKeyConfigured' => '✓ API-ключ настроен на сервере',
			'importModal.steamProfile' => 'SteamID64 или ссылка на публичный профиль',
			'importModal.steamProfilePlaceholder' => 'https://steamcommunity.com/id/... или 76561198...',
			'importModal.linkedAccountId' => ({required String id}) => 'ID: ${id}',
			'importModal.steamProfileTab' => 'Публичный профиль',
			'importModal.steamRequired' => 'Введите SteamID64 или ссылку на профиль.',
			'importModal.steamSkipShortSessions' => 'Пропускать игры с временем менее 2 часов',
			'importModal.steamSyncAchievements' => 'Подтянуть выбитые достижения из Steam профиля',
			'importModal.step1Text' => 'Откройте страницу своего профиля или закладок на любом сайте Lib',
			'importModal.step2TextMid' => ', вставьте скрипт и нажмите',
			'importModal.step2TextPost' => '). Букмарклет моментально выгрузит закладки.',
			'importModal.step2TextPre' => 'Нажмите на закладку в браузере (или откройте консоль',
			'importModal.step3TextBtn' => '«Вставить из буфера и импортировать»',
			'importModal.step3TextPost' => 'ниже.',
			'importModal.step3TextPre' => 'Если прямое сохранение заблокировано браузером — данные уже скопированы в буфер обмена: просто нажмите',
			'importModal.subtitleAnilist' => 'Профиль пользователя',
			'importModal.subtitleAnixart' => 'Экспорт аниме в CSV',
			'importModal.subtitleCustom' => 'Универсальный JSON / CSV',
			'importModal.subtitleMangalib' => 'MangaLib / AnimeLib / RanobeLib',
			'importModal.subtitleSteam' => 'Игры / Профиль',
			'importModal.success' => 'Импорт завершён',
			'importModal.supportsMangaLibFiles' => 'Поддерживаются файлы tsundoku-sociallib.json',
			'importModal.templateCopied' => 'Пример скопирован',
			'importModal.templateCopyFailed' => 'Не удалось скопировать пример.',
			'importModal.templateCsvLabel' => 'CSV-заголовки',
			'importModal.templateJsonLabel' => 'Пример JSON',
			'importModal.title' => 'Импорт медиатеки',
			'importModal.total' => 'Всего найдено',
			'importModal.preview.title' => 'Предпросмотр импорта',
			'importModal.preview.subtitle' => 'Проверьте список и выберите тайтлы для переноса в медиатеку',
			'importModal.preview.foundLabel' => ({required num count}) => 'Найдено: ${count}',
			'importModal.preview.selectedLabel' => ({required num count}) => 'Выбрано к импорту: ${count}',
			'importModal.preview.existingLabel' => ({required num count}) => 'Уже в медиатеке: ${count}',
			'importModal.preview.allChip' => ({required num count}) => 'Все (${count})',
			'importModal.preview.allSitesChip' => 'Все сайты',
			'importModal.preview.searchPlaceholder' => 'Поиск по названию, оригиналу или автору…',
			'importModal.preview.selectAllVisible' => 'Выбрать все видимые',
			'importModal.preview.deselectAllVisible' => 'Снять выбор с видимых',
			'importModal.preview.uncheckExisting' => 'Снять галочки с уже существующих в медиатеке',
			'importModal.preview.alreadyInLibrary' => 'Уже в медиатеке',
			'importModal.preview.alreadyInLibraryNamed' => ({required String title}) => 'Уже в библиотеке: «${title}»',
			'importModal.preview.newFilterChip' => ({required num count}) => 'Новые (${count})',
			'importModal.preview.existingFilterChip' => ({required num count}) => 'Уже в библиотеке (${count})',
			'importModal.preview.clarifyFilterChip' => ({required num count}) => 'Требуют уточнения (${count})',
			'importModal.preview.probableDuplicateBadge' => 'Возможный дубликат',
			'importModal.preview.importSideLabel' => 'Импорт:',
			'importModal.preview.librarySideLabel' => 'В библиотеке:',
			'importModal.preview.actionMerge' => 'Объединить',
			'importModal.preview.actionClarify' => 'В «Уточнить»',
			'importModal.preview.actionCreateNew' => 'Добавить отдельно',
			'importModal.preview.actionSkip' => 'Пропустить',
			'importModal.preview.matchPercentBadge' => ({required num percent}) => '${percent}% совпадение',
			'importModal.preview.ratingLabel' => ({required num score}) => 'Оценка: ${score}',
			'importModal.preview.emptyFilter' => 'По текущим фильтрам тайтлов не найдено',
			'importModal.preview.cancel' => 'Отмена',
			'importModal.preview.commitButton' => ({required num count}) => 'Импортировать выбранные (${count})',
			'importModal.preview.committing' => 'Импортируем...',
			'importModal.preview.presetAll' => 'Выбрать всё',
			'importModal.preview.presetNone' => 'Ничего',
			'importModal.preview.presetOnlyCompletedGame' => 'Только пройденное',
			'importModal.preview.presetOnlyCompletedVideo' => 'Только просмотренное',
			'importModal.preview.presetOnlyCompletedReading' => 'Только прочитанное',
			'importModal.preview.presetOnlyCompletedMixed' => 'Только завершённое',
			'importModal.preview.hintOnlyCompletedGame' => 'По умолчанию отмечено «Пройдено». Остальное добавьте вручную.',
			'importModal.preview.hintOnlyCompletedVideo' => 'По умолчанию отмечено «Просмотрено». Остальное добавьте вручную.',
			'importModal.preview.hintOnlyCompletedReading' => 'По умолчанию отмечено «Прочитано». Остальное добавьте вручную.',
			'importModal.preview.hintOnlyCompletedMixed' => 'По умолчанию отмечены завершённые тайтлы. Остальное добавьте вручную.',
			'importModal.preview.statuses.game.inProgress' => 'Играю',
			'importModal.preview.statuses.game.completed' => 'Пройдено',
			'importModal.preview.statuses.game.planned' => 'В планах',
			'importModal.preview.statuses.game.onHold' => 'Отложено',
			'importModal.preview.statuses.game.dropped' => 'Брошено',
			'importModal.preview.statuses.video.inProgress' => 'Смотрю',
			'importModal.preview.statuses.video.completed' => 'Просмотрено',
			'importModal.preview.statuses.video.planned' => 'В планах',
			'importModal.preview.statuses.video.onHold' => 'Отложено',
			'importModal.preview.statuses.video.dropped' => 'Брошено',
			'importModal.preview.statuses.reading.inProgress' => 'Читаю',
			'importModal.preview.statuses.reading.completed' => 'Прочитано',
			'importModal.preview.statuses.reading.planned' => 'В планах',
			'importModal.preview.statuses.reading.onHold' => 'Отложено',
			'importModal.preview.statuses.reading.dropped' => 'Брошено',
			'importModal.preview.statuses.mixed.inProgress' => 'Читаю / Смотрю',
			'importModal.preview.statuses.mixed.completed' => 'Завершено',
			'importModal.preview.statuses.mixed.planned' => 'В планах',
			'importModal.preview.statuses.mixed.onHold' => 'Отложено',
			'importModal.preview.statuses.mixed.dropped' => 'Брошено',
			'importModal.preview.unnamedList' => 'Список',
			'importModal.preview.hoursShort' => ({required String hours}) => '${hours} ч.',
			'importModal.preview.notStarted' => 'Не начато',
			'importModal.preview.chapterPrefix' => 'Гл.',
			'importModal.preview.episodePrefix' => 'Эп.',
			'importModal.preview.progressOfTotal' => ({required String unit, required int count, required int total}) => '${unit} ${count} из ${total}',
			'importModal.preview.visibleSelectionSummary' => ({required int visible, required int selected}) => '${visible} в списке · ${selected} выбрано',
			'importModal.preview.statusFilter' => ({required String status}) => 'Статус: ${status}',
			'importModal.preview.siteFilter' => ({required String site}) => 'Сайт: ${site}',
			'importModal.preview.sortDefault' => 'По умолчанию',
			'importModal.preview.sortTitle' => 'По названию А–Я',
			'importModal.preview.sortSite' => 'По сайту',
			'importModal.preview.nothingFound' => 'Ничего не найдено.',
			'importModal.preview.clearFilters' => 'Сбросить фильтры',
			'importModal.preview.importInstructions' => 'Выберите, что перенести в медиатеку. Статусы можно поменять до импорта.',
			'importModal.preview.foundCaption' => 'Найдено',
			'importModal.preview.selectedCaption' => 'Выбрано',
			'importModal.preview.searchTitleOrOriginal' => 'Поиск по названию или оригиналу',
			'importModal.preview.allSitesCount' => ({required int count}) => 'Все сайты (${count})',
			'importModal.preview.filterAll' => 'Все',
			'importModal.preview.filterOnlyNew' => 'Только новые',
			'importModal.preview.filterNeedsReview' => 'Требует уточнения',
			'importModal.preview.removedWarning' => ({required String status}) => '⚠ Удалённые будут добавлены как «${status}»',
			'importModal.preview.importingCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: 'Импортируем… ${count} тайтл', few: 'Импортируем… ${count} тайтла', many: 'Импортируем… ${count} тайтлов', other: 'Импортируем… ${count} тайтлов', ), 
			'importModal.preview.nothingSelected' => 'Ничего не выбрано',
			'importModal.preview.willImportCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: 'Будет добавлен ${count} тайтл', few: 'Будет добавлено ${count} тайтла', many: 'Будет добавлено ${count} тайтлов', other: 'Будет добавлено ${count} тайтлов', ), 
			'importModal.preview.selectGroupsOrTitles' => 'Отметьте группы слева или тайтлы справа',
			'importModal.preview.importCountButton' => ({required int count}) => 'Импортировать (${count})',
			'importModal.preview.quickActions' => 'Быстрые действия',
			'importModal.preview.chapterUnit' => 'гл.',
			'importModal.preview.episodeUnit' => 'эп.',
			'importsFlow.letterboxdWarning' => 'По умолчанию все выбранные фильмы будут отмечены как просмотренные. Поддерживаются выгрузки дневника, просмотров и оценок. Список «Буду смотреть» не поддерживается.',
			'importsFlow.letterboxdWatchlist' => 'Похоже, это список «Буду смотреть». Выберите diary.csv, watched.csv или ratings.csv.',
			'importsFlow.steamFile' => 'Выберите JSON из Steam GetOwnedGames. В массиве response.games или games укажите для каждой игры appid и name. Время в минутах можно передать в playtime_forever. Для подготовленного CSV выберите «Свой файл» и добавьте столбцы title и type со значением game в type.',
			'importsFlow.fileFormat' => 'Выберите формат файла',
			'importsFlow.emptyFile' => 'Названия не найдены. Проверьте формат выгрузки и выберите другой файл.',
			'importsFlow.summary' => ({required int total, required int accepted, required int rejected}) => 'В файле ${total} · Принято ${accepted} · Отклонено ${rejected}',
			'importsFlow.report' => 'Проверка файла',
			'importsFlow.csv' => ({required int position, required String reason}) => 'Запись CSV ${position} · ${reason}',
			'importsFlow.json' => ({required int position, required String reason}) => 'Индекс JSON ${position} · ${reason}',
			'importsFlow.csvHint' => 'Первая запись после заголовка имеет номер 1. Пустые строки не учитываются.',
			'importsFlow.jsonHint' => 'Первый элемент массива имеет индекс 0.',
			'importsFlow.missingTitle' => 'Нет названия',
			'importsFlow.unknownType' => 'Тип медиа не указан или неизвестен',
			'importsFlow.invalidRecord' => 'Ожидается объект JSON',
			'importsFlow.invalidRow' => 'Некорректная запись',
			'importsFlow.limited' => ({required int count}) => 'Показаны первые ${count} отклонённых записей.',
			'importsFlow.retry' => 'Выбрать исправленный файл',
			'importsFlow.review' => 'Проверить принятые записи',
			'jobsFlow.removed' => 'Убрано из группы',
			'jobsFlow.restore' => 'Вернуть',
			'jobsFlow.additions' => 'Добавятся',
			'jobsFlow.existing' => 'Уже в группе',
			'jobsFlow.sending' => 'Запрашиваем отмену…',
			'jobsFlow.requested' => 'Отмена запрошена. Ждём результата.',
			'jobsFlow.noResponse' => 'Нет ответа на запрос отмены.',
			'jobsFlow.jobGone' => 'Сервер не нашёл задачу для отмены.',
			'jobsFlow.denied' => 'Нет прав для отмены этой задачи.',
			'jobsFlow.rejected' => ({required int status}) => 'Не удалось подтвердить отмену (HTTP ${status}).',
			'jobsFlow.unverified' => 'Ждём обновления статуса задачи.',
			'jobsFlow.retry' => 'Повторить отмену',
			'library.collectionLabel' => 'Медиатека',
			'library.emptyHint' => 'Попробуйте изменить фильтры или добавьте первый тайтл.',
			'library.emptyTitle' => 'Ничего не найдено',
			'library.filtersLabel' => 'Фильтры библиотеки',
			'library.searchPlaceholder' => 'Поиск по библиотеке',
			'library.resultCount' => ({required num count}) => 'Всего: ${count}',
			'library.resultCountWithShown' => ({required num total, required num shown}) => 'Всего: ${total} (показано ${shown})',
			'mediaDetailUi.languageNames.en' => 'English',
			'mediaDetailUi.languageNames.ja' => 'Japanese',
			'mediaDetailUi.languageNames.ko' => 'Korean',
			'mediaDetailUi.languageNames.zh' => 'Chinese',
			'mediaDetailUi.languageNames.ru' => 'Russian',
			'mediaDetailUi.languageNames.fr' => 'French',
			'mediaDetailUi.languageNames.es' => 'Spanish',
			'mediaDetailUi.languageNames.de' => 'German',
			'mediaDetailUi.languageNames.it' => 'Italian',
			'mediaDetailUi.languageNames.pt' => 'Portuguese',
			'mediaDetailUi.countryNames.US' => 'США',
			'mediaDetailUi.countryNames.JP' => 'Япония',
			'mediaDetailUi.countryNames.KR' => 'Южная Корея',
			'mediaDetailUi.countryNames.CN' => 'Китай',
			'mediaDetailUi.countryNames.RU' => 'Россия',
			'mediaDetailUi.countryNames.FR' => 'Франция',
			'mediaDetailUi.countryNames.ES' => 'Испания',
			'mediaDetailUi.countryNames.DE' => 'Германия',
			'mediaDetailUi.countryNames.IT' => 'Италия',
			'mediaDetailUi.countryNames.PT' => 'Португалия',
			'mediaDetailUi.countryNames.GB' => 'Великобритания',
			'mediaDetailUi.countryNames.CA' => 'Канада',
			'mediaDetailUi.sections' => 'Разделы',
			'mediaDetailUi.episodeNumber' => ({required int episode}) => 'E${episode}',
			'mediaDetailUi.seasonEpisodeNumber' => ({required int season, required int episode}) => 'S${season}E${episode}',
			'mediaDetailUi.aniListName' => 'AniList',
			'mediaDetailUi.linkedSourceIdExample' => '35160--slug',
			'mediaDetailUi.releaseYear' => ({required int year}) => '${year} год',
			'mediaDetailUi.publicationDate' => 'Дата публикации',
			'mediaDetailUi.tags' => 'Теги',
			'mediaDetailUi.gameComingSoon' => 'Скоро выйдет',
			'mediaDetailUi.gameEarlyAccess' => 'Ранний доступ',
			'mediaDetailUi.gameFullRelease' => 'Релиз',
			'mediaDetailUi.bookEdition.heading' => 'Об издании',
			'mediaDetailUi.bookEdition.publisher' => 'Издатель',
			'mediaDetailUi.bookEdition.totalPages' => 'Всего страниц',
			'mediaDetailUi.bookEdition.pageCount' => ({required int count}) => '${count} стр.',
			'mediaDetailUi.bookEdition.published' => 'Год публикации',
			'mediaDetailUi.bookEdition.language' => 'Язык',
			'mediaDetailUi.bookEdition.defaultFormat' => 'Электронная книга',
			'mediaDetailUi.bookEdition.copyIsbn' => 'Копировать ISBN',
			'mediaDetailUi.bookEdition.isbnCopied' => 'ISBN скопирован',
			'mediaDetailUi.bookEdition.copied' => 'Скопировано',
			'mediaDetailUi.bookEdition.copy' => 'Копировать',
			'mediaDetailUi.movieStatus.heading' => 'Хронометраж и статус',
			'mediaDetailUi.movieStatus.minutes' => ({required int minutes}) => '${minutes} мин.',
			'mediaDetailUi.movieStatus.approximateRuntime' => ({required int hours, required int minutes}) => '~${hours} ч. ${minutes} мин.',
			'mediaDetailUi.movieStatus.quickChange' => 'Быстрая смена статуса',
			'mediaDetailUi.movieStatus.watchedOn' => 'Где смотрено:',
			'mediaDetailUi.relations.chooseSource' => 'Выберите источник',
			'mediaDetailUi.relations.loadRelated' => 'Загрузить связанные',
			'mediaDetailUi.relations.loadRecommendations' => 'Получить рекомендации',
			'mediaDetailUi.relations.relatedSource' => 'Источник связанных',
			'mediaDetailUi.relations.sourceValue' => ({required String name}) => 'Источник: ${name}',
			'mediaDetailUi.relations.retry' => 'Попробовать снова',
			'mediaDetailUi.relations.empty' => 'Связанные произведения не найдены.',
			'mediaDetailUi.relations.offline' => 'Для загрузки связанных произведений выйдите из автономного режима.',
			'mediaDetailUi.relations.unavailable' => 'Среди включённых источников нет связанных произведений для этого тайтла.',
			'mediaDetailUi.relink.hint' => 'Найдите тот же тайтл в другом провайдере и привяжите его к этой записи.',
			'mediaDetailUi.relink.titlePlaceholder' => 'Название тайтла…',
			'mediaDetailUi.relink.searchProvider' => 'Искать в сервисе',
			'mediaDetailUi.relink.currentSource' => 'Текущий источник',
			'mediaDetailUi.relink.tooShort' => 'Введите хотя бы 2 символа.',
			'mediaDetailUi.relink.empty' => 'Ничего не найдено. Попробуйте другое название.',
			'mediaDetailUi.relink.link' => 'Привязать',
			'mediaDetailUi.fillMissing.cover' => 'Обложка',
			'mediaDetailUi.fillMissing.found' => 'найдено',
			'mediaDetailUi.fillMissing.release' => 'Дата выхода',
			'mediaDetailUi.fillMissing.end' => 'Дата окончания',
			'mediaDetailUi.fillMissing.duration' => 'Хронометраж',
			'mediaDetailUi.fillMissing.minutes' => ({required int minutes}) => '${minutes} мин.',
			'mediaDetailUi.fillMissing.pageCount' => 'Количество страниц',
			'mediaDetailUi.fillMissing.pages' => ({required int count}) => '${count} стр.',
			'mediaDetailUi.fillMissing.chapterCount' => 'Количество глав',
			'mediaDetailUi.fillMissing.chapters' => ({required int count}) => '${count} гл.',
			'mediaDetailUi.fillMissing.cast' => 'Актёры',
			_ => null,
		} ?? switch (path) {
			'mediaDetailUi.fillMissing.preview' => 'Предпросмотр данных',
			'mediaDetailUi.fillMissing.checking' => 'Проверка источника...',
			'mediaDetailUi.fillMissing.allFilled' => '✓ Все основные поля тайтла уже заполнены.',
			'mediaDetailUi.fillMissing.noSourceData' => 'нет данных в источнике',
			'mediaDetailUi.fillMissing.willFill' => 'будет заполнено',
			'mediaDetailUi.creator.averageScore' => ({required String score}) => 'Средняя оценка: ${score}',
			'mediaDetailUi.creator.searchOtherWorks' => 'Искать другие работы в базе',
			'mediaDetailUi.creator.inLibrary' => 'В вашей коллекции:',
			'mediaDetailUi.creator.completed' => 'Завершено:',
			'mediaDetailUi.voice' => 'сэйю',
			'navigation.anime' => 'Аниме',
			'navigation.appName' => 'Tsundoku',
			'navigation.book' => 'Книги',
			'navigation.brand' => 'Медиа-трекер',
			'navigation.calendar' => 'Календарь',
			'navigation.create' => 'Добавить медиа',
			'navigation.game' => 'Игры',
			'navigation.goals' => 'Цели',
			'navigation.history' => 'История',
			'navigation.home' => 'Главная',
			'navigation.lists' => 'Списки',
			'navigation.mainLabel' => 'Основная навигация',
			'navigation.manga' => 'Манга',
			'navigation.movie' => 'Фильмы',
			'navigation.seasons' => 'Сезоны',
			'navigation.settings' => 'Настройки',
			'navigation.stats' => 'Статистика',
			'navigation.toolsLabel' => 'Инструменты',
			'navigation.tvshow' => 'Сериалы',
			'navigation.presetComics' => 'Комиксы',
			'navigation.presetLightNovels' => 'Ранобэ',
			'profileFlow.removeActive' => ({required String name}) => 'Удалить активное подключение «${name}»?',
			'profileFlow.chooseNext' => 'Текущий сеанс завершится. Затем можно выбрать другой сервер или ввести адрес.',
			'profileFlow.remoteClose' => 'Закрывается только клиент. Сервер продолжает работать.',
			'profileFlow.forbidden' => 'Нет доступа',
			'profileFlow.sourcesDenied' => 'Нет прав на чтение списка источников.',
			'progress.completedBadge' => 'Завершено',
			'progress.doneMinutes' => ({required String verb, required String minutes}) => '${verb} ${minutes} мин',
			'progress.durationH' => ({required num hours}) => '${hours} ч',
			'progress.durationHM' => ({required num hours, required num minutes}) => '${hours} ч ${minutes} мин',
			'progress.durationM' => ({required num minutes}) => '${minutes} мин',
			'progress.finishAt' => ({required String date, required num days}) => 'закончите ~${date} (${days} дн.)',
			'progress.finishedOn' => 'Дата окончания',
			'progress.manualInputTitle' => 'Нажмите для ручного ввода',
			'progress.minShort' => 'мин',
			'progress.minutesValue' => ({required num minutes}) => '${minutes} мин',
			'progress.paceLabel' => 'Темп',
			'progress.pacePerDay' => ({required String unit}) => '${unit}/день',
			'progress.playedVerb' => 'Наиграно',
			'progress.readVerb' => 'Прочитано',
			'progress.remainPlayVerb' => 'До финала',
			'progress.remainReadVerb' => 'Осталось читать',
			'progress.remainWatchVerb' => 'Осталось смотреть',
			'progress.remainingOf' => ({required num remaining, required num total}) => 'Осталось ${remaining} из ${total}',
			'progress.remainingTimeLabel' => 'Осталось',
			'progress.seasonEpisodesSummary' => ({required String season, required String count}) => '${season}: ${count}',
			'progress.seasonN' => ({required num n}) => 'Сезон ${n}',
			'progress.seasonProgressSummary' => ({required String season, required int current, required int total}) => '${season} · ${current}/${total}',
			'progress.startButton' => 'Начать',
			'progress.startChapters' => 'Начните с 1-й главы',
			'progress.startGeneric' => 'Отметьте первый шаг',
			'progress.startHours' => 'Запишите первые часы',
			'progress.startPages' => 'Начните с 1-й страницы',
			'progress.startSeries' => 'Начните с 1-й серии',
			'progress.totalDuration' => ({required String time}) => 'всего ${time}',
			'progress.totalTimeLabel' => 'Всего',
			'progress.unitAndTotalDuration' => ({required String noun, required String unitDuration, required String totalDuration}) => '${noun} ${unitDuration} · всего ${totalDuration}',
			'progress.unitDuration' => ({required String noun, required String minutes}) => '${noun} ${minutes}',
			'progress.unitNounChapter' => 'Глава',
			'progress.unitNounPage' => 'Страница',
			'progress.unitNounSeries' => 'Серия',
			'progress.unitShortCh' => 'гл.',
			'progress.unitShortEp' => 'эп.',
			'progress.unitShortH' => 'ч',
			'progress.unitShortPg' => 'стр.',
			'progress.unitsChapters' => 'Главы',
			'progress.unitsEpisodes' => 'Серии',
			'progress.unitsHours' => 'Часы',
			'progress.unitsPages' => 'Страницы',
			'progress.watchedVerb' => 'Просмотрено',
			'recoFlow.notLoaded' => 'Рекомендации ещё не запрашивались.',
			'recoFlow.load' => ({required Object source}) => 'Загрузить из ${source}',
			'recoFlow.refresh' => ({required Object source}) => 'Обновить из ${source}',
			'recoFlow.failed' => 'Не удалось загрузить рекомендации. Попробуйте ещё раз.',
			'recoFlow.offline' => 'Для загрузки рекомендаций выйдите из автономного режима.',
			'recoFlow.unavailable' => 'Среди включённых источников нет рекомендаций для этого произведения.',
			'recoFlow.sourcesFailed' => 'Не удалось проверить доступные источники.',
			'recoFlow.cannotOpen' => 'Не удалось открыть рекомендацию.',
			'searchAliases.title' => 'Быстрые алиасы поиска',
			'searchAliases.description' => ({required String backslash}) => 'Добавьте команду с / или ${backslash} в любом месте запроса. Алиасы категории и источника можно соединить дефисом. Удвойте косую черту в начале слова, чтобы искать её как текст.',
			'searchAliases.examples' => ({required String backslash}) => '${backslash}gm-steam Hollow    /an Frieren    ${backslash}steam Hollow    Hollow /game',
			'searchAliases.categories' => ({required int count}) => 'Категории (${count})',
			'searchAliases.sources' => ({required int count}) => 'Источники (${count})',
			'searchAliases.reset' => 'Сбросить',
			'searchAliases.resetHint' => 'Восстановить алиасы поиска по умолчанию',
			'searchAliases.autoExternalSearch' => 'Автоматический внешний поиск при отсутствии совпадений в библиотеке',
			'searchAliases.add' => ({required String target}) => 'Добавить алиас для ${target}',
			'searchAliases.remove' => ({required String alias}) => 'Удалить алиас ${alias}',
			'searchAliases.placeholder' => 'Алиас',
			'searchAliases.invalid' => 'Введите алиас без пробелов, дефисов и косых черт.',
			'searchAliases.duplicate' => 'Этот алиас уже используется.',
			'searchAliases.invalidConfig' => 'В файле настроек есть некорректные или повторяющиеся алиасы поиска.',
			'searchFlow.incomplete' => ({required String categories}) => 'Неполные результаты поиска — ${categories}',
			'searchFlow.retry' => 'Повторить только для этих категорий',
			'searchFlow.wait' => 'Поиск…',
			'searchModal.actions.addToLibrary' => 'Добавить',
			'searchModal.actions.addingToLibrary' => 'Добавление…',
			'searchModal.added' => 'Добавлено',
			'searchModal.allCategories' => 'Все',
			'searchModal.allSources' => 'Все / По приоритету',
			'searchModal.badgeIsbn' => 'ISBN',
			'searchModal.badgeLink' => 'Ссылка',
			'searchModal.categoriesLabel' => 'Категории поиска',
			'searchModal.close' => 'Закрыть',
			'searchModal.commandHint' => 'Команды поиска',
			'searchModal.commandSettings' => 'Настроить алиасы поиска',
			'searchModal.removeFilter' => ({required String name}) => 'Убрать фильтр «${name}»',
			'searchModal.quickSearchTitle' => 'Быстрый поиск',
			'searchModal.quickSearchExternal' => 'Поиск во внешних источниках',
			'searchModal.searchExternalFor' => ({required String query}) => 'Искать «${query}» во внешних источниках',
			'searchModal.settingsAndSections' => 'Настройки и разделы',
			'searchModal.settingsScope' => 'Только настройки',
			'searchModal.externalResults' => 'Внешние источники',
			'searchModal.inspectorOpen' => 'Enter — Открыть',
			'searchModal.inspectorDetails' => 'Enter — Подробнее',
			'searchModal.backToLocal' => 'Вернуться к поиску в медиатеке',
			'searchModal.createManually' => 'Добавить вручную',
			'searchModal.quickSearchRecent' => 'Недавняя активность',
			'searchModal.quickSearchShortcuts' => '↑↓ выбор · Enter открыть · Tab команда · Shift+Enter внешний поиск · Esc закрыть',
			'searchModal.quickSearchNoCommands' => 'Подходящих команд нет',
			'searchModal.quickSearchMatched' => ({required String title}) => 'Также известно как ${title}',
			'searchModal.quickSearchReading' => 'Читаю',
			'searchModal.quickSearchWatching' => 'Смотрю',
			'searchModal.quickSearchPlaying' => 'Играю',
			'searchModal.quickSearchParts' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: '${count} часть', few: '${count} части', many: '${count} частей', other: '${count} части', ), 
			'searchModal.offlineDatabaseName' => ({required String name}) => '💾 ${name} (Офлайн)',
			'searchModal.countUnits.anime' => 'эп.',
			'searchModal.countUnits.book' => 'стр.',
			'searchModal.countUnits.game' => 'ч.',
			'searchModal.countUnits.manga' => 'гл.',
			'searchModal.countUnits.movie' => 'мин.',
			'searchModal.countUnits.tvshow' => 'эп.',
			'searchModal.creatorFilter' => ({required String name}) => 'Фильтр по создателю: ${name}',
			'searchModal.directLinkError' => 'Не удалось найти тайтл по прямой ссылке.',
			'searchModal.duplicateBaseTitle' => 'совпадение базового названия',
			'searchModal.duplicateCancel' => 'Отмена',
			'searchModal.duplicateDescription' => 'Похоже, этот тайтл уже добавлен из другого источника. Что сделать?',
			'searchModal.duplicateExactName' => 'совпадение названия',
			'searchModal.duplicateMerge' => 'Дополнить существующую',
			'searchModal.duplicateSameSource' => 'тот же источник и запись',
			'searchModal.duplicateSeparate' => 'Создать отдельную запись',
			'searchModal.duplicateTitle' => 'Тайтл уже есть в библиотеке',
			'searchModal.emptyHint' => 'Попробуйте изменить запрос или выбрать другую категорию.',
			'searchModal.emptyQueryHint' => 'Минимум 2 символа — результаты подтянутся из внешних баз.',
			'searchModal.emptyQueryTitle' => 'Введите название для поиска…',
			'searchModal.emptyTitle' => 'Ничего не найдено',
			'searchModal.errorHint' => 'Проверьте соединение и попробуйте другой запрос.',
			'searchModal.eyebrow' => 'Внешние базы',
			'searchModal.foundViaDirectLink' => '✓ Найдено по прямой ссылке',
			'searchModal.goToTitle' => 'Перейти к тайтлу',
			'searchModal.inLibrary' => 'В библиотеке',
			'searchModal.inputLabel' => 'Поиск тайтла',
			'searchModal.mergeConflictToast' => 'Этот источник уже привязан к существующему тайтлу',
			'searchModal.mergeToast' => 'Источник привязан, данные дополнены',
			'searchModal.placeholder' => ({required String category}) => 'Поиск: ${category}…',
			'searchModal.preview' => 'Подробнее',
			'searchModal.refreshResultsTooltip' => 'Принудительно обновить (без кэша)',
			'searchModal.resetCreatorFilter' => 'Вернуться к обычному поиску',
			'searchModal.searching' => 'Идёт поиск…',
			'searchModal.showMoreCount' => ({required num count}) => 'Показать больше (${count})',
			'searchModal.sourceLabel' => 'Источник',
			'searchModal.title' => 'Поиск тайтлов',
			'searchModal.unknownAuthor' => 'Неизвестный автор',
			'searchModal.unsupportedLinkError' => 'Неподдерживаемый домен для прямого поиска по ссылке.',
			'selectFlow.select' => 'Выбрать тайтлы',
			'selectFlow.selected' => ({required int count}) => 'Выбрано — ${count}',
			'selectFlow.individual' => 'Выбирайте отдельные тайтлы. Выбор всех тайтлов и разделов учитывает фильтры и включает тайтлы за пределами предпросмотра. Группы недоступны. Скрытые фильтром тайтлы снимаются с выбора.',
			'selectFlow.group' => ({required String name}) => 'Группу нельзя выбрать — ${name}',
			'selectFlow.add' => 'Добавить в список',
			'selectFlow.choose' => 'Выберите обычный список',
			'selectFlow.empty' => 'Сначала создайте обычный список в разделе «Списки». Умные списки заполняются по правилам.',
			'selectFlow.confirmed' => ({required String name, required int count, required int total}) => 'Подтверждено в списке «${name}» — ${count} из ${total}',
			'selectFlow.unconfirmed' => ({required int count}) => 'Без подтверждения — ${count}',
			'selectFlow.pending' => ({required int count}) => 'Не отправлено — ${count}',
			'selectFlow.stop' => 'Остановить после этого тайтла',
			'selectFlow.stopping' => 'Завершаем текущий запрос…',
			'selectFlow.changed' => 'Выбор изменился. Закройте окно и проверьте выбранные тайтлы.',
			'selectFlow.matches' => 'Все по фильтру',
			'selectFlow.section' => ({required String name}) => 'Выбрать раздел — ${name}',
			'selectFlow.waiting' => 'Загружаем все совпадения…',
			'serverConnect.title' => 'Подключение к серверу Tsundoku',
			'serverConnect.subtitle' => 'Выберите сохранённый сервер или укажите его адрес.',
			'serverConnect.savedServers' => 'Сохранённые серверы',
			'serverConnect.refreshStatus' => 'Обновить статус',
			'serverConnect.editConnection' => 'Редактировать подключение',
			'serverConnect.newConnection' => 'Новое подключение',
			'serverConnect.cancel' => 'Отмена',
			'serverConnect.nameLabel' => 'Название (необязательно)',
			'serverConnect.nameExample' => 'Например: Домашний NAS',
			'serverConnect.urlLabel' => 'Адрес сервера (URL:порт)',
			'serverConnect.localUrlPlaceholder' => 'http://192.168.1.50:5000',
			'serverConnect.remoteUrlPlaceholder' => 'https://tsundoku.example.org',
			'serverConnect.tokenPlaceholder' => 'tsk_live_...',
			'serverConnect.tokenLabel' => 'API-токен (необязательно)',
			'serverConnect.connectAndSave' => 'Подключиться и сохранить',
			'serverConnect.discover' => 'Искать локальный сервер',
			'serverConnect.online' => 'Онлайн',
			'serverConnect.needsToken' => 'Нужен токен',
			'serverConnect.offline' => 'Офлайн',
			'serverConnect.checking' => 'Проверка…',
			'serverConnect.connect' => 'Подключиться',
			'serverConnect.edit' => 'Редактировать',
			'serverConnect.delete' => 'Удалить',
			'serverConnect.enterUrl' => 'Укажите корректный адрес сервера, например https://tsundoku.example.org.',
			'serverConnect.unavailable' => 'Сервер недоступен.',
			'serverConnect.profileUnavailable' => ({required String name, required String reason}) => 'Сервер «${name}» недоступен. ${reason}',
			'serverConnect.notFound' => 'Локальный сервер не найден.',
			'serverConnect.serverName' => 'Сервер Tsundoku',
			'serverConnect.localServer' => 'Локальный сервер',
			'serverConnect.localPort' => ({required int port}) => 'Порт ${port}',
			'serverConnect.tokenRequired' => 'Требуется действительный API-токен.',
			'serverConnect.insecureToken' => 'Для передачи API-токена на удалённый сервер требуется HTTPS.',
			'serverConnect.serverStatusCode' => ({required int code}) => 'Сервер вернул код ${code}.',
			'serverConnect.serverSwitched' => 'Сервер переключён',
			'serverConnect.editServer' => 'Редактировать сервер',
			'serverConnect.addTsundokuServer' => 'Добавить сервер Tsundoku',
			'serverConnect.serverAddressWithPort' => 'Адрес сервера (URL:порт)',
			'serverConnect.connectionSaved' => 'Подключение сохранено',
			'serverConnect.activeServerUpdated' => 'Активный сервер обновлён.',
			'serverConnect.serversAndConnections' => 'Серверы и подключения',
			'serverConnect.serversAndConnectionsDescription' => 'Подключайтесь к локальному или удалённому серверу Tsundoku. Переключение сбрасывает кэш и сразу загружает библиотеку выбранного сервера.',
			'serverConnect.addServer' => 'Добавить сервер',
			'serverConnect.currentConnection' => 'Текущее подключение',
			'serverConnect.activeConnection' => 'Активен',
			'serverConnect.switchServer' => 'Переключиться',
			'settings.storageCheckAgain' => 'Проверить снова',
			'settings.storageUnconfirmed' => 'Настройки приняты. Сервер ещё не подтвердил выбранную папку.',
			'settings.storageApplying' => 'Перезапуск сервера...',
			'settings.storageConfirm' => 'Начать',
			'settings.storageCustom' => 'Свой путь',
			'settings.storageDefault' => 'По умолчанию (Системная папка)',
			'settings.storagePortable' => 'Рядом с программой (Portable-режим)',
			'settings.storageSetupRequired' => 'Добро пожаловать в Tsundoku! Где хранить ваши данные?',
			'settingsModal.apiTokens.badgeAllEndpoints' => 'Все эндпоинты',
			'settingsModal.apiTokens.badgeExceptPrefix' => ({required String scopes}) => 'Кроме: ${scopes}',
			'settingsModal.apiTokens.badgeFullAccess' => 'Полный доступ',
			'settingsModal.apiTokens.badgeNoOps' => 'Нет операций',
			'settingsModal.apiTokens.badgeOnlyPrefix' => ({required String scopes}) => 'Только: ${scopes}',
			'settingsModal.apiTokens.cancel' => 'Отмена',
			'settingsModal.apiTokens.closeModal' => 'Я сохранил токен',
			'settingsModal.apiTokens.copied' => 'Скопировано!',
			'settingsModal.apiTokens.copyToken' => 'Скопировать',
			'settingsModal.apiTokens.createButton' => 'Сгенерировать новый токен',
			'settingsModal.apiTokens.created' => 'Создан',
			'settingsModal.apiTokens.createdAtValue' => ({required String date}) => 'Создан: ${date}',
			'settingsModal.apiTokens.createdToast' => 'Токен создан',
			'settingsModal.apiTokens.description' => 'Используйте токены для интеграции с Home Assistant, Telegram-ботами, скриптами автоматизации и внешними приложениями.',
			'settingsModal.apiTokens.docsButton' => 'Документация API (/api/docs)',
			'settingsModal.apiTokens.editButton' => 'Изменить права',
			'settingsModal.apiTokens.editModalTitle' => 'Настроить права токена',
			'settingsModal.apiTokens.emptyState' => 'У вас пока нет активных API-токенов',
			'settingsModal.apiTokens.endpointRuleLabel' => 'Доступ к эндпоинтам',
			'settingsModal.apiTokens.expiresAt' => 'Истекает',
			'settingsModal.apiTokens.expiresAtValue' => ({required String date}) => 'Истекает: ${date}',
			'settingsModal.apiTokens.expiresInDaysLabel' => 'Срок действия (дней, опционально)',
			'settingsModal.apiTokens.expiresInDaysPlaceholder' => 'Бессрочно',
			'settingsModal.apiTokens.generateSubmit' => 'Сгенерировать',
			'settingsModal.apiTokens.generating' => 'Генерация...',
			'settingsModal.apiTokens.lastUsed' => 'Использовался',
			'settingsModal.apiTokens.lastUsedValue' => ({required String date}) => 'Использовался: ${date}',
			'settingsModal.apiTokens.modalTitle' => 'Новый токен доступа',
			'settingsModal.apiTokens.nameLabel' => 'Название токена',
			'settingsModal.apiTokens.namePlaceholder' => 'Например: Home Assistant в гостиной',
			'settingsModal.apiTokens.neverExpires' => 'Бессрочно',
			'settingsModal.apiTokens.neverUsed' => 'Никогда',
			'settingsModal.apiTokens.opDelete' => 'Удаление (DELETE)',
			'settingsModal.apiTokens.opDeleteShort' => 'Удаление',
			'settingsModal.apiTokens.opRead' => 'Чтение (GET)',
			'settingsModal.apiTokens.opReadShort' => 'Чтение',
			'settingsModal.apiTokens.opWrite' => 'Запись и редактирование (POST / PUT / PATCH)',
			'settingsModal.apiTokens.opWriteShort' => 'Запись',
			'settingsModal.apiTokens.operationsLabel' => 'Разрешённые операции',
			'settingsModal.apiTokens.policyDescription' => 'Определяет, для каких сетевых подключений сервер требует заголовок Authorization / X-Api-Key.',
			'settingsModal.apiTokens.policyModes.alwaysDesc' => 'Максимальная защита: токен требуется для всех запросов, включая этот ПК.',
			'settingsModal.apiTokens.policyModes.alwaysTitle' => 'Всегда (включая этот ПК)',
			'settingsModal.apiTokens.policyModes.disabledDesc' => 'Доступ открыт без токена. Если токен всё же передан, его права проверяются.',
			'settingsModal.apiTokens.policyModes.disabledTitle' => 'Не требовать (Отключено)',
			'settingsModal.apiTokens.policyModes.externalOnlyDesc' => 'Этот ПК (localhost) работает без токена, любые другие устройства требуют токен.',
			'settingsModal.apiTokens.policyModes.externalOnlyTitle' => 'Все внешние подключения (LAN и Интернет)',
			'settingsModal.apiTokens.policyModes.publicIpOnlyDesc' => 'Локальный ПК и домашняя сеть Wi-Fi (LAN) работают без токена, подключения из интернета требуют токен.',
			'settingsModal.apiTokens.policyModes.publicIpOnlyTitle' => 'Только публичные IP (Интернет)',
			'settingsModal.apiTokens.policySavedToast' => 'Политика доступа обновлена',
			'settingsModal.apiTokens.policyTitle' => 'Режим проверки токенов (Требовать токен)',
			'settingsModal.apiTokens.revokeButton' => 'Отозвать',
			'settingsModal.apiTokens.revokeConfirmText' => 'Все приложения, использующие этот токен, мгновенно потеряют доступ.',
			'settingsModal.apiTokens.revokeConfirmTitle' => 'Отозвать токен?',
			'settingsModal.apiTokens.revokedToast' => 'Токен успешно отозван',
			'settingsModal.apiTokens.revoking' => 'Отзыв...',
			'settingsModal.apiTokens.ruleAll' => 'Все разделы',
			'settingsModal.apiTokens.ruleAllowList' => 'Только выбранные',
			'settingsModal.apiTokens.ruleDenyList' => 'Все, кроме выбранных',
			'settingsModal.apiTokens.saveChanges' => 'Сохранить права',
			'settingsModal.apiTokens.savingChanges' => 'Сохранение...',
			'settingsModal.apiTokens.scopes.calendar' => 'Календарь',
			'settingsModal.apiTokens.scopes.external' => 'Внешний поиск',
			'settingsModal.apiTokens.scopes.goals' => 'Цели',
			'settingsModal.apiTokens.scopes.history' => 'История',
			'settingsModal.apiTokens.scopes.jobs' => 'Фоновые задачи',
			'settingsModal.apiTokens.scopes.lists' => 'Списки',
			'settingsModal.apiTokens.scopes.media' => 'Медиатека',
			'settingsModal.apiTokens.scopes.seasons' => 'Сезоны и серии',
			'settingsModal.apiTokens.scopes.settings' => 'Настройки',
			'settingsModal.apiTokens.scopes.system' => 'Система и логи',
			'settingsModal.apiTokens.scopesLabel' => 'Разделы API',
			'settingsModal.apiTokens.scopesValidationError' => 'Выберите хотя бы один раздел API.',
			'settingsModal.apiTokens.selfLockoutAutoCreateButton' => 'Создать токен и привязать к профилю',
			'settingsModal.apiTokens.selfLockoutBoundToast' => 'Токен создан и привязан к текущему профилю',
			'settingsModal.apiTokens.selfLockoutConfirmOnlyButton' => 'Включить без привязки',
			'settingsModal.apiTokens.selfLockoutDesc' => 'В текущем профиле подключения ещё не задан API-токен. Если включить режим «Всегда» без токена, интерфейс потеряет доступ к серверу до ввода токена вручную.',
			'settingsModal.apiTokens.selfLockoutTitle' => 'В профиле нет API-токена',
			'settingsModal.apiTokens.title' => 'API и доступ',
			'settingsModal.apiTokens.updatedToast' => 'Права токена обновлены',
			'settingsModal.apiTokens.warningText' => 'Обязательно скопируйте этот токен сейчас. В целях безопасности вы больше никогда не сможете его увидеть!',
			'settingsModal.apiTokens.warningTitle' => 'Внимание!',
			'settingsModal.apiTokens.invalidExpirationDays' => 'Укажите допустимое количество дней (целое число больше нуля).',
			'settingsModal.appearance.blurredCoverSources' => 'Скрывать обложки для источников',
			'settingsModal.appearance.blurredCoverSourcesDescription' => 'Обложки выбранных источников размываются автоматически. Правый клик по обложке позволяет изменить настройку для отдельного тайтла.',
			'settingsModal.appearance.coverBlurPicker.selectAdult' => 'Выбрать 18+ (HentaiLib, SlashLib)',
			'settingsModal.appearance.coverBlurPicker.clearAll' => 'Сбросить все',
			'settingsModal.appearance.coverBlurPicker.selectedCount' => ({required int count}) => 'Выбрано: ${count}',
			'settingsModal.appearance.coverBlurPicker.libPlatforms' => 'Lib-платформы',
			'settingsModal.appearance.coverBlurPicker.animeManga' => 'Аниме и манга',
			'settingsModal.appearance.coverBlurPicker.otherMedia' => 'Кино, игры и книги',
			'settingsModal.appearance.quotesNotesTitle' => 'Цитаты и заметки',
			'settingsModal.appearance.quotesNotesStacked' => 'Друг под другом',
			'settingsModal.appearance.quotesNotesSideBySide' => 'В два столбца (рядом)',
			'settingsModal.appearance.editBlurredCoverSources' => 'Выбрать источники',
			'settingsModal.appearance.accentColorDescription' => 'Выбор основной цветовой палитры и акцентов интерфейса',
			'settingsModal.appearance.accentColorTitle' => 'Акцентный цвет',
			'settingsModal.appearance.appIconDescription' => 'Выберите иконку для окна приложения или вкладки браузера',
			'settingsModal.appearance.appIconTitle' => 'Иконка приложения',
			'settingsModal.appearance.comingSoon' => 'Скоро',
			'settingsModal.appearance.description' => 'Персонализация интерфейса и оформления приложения',
			'settingsModal.appearance.iconAltDescription' => 'Второй вариант оформления',
			'settingsModal.appearance.iconAltTitle' => 'Альтернативная',
			'settingsModal.appearance.iconDefaultDescription' => 'Классическая фирменная иконка',
			'settingsModal.appearance.iconDefaultTitle' => 'Основная (Tsundoku)',
			'settingsModal.appearance.languageDescription' => 'Выберите основной язык для элементов управления и навигации',
			'settingsModal.appearance.languageTitle' => 'Язык интерфейса',
			'settingsModal.appearance.title' => 'Внешний вид',
			'settingsModal.appearance.russianLanguageName' => 'Русский',
			'settingsModal.appearance.englishLanguageName' => 'English',
			'settingsModal.backup.cancelButton' => 'Отмена',
			'settingsModal.backup.confirmButton' => 'Да, восстановить базу',
			'settingsModal.backup.confirmModalTitle' => 'Подтверждение восстановления',
			'settingsModal.backup.confirmModalWarning' => 'Вы уверены, что хотите восстановить данные из выбранного архива? Текущая база данных и все файлы обложек будут перезаписаны. Это действие необратимо.',
			'settingsModal.backup.confirmationWord' => 'УДАЛИТЬ',
			'settingsModal.backup.dangerZone' => 'Опасная зона',
			'settingsModal.backup.exportButton' => 'Скачать резервную копию',
			'settingsModal.backup.exportCsvButton' => 'Скачать CSV',
			'settingsModal.backup.exportDataDescription' => 'Выгрузите тайтлы в JSON или CSV и загрузите обратно через «Импорт → Custom». Для сериалов сохраняется общее число просмотренных серий. В таблицу попадает только текущее прохождение. Для сохранения истории повторов, сезонов, обложек и вложений используйте резервную копию ZIP.',
			'settingsModal.backup.exportDataTitle' => 'Экспорт таблицы данных',
			'settingsModal.backup.exportDescription' => 'Создает полный автономный архив вашей медиатеки: базу данных SQLite и все скачанные обложки в оригинальном качестве.',
			'settingsModal.backup.exportJsonButton' => 'Скачать JSON',
			'settingsModal.backup.exportTitle' => 'Экспорт резервной копии',
			'settingsModal.backup.exporting' => 'Создание архива...',
			'settingsModal.backup.exportingTable' => 'Экспорт...',
			'settingsModal.backup.keepApiKeys' => 'Сохранить настроенные API-ключи',
			'settingsModal.backup.resetButton' => 'Сбросить данные...',
			'settingsModal.backup.resetConfirmButton' => 'Удалить всю медиатеку',
			'settingsModal.backup.resetDescription' => 'Безвозвратно удалите выбранные категории или очистите всю медиатеку.',
			'settingsModal.backup.resetSuccess' => 'Медиатека успешно очищена',
			'settingsModal.backup.resetCategoriesSuccess' => 'Выбранные категории очищены',
			'settingsModal.backup.resetBatchRequiresUpdate' => 'Обновите сервер, чтобы удалить несколько категорий за один раз.',
			'settingsModal.backup.resetSelectAll' => 'Выбрать все категории',
			'settingsModal.backup.resetSelectedButton' => ({required int count}) => 'Удалить выбранное (${count})',
			'settingsModal.backup.resetTitle' => 'Сброс медиатеки',
			'settingsModal.backup.resetWarning' => 'Безвозвратно удаляет все тайтлы, списки, историю и обложки.',
			'settingsModal.backup.resetting' => 'Очистка медиатеки...',
			'settingsModal.backup.restoreDescription' => 'Восстановление полностью заменит текущую базу данных и сохраненные обложки данными из архива. Рекомендуется сначала сделать свежий бэкап.',
			'settingsModal.backup.restoreSuccess' => 'База данных успешно восстановлена. Страница будет перезагружена...',
			'settingsModal.backup.restoreQueued' => 'Архив проверен',
			'settingsModal.backup.restoreRestartDescription' => 'Перезапустите сервер Tsundoku, чтобы применить бэкап. До перезапуска доступна текущая медиатека.',
			'settingsModal.backup.restoreTitle' => 'Восстановление из резервной копии',
			'settingsModal.backup.restoring' => 'Восстановление...',
			'settingsModal.backup.selectFileButton' => 'Восстановить из файла...',
			'settingsModal.backup.selectedFileLabel' => 'Выбранный файл:',
			'settingsModal.backup.title' => 'Резервное копирование и восстановление',
			'settingsModal.backup.typeToConfirm' => ({required String word}) => 'Введите проверочное слово: ${word}',
			'settingsModal.backup.transferTitle' => 'Перенос конфигурации (settings.jsonc)',
			'settingsModal.backup.transferDescription' => 'Один файл со всеми настройками приложения: окно, внешний вид, пресеты импорта, темпы, источники и прокси. Экспортируйте его, чтобы перенести настройки на другое устройство (включая телефон), или импортируйте ранее сохранённый файл.',
			'settingsModal.backup.transferExportButton' => 'Экспортировать settings.jsonc',
			'settingsModal.backup.transferImportButton' => 'Импортировать settings.jsonc',
			'settingsModal.backup.transferExporting' => 'Экспорт…',
			'settingsModal.backup.transferImporting' => 'Применение…',
			'settingsModal.backup.transferImportSuccess' => 'Настройки применены',
			'settingsModal.backup.transferImportSuccessDesc' => 'settings.jsonc применён локально и на сервере.',
			'settingsModal.backup.transferImportInvalid' => 'Файл не является корректным JSON/JSONC.',
			'settingsModal.backup.emptyArchive' => 'Выбранный архив пуст.',
			'settingsModal.backup.transferExport' => 'Экспортировать',
			'settingsModal.backup.transferImport' => 'Импортировать',
			'settingsModal.closeBehavior.ask' => 'Спрашивать при закрытии (по умолчанию)',
			'settingsModal.closeBehavior.askDescription' => 'При закрытии окна крестиком показывать выбор: свернуть в трей или выйти.',
			'settingsModal.closeBehavior.description' => 'Выберите, как Tsundoku должен вести себя при закрытии окна интерфейса',
			'settingsModal.closeBehavior.exit' => 'Полный выход',
			'settingsModal.closeBehavior.exitDescription' => 'При закрытии окна крестиком полностью останавливать сервер Tsundoku.',
			'settingsModal.closeBehavior.savedToast' => 'Настройки приложения сохранены',
			'settingsModal.closeBehavior.title' => 'Действие при закрытии окна',
			'settingsModal.closeBehavior.tray' => 'Сворачивать в трей',
			'settingsModal.closeBehavior.trayDescription' => 'Сервер продолжает работу в системном трее.',
			'settingsModal.confirmMemory.clear' => 'Сбросить запомненные решения',
			'settingsModal.confirmMemory.clearedDesc' => 'Все запомненные решения удалены — диалоги подтверждения будут спрашивать снова.',
			'settingsModal.confirmMemory.clearedTitle' => 'Подтверждения сброшены',
			'settingsModal.confirmMemory.hint' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: 'Запомнено ${count} решения. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.', many: 'Запомнено ${count} решений. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.', one: 'Запомнено ${count} решение. Кнопка ниже сбрасывает его — диалоги подтверждения будут спрашивать снова.', other: 'Запомнено ${count} решения. Кнопка ниже сбрасывает их — диалоги подтверждения будут спрашивать снова.', zero: 'Нет запомненных решений: каждое подтверждение спрашивает заново.', ), 
			'settingsModal.confirmMemory.title' => 'Запомненные подтверждения',
			'settingsModal.exitApp.button' => 'Остановить Tsundoku (Выход)',
			'settingsModal.exitApp.closeClient' => 'Закрыть Tsundoku',
			'settingsModal.exitApp.description' => 'Полностью останавливает сервер Tsundoku, закрывает окно и выгружает иконку из трея.',
			'settingsModal.exitApp.title' => 'Завершение работы',
			'settingsModal.launchMode.appWindow' => 'Окно приложения',
			'settingsModal.launchMode.appWindowDescription' => 'Открывает интерфейс в отдельном нативном окне без рамок браузера (144 FPS).',
			'settingsModal.launchMode.browserTab' => 'Вкладка браузера',
			'settingsModal.launchMode.browserTabDescription' => 'Открывает интерфейс как обычную вкладку в вашем браузере по умолчанию.',
			'settingsModal.launchMode.description' => 'Как открывать интерфейс Tsundoku при запуске и из трея.',
			'settingsModal.launchMode.title' => 'Режим отображения интерфейса',
			'settingsModal.reading.bookPageMinutes' => 'Скорость чтения книг',
			'settingsModal.reading.bookSpeedValidation' => 'Скорость чтения книг должна быть от 0.2 до 10.0 мин/стр',
			'settingsModal.reading.description' => 'Индивидуальные параметры скорости чтения для расчета оставшегося времени и статистики.',
			'settingsModal.reading.mangaChapterMinutes' => 'Скорость чтения манги',
			'settingsModal.reading.mangaSpeedValidation' => 'Скорость чтения манги должна быть от 0.5 до 30.0 мин/гл',
			'settingsModal.reading.saveButton' => 'Сохранить',
			'settingsModal.reading.savedToast' => 'Настройки темпа чтения успешно сохранены',
			'settingsModal.reading.title' => 'Темп чтения',
			'settingsModal.reading.bookPageMinutesCaption' => 'По умолчанию: 1.5 мин/стр. · Диапазон: 0.2–10.0',
			'settingsModal.reading.bookPageMinutesUnit' => 'мин/стр.',
			'settingsModal.reading.mangaChapterMinutesCaption' => 'По умолчанию: 6.0 мин/гл. · Диапазон: 0.5–30.0',
			'settingsModal.reading.mangaChapterMinutesUnit' => 'мин/гл.',
			'settingsModal.search.dragHint' => 'Перетащите для изменения порядка',
			'settingsModal.search.fallback' => ({required num order}) => 'Резервный (${order})',
			'settingsModal.search.moveDown' => 'Вниз',
			'settingsModal.search.moveUp' => 'Вверх',
			'settingsModal.search.navCategories.addBtn' => 'Добавить в навигацию',
			'settingsModal.search.navCategories.cancel' => 'Отмена',
			'settingsModal.search.navCategories.customOpen' => 'Своя категория',
			'settingsModal.search.navCategories.emptyText' => 'Пока нет вынесенных категорий — добавьте пресет или создайте свою.',
			'settingsModal.search.navCategories.hint' => 'Подкатегории вроде «Комиксов» или «Ранобэ» показываются отдельным разделом навигации и скрываются из родительской категории, пока активны. Убираете из списка — элементы возвращаются в родителя.',
			'settingsModal.search.navCategories.iconLabel' => 'Иконка',
			'settingsModal.search.navCategories.kindFormat' => 'Формат издания',
			'settingsModal.search.navCategories.kindGenre' => 'Жанру',
			'settingsModal.search.navCategories.kindLabel' => 'Сопоставлять по',
			'settingsModal.search.navCategories.kindTag' => 'Тегу',
			'settingsModal.search.navCategories.parentLabel' => 'Родительская категория',
			'settingsModal.search.navCategories.removeBtn' => 'Убрать из сайдбара',
			'settingsModal.search.navCategories.savedToast' => 'Категории навигации обновлены',
			'settingsModal.search.navCategories.title' => 'Вынесенные категории сайдбара',
			'settingsModal.search.navCategories.titleLabel' => 'Название',
			'settingsModal.search.navCategories.titleLabelPlaceholder' => 'Например: Супергерои',
			'settingsModal.search.navCategories.valueHint' => 'Для формата — точное значение из карточки книги (comics, light_novel...); для жанра/тега — название жанра или тега.',
			'settingsModal.search.navCategories.valueLabel' => 'Значение',
			'settingsModal.search.navCategories.valuePlaceholder' => 'comics, light_novel, Комиксы...',
			'settingsModal.search.orderHint' => 'Настройте порядок отображения групп категорий при общем поиске.',
			'settingsModal.search.orderTitle' => 'Порядок категорий в поиске «Все»',
			'settingsModal.search.primary' => 'Основной',
			'settingsModal.search.prioritySaved' => 'Приоритет источников сохранён',
			'settingsModal.search.saved' => 'Порядок сохранён',
			'settingsModal.search.sourcePriorityHint' => 'Отключённые источники сохраняют место в списке. Поиск пропускает их и при отсутствии результатов переходит к следующему источнику.',
			'settingsModal.search.sourcePriorityTitle' => 'Приоритет источников по типам',
			'settingsModal.search.kinopoisk' => 'Кинопоиск',
			'settingsModal.search.offlineDatabase' => 'Офлайн-база',
			'settingsModal.sources.providerDescriptions.anilist' => 'Каталог и оценки аниме и манги',
			'settingsModal.sources.providerDescriptions.imdb' => 'Каталог фильмов и сериалов',
			'settingsModal.sources.providerDescriptions.kinopoisk' => 'Российские и зарубежные фильмы и сериалы, оценки зрителей',
			'settingsModal.sources.providerDescriptions.kitsu' => 'Оценки аниме и манги от сообщества',
			'settingsModal.sources.providerDescriptions.livelib' => 'Русскоязычный каталог книг и оценки читателей',
			'settingsModal.sources.providerDescriptions.mangadex' => 'Главы, тома и оценки манги и манхвы',
			'settingsModal.sources.providerDescriptions.mangalib' => 'Каталог манги и онлайн-читалка',
			'settingsModal.sources.providerDescriptions.mangaupdates' => 'Каталог и оценки манги и манхвы',
			'settingsModal.sources.providerDescriptions.openlibrary' => 'Каталог книг и оценки читателей',
			'settingsModal.sources.providerDescriptions.rawg' => 'Каталог и оценки видеоигр',
			'settingsModal.sources.providerDescriptions.shikimori' => 'Каталог аниме и манги с оценками сообщества',
			'settingsModal.sources.providerDescriptions.simkl' => 'Каталог аниме, фильмов и сериалов с оценками и историей просмотров',
			'settingsModal.sources.providerDescriptions.sociallib' => 'Общий каталог MangaLib, RanobeLib и AnimeLib',
			'settingsModal.sources.providerDescriptions.steam' => 'Игры для ПК и достижения. Ключ Web API открывает полную базу достижений и синхронизацию по SteamID64.',
			'settingsModal.sources.providerDescriptions.tmdb' => 'Каталог и оценки фильмов и сериалов',
			'settingsModal.sources.browserSession.active' => 'Сессия активна',
			'settingsModal.sources.browserSession.activeFor' => ({required String source}) => 'Сессия ${source} активна:',
			'settingsModal.sources.browserSession.detected' => ({required String source}) => 'Авторизация ${source} успешно подхвачена из браузера',
			'settingsModal.sources.browserSession.detect' => 'Подхватить сессию из браузера',
			'settingsModal.sources.browserSession.fallbackHint' => ({required String site}) => 'Войдите на сайт ${site} в браузере и повторите попытку',
			'settingsModal.sources.browserSession.manualInput' => 'Ввести токен вручную',
			'settingsModal.sources.browserSession.notFound' => ({required String source}) => 'Сессия ${source} не найдена в браузерах',
			'settingsModal.sources.browserSession.refresh' => 'Обновить сессию из браузера',
			'settingsModal.sources.browserSession.simklClientId' => 'Client ID simkl.com',
			'settingsModal.sources.browserSession.simklHint' => 'Авторизуйтесь на simkl.com в браузере, чтобы подхватить токен сессии автоматически.',
			'settingsModal.sources.browserSession.socialLibHint' => 'Ключ не требуется для поиска. Авторизация нужна только для каталога 18+ и личных закладок.',
			'settingsModal.sources.browserSession.socialLibToken' => 'Bearer-токен (accessToken с lib.social)',
			'settingsModal.sources.browserSession.socialLibTokenBadge' => 'Опциональный токен (18+ / закладки)',
			'settingsModal.sources.currentKey' => 'Текущий ключ:',
			'settingsModal.sources.currentKeyColon' => 'Текущий ключ: ',
			'settingsModal.sources.description' => 'Источники данных для поиска и синхронизации метаданных.',
			'settingsModal.sources.disable' => 'Отключить',
			'settingsModal.sources.disabledBadge' => 'Отключен',
			'settingsModal.sources.enable' => 'Включить',
			'settingsModal.sources.enabledBadge' => 'Включен',
			'settingsModal.sources.filterAll' => 'Все типы',
			'settingsModal.sources.filterLabel' => 'Фильтр по типу',
			'settingsModal.sources.filterLabelColon' => 'Фильтр по типу:',
			'settingsModal.sources.inputPlaceholder' => 'Введите API ключ...',
			'settingsModal.sources.keyConfigured' => 'Ключ настроен (зашифрован в SQLite)',
			'settingsModal.sources.keyMissing' => 'Ключ не задан',
			'settingsModal.sources.keyRequired' => 'Требуется API ключ',
			'settingsModal.sources.kindApi' => 'Официальные API',
			_ => null,
		} ?? switch (path) {
			'settingsModal.sources.kindScrapers' => 'Веб-парсеры сайтов',
			'settingsModal.sources.noKeyRequired' => 'Ключ не требуется',
			'settingsModal.sources.offline.activeBadge' => '✓ Активно (0.3 мс)',
			'settingsModal.sources.offline.confirmDeleteBtn' => 'Удалить',
			'settingsModal.sources.offline.dbDisableTitle' => 'Отключить эту базу из поиска',
			'settingsModal.sources.offline.dbEnableTitle' => 'Включить эту базу в поиск',
			'settingsModal.sources.offline.deleteDumpBtn' => 'Удалить исходный файл',
			'settingsModal.sources.offline.deleteDumpConfirm' => ({required String file}) => 'Удалить исходный дамп «${file}»? База .db останется рабочей, но для переиндексации понадобится снова скачать дамп.',
			'settingsModal.sources.offline.deleteDumpDone' => 'Исходный дамп удалён',
			'settingsModal.sources.offline.deleteDumpTooltip' => 'Удалить исходный файл (освободить место) — индексированная база останется',
			'settingsModal.sources.offline.hint' => 'Чтобы подключить свои базы или обновить данные, поместите файлы в папку: data/offline/',
			'settingsModal.sources.offline.inactiveBadge' => 'Не активно',
			'settingsModal.sources.offline.offlineModeActive' => 'Активен',
			'settingsModal.sources.offline.offlineModeDesc' => 'Отключает любые сетевые запросы к внешним серверам. Поиск и метаданные работают только из локальных SQLite баз',
			'settingsModal.sources.offline.offlineModeTitle' => 'Режим полной автономии (Только локальные базы)',
			'settingsModal.sources.offline.pendingDumpsWarning' => ({required String files}) => 'Обнаружены исходные дампы: ${files}. Нажмите "Пересканировать", чтобы собрать их в быстрые базы данных.',
			'settingsModal.sources.offline.reindexBtn' => 'Пересканировать дампы',
			'settingsModal.sources.offline.reindexToast' => 'Запущена фоновая переиндексация офлайн-дампов',
			'settingsModal.sources.offline.subtitle' => 'Мгновенный автономный поиск без интернета и ограничений по API',
			'settingsModal.sources.offline.testSearchBtn' => 'Тест',
			'settingsModal.sources.offline.testSearchTooltip' => 'Тест поиска по базе',
			'settingsModal.sources.offline.title' => 'Локальные офлайн-базы (Layer 0)',
			'settingsModal.sources.offline.titleCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, one: '${count} тайтл', few: '${count} тайтла', many: '${count} тайтлов', other: '${count} тайтла', ), 
			'settingsModal.sources.optionalKey' => 'Ключ необязателен',
			'settingsModal.sources.optionalKeyHint' => 'Ключ необязателен (поиск, обложки и достижения работают без него). Нужен только для импорта вашей библиотеки по SteamID',
			'settingsModal.sources.providersCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} источника', many: '${count} источников', one: '${count} источник', other: '${count} источника', zero: '${count} источников', ), 
			'settingsModal.sources.proxy.description' => 'Выборочное проксирование внешних источников: HTTP/HTTPS/SOCKS5. Локальные адреса никогда не проксируются.',
			'settingsModal.sources.proxy.enabledLabel' => 'Прокси включен',
			'settingsModal.sources.proxy.latency' => ({required num value}) => '${value} мс',
			'settingsModal.sources.proxy.needsUrlFirst' => 'Сначала задайте и сохраните адрес прокси',
			'settingsModal.sources.proxy.passwordLabel' => 'Пароль (необязательно)',
			'settingsModal.sources.proxy.passwordPlaceholder' => 'Введите пароль прокси...',
			'settingsModal.sources.proxy.passwordStoredHint' => 'Пароль сохранён (шифруется в SQLite). Введите новый, чтобы заменить.',
			'settingsModal.sources.proxy.perSourceHint' => 'Запросы этого источника (API и обложки) пойдут через настроенный прокси',
			'settingsModal.sources.proxy.perSourceToggle' => 'Через прокси',
			'settingsModal.sources.proxy.perSourceToggleStatus' => ({required String source, required String status}) => '${source}: Через прокси ${status}',
			'settingsModal.sources.proxy.saveButton' => 'Сохранить',
			'settingsModal.sources.proxy.savedToast' => 'Настройки прокси сохранены — применяются сразу, без рестарта',
			'settingsModal.sources.proxy.saving' => 'Сохраняю...',
			'settingsModal.sources.proxy.testButton' => 'Проверить прокси',
			'settingsModal.sources.proxy.testFailed' => 'Прокси не отвечает',
			'settingsModal.sources.proxy.testOk' => 'Прокси работает',
			'settingsModal.sources.proxy.testing' => 'Проверяю...',
			'settingsModal.sources.proxy.title' => 'Сеть и прокси',
			'settingsModal.sources.proxy.urlLabel' => 'Адрес прокси',
			'settingsModal.sources.proxy.urlPlaceholder' => 'http://127.0.0.1:2080 или socks5://127.0.0.1:1080',
			'settingsModal.sources.proxy.usernameLabel' => 'Логин (необязательно)',
			'settingsModal.sources.replaceKeyPlaceholder' => 'Заменить API ключ...',
			'settingsModal.sources.saveError' => 'Ошибка при сохранении ключа',
			'settingsModal.sources.saveKey' => 'Сохранить ключ',
			'settingsModal.sources.saved' => 'Ключ успешно сохранён и зашифрован в базе данных',
			'settingsModal.sources.savingKey' => 'Сохранение…',
			'settingsModal.sources.scraperBadge' => 'Веб-парсер (Без API)',
			'settingsModal.sources.scraperEmptyText' => 'Веб-парсеры позволяют находить и добавлять тайтлы с площадок, у которых нет публичного API (в стиле расширений Mihon/Tachiyomi). Когда такие источники появятся, они будут перечислены здесь — со своим тумблером и проверкой доступности.',
			'settingsModal.sources.scraperEmptyTitle' => 'Веб-парсеров пока нет',
			'settingsModal.sources.sourceDisabledStatus' => ({required String source}) => '${source}: Отключен',
			'settingsModal.sources.sourceEnabledStatus' => ({required String source}) => '${source}: Включен',
			'settingsModal.sources.testConnection' => 'Проверить связь',
			'settingsModal.sources.testFailed' => 'Ошибка подключения',
			'settingsModal.sources.testSuccess' => ({required num ms}) => 'Доступен (${ms} мс)',
			'settingsModal.sources.testing' => 'Проверка...',
			'settingsModal.sources.title' => 'Поддерживаемые источники',
			'settingsModal.storage.coversPathLabel' => 'Обложки:',
			'settingsModal.storage.customPathLabel' => 'Путь к данным',
			'settingsModal.storage.customPathPlaceholder' => '/путь/к/данным',
			'settingsModal.storage.dbPathLabel' => 'База данных:',
			'settingsModal.storage.description' => 'Выберите, где приложение хранит базу данных, обложки и логи. Изменение вступает в силу после перезапуска.',
			'settingsModal.storage.franchiseDoneToast' => 'Поиск по библиотеке завершён',
			'settingsModal.storage.franchiseRescanButton' => 'Быстрый поиск по библиотеке',
			'settingsModal.storage.franchiseRescanDescription' => 'Ищет возможные франшизы по данным библиотеки и сохранённым связям.',
			'settingsModal.storage.franchiseRescanTitle' => 'Предложения по франшизам',
			'settingsModal.storage.franchiseScanSummary' => ({required num scanned, required num suggestions}) => 'Проверено тайтлов: ${scanned}. Новых предложений: ${suggestions}.',
			'settingsModal.storage.franchiseCountingTitle' => 'Подсчёт франшиз в статистике',
			'settingsModal.storage.franchiseCountingDescription' => 'Объём чтения и просмотров всегда суммируется по всем тайтлам франшизы.',
			'settingsModal.storage.franchiseCountAsOne' => 'Как 1 сущность',
			'settingsModal.storage.franchiseCountMembers' => 'Каждый экземпляр отдельно',
			'settingsModal.storage.logsPathLabel' => 'Логи:',
			'settingsModal.storage.migrateLabel' => 'Перенести существующие данные в новое место',
			'settingsModal.storage.modeCustom' => 'Свой путь',
			'settingsModal.storage.modeDefault' => 'По умолчанию (системная папка)',
			'settingsModal.storage.modePortable' => 'Рядом с программой (portable)',
			'settingsModal.storage.saveButton' => 'Сохранить и перезапустить',
			'settingsModal.storage.savedToast' => 'Настройки сохранены. Приложение перезапустится...',
			'settingsModal.storage.saving' => 'Сохранение...',
			'settingsModal.storage.searchCacheClearButton' => 'Очистить кэш поиска',
			'settingsModal.storage.searchCacheClearedToast' => 'Кэш поисковых запросов очищен',
			'settingsModal.storage.searchCacheConfirm' => 'Очистить кэш поисковых запросов? Все сохранённые ответы будут удалены, а следующие поиски снова обратятся к внешним источникам.',
			'settingsModal.storage.searchCacheDescription' => 'Успешные ответы внешних источников поиска и картинки-превью сохраняются на 3 дня (72 часа) в отдельном кэше (search_cache.db и search_cache_images/), чтобы повторные запросы не тратили лимиты API и не ловили капчи. Основная база данных и медиатека не затрагиваются.',
			'settingsModal.storage.searchCacheStats' => ({required num entries, required num images, required String size}) => 'Записей: ${entries} · Картинок: ${images} · На диске: ${size}',
			'settingsModal.storage.searchCacheTitle' => 'Кэш поисковых запросов',
			'settingsModal.storage.title' => 'Место хранения данных',
			'settingsModal.storage.settingsFile' => 'Файл настроек (settings.jsonc)',
			'settingsModal.storage.storageConfigFile' => 'Конфигурация хранилища (storage.json)',
			'settingsModal.storage.clientLocalSettings' => 'Локальные настройки клиента',
			'settingsModal.storage.maintenance' => 'Обслуживание',
			'settingsModal.storage.pathCopied' => 'Путь скопирован',
			'settingsModal.storage.copyPathHint' => 'Нажмите, чтобы скопировать путь',
			'settingsModal.storage.devSandboxNotice' => 'Активен режим разработки (Dev Sandbox): все данные, база, обложки и логи принудительно изолированы в папке data-dev внутри проекта. Запись в системную папку пользователя заблокирована.',
			'settingsModal.storage.currentDataLocation' => 'Текущее расположение данных (сейчас):',
			'settingsModal.storage.nextDataLocation' => 'Новое расположение (куда переместятся данные после сохранения):',
			'settingsModal.storage.searchCacheSummary' => ({required int entries, required int images, required String size}) => '${entries} записей, ${images} картинок (${size})',
			'settingsModal.tabs.apiTokens' => 'API и доступ',
			'settingsModal.tabs.appearance' => 'Внешний вид',
			'settingsModal.tabs.backup' => 'Резервная копия',
			'settingsModal.tabs.desktop' => 'Приложение',
			'settingsModal.tabs.import' => 'Импорт',
			'settingsModal.tabs.reading' => 'Темп чтения',
			'settingsModal.tabs.search' => 'Поиск',
			'settingsModal.tabs.sources' => 'Источники',
			'settingsModal.tabs.storage' => 'Хранилище',
			'settingsModal.tabs.update' => 'Обновление',
			'settingsModal.title' => 'Настройки',
			'settingsModal.update.appliedToast' => 'Обновление применено, сервер перезапускается...',
			'settingsModal.update.assetSize' => ({required String size}) => 'Размер архива: ${size}',
			'settingsModal.update.changelogCompareCommits' => 'Сравнение коммитов на GitHub',
			'settingsModal.update.changelogCurrentVersionTitle' => ({required String version}) => 'Что нового в текущей версии (v${version})',
			'settingsModal.update.changelogFallbackHint' => 'Описание релиза на GitHub пустое — показаны ключевые изменения текущей версии.',
			'settingsModal.update.changelogHistoryTitle' => 'История релизов',
			'settingsModal.update.changelogNewVersionTitle' => ({required String version}) => 'Что нового в версии ${version}',
			'settingsModal.update.changelogPublishedAt' => ({required String date}) => 'Опубликован: ${date}',
			'settingsModal.update.changelogTitle' => 'Список изменений (Changelog)',
			'settingsModal.update.checkButton' => 'Проверить обновления',
			'settingsModal.update.checking' => 'Проверка обновлений...',
			'settingsModal.update.currentVersion' => ({required String version}) => 'Версия: ${version}',
			'settingsModal.update.installButton' => 'Скачать и установить обновление',
			'settingsModal.update.installingStatus' => 'Скачивание и установка обновления... Приложение автоматически перезапустится',
			'settingsModal.update.loadFailed' => 'Не удалось получить сведения о версии.',
			'settingsModal.update.openOnGithub' => 'Открыть на GitHub',
			'settingsModal.update.releaseNotesTitle' => 'Что нового',
			'settingsModal.update.restartedToast' => 'Сервер успешно перезапущен',
			'settingsModal.update.retryButton' => 'Повторить',
			'settingsModal.update.stageDownloading' => 'Скачивание обновления...',
			'settingsModal.update.stageExtracting' => 'Распаковка файлов...',
			'settingsModal.update.stageRestarting' => 'Применение и перезапуск...',
			'settingsModal.update.unavailableReasons.container' => 'В контейнере автообновление отключено — обновите образ вручную',
			'settingsModal.update.unavailableReasons.fallback' => 'В релизе на GitHub не найден подходящий архив для текущей ОС — скачайте вручную',
			'settingsModal.update.unavailableReasons.noAssetLinux' => 'В релизе на GitHub не найден архив для Linux — скачайте вручную',
			'settingsModal.update.unavailableReasons.noAssetLinuxAppImage' => 'В релизе на GitHub не найден AppImage для Linux — скачайте вручную',
			'settingsModal.update.unavailableReasons.noAssetWindows' => 'В релизе на GitHub не найден архив для Windows — скачайте вручную',
			'settingsModal.update.unavailableReasons.readOnly' => 'Папка приложения недоступна для записи — скачайте обновление вручную',
			'settingsModal.update.unavailableReasons.signatureUnavailable' => 'Для автоматической установки нужен доверенный ключ релиза и подписанный архив',
			'settingsModal.update.unavailableReasons.unsupportedOs' => 'Автообновление не поддерживается на этой ОС — скачайте вручную',
			'settingsModal.update.upToDate' => 'Установлена актуальная версия.',
			'settingsModal.update.updateAvailable' => ({required String current, required String latest}) => 'Доступна версия: ${current} → ${latest}',
			'settingsModal.update.runningVersionDidNotChange' => 'Запущенная версия не изменилась.',
			'settingsModal.update.noReleaseNotes' => 'Описание релиза отсутствует.',
			'settingsModal.update.preparingUpdate' => 'Подготовка обновления…',
			'settingsModal.sections.general.title' => 'Общие',
			'settingsModal.sections.general.description' => 'Язык, оформление, боковая панель и темп чтения.',
			'settingsModal.sections.sources.title' => 'Источники и поиск',
			'settingsModal.sections.sources.description' => 'Откуда приложение берёт данные и в каком порядке их ищет.',
			'settingsModal.sections.data.title' => 'Библиотека и данные',
			'settingsModal.sections.data.description' => 'Где хранится библиотека и как её перенести, сохранить или очистить.',
			'settingsModal.sections.access.title' => 'Серверы и доступ',
			'settingsModal.sections.access.description' => 'К какому серверу подключено приложение и кто может обращаться к нему извне.',
			'settingsModal.sections.app.title' => 'Приложение',
			'settingsModal.sections.app.description' => 'Поведение окна, подтверждения и обновления.',
			'settingsModal.sections.providers' => 'Провайдеры',
			'settingsModal.sections.priorityAndOrder' => 'Приоритет и порядок',
			'settingsModal.sections.networkAndOfflineDatabases' => 'Сеть и офлайн-базы',
			'settingsModal.sections.backupsAndExport' => 'Копии и экспорт',
			'settingsModal.sections.searchHint' => 'Поиск по настройкам',
			'settingsModal.sections.noSettingsFound' => 'Ничего не найдено',
			'settingsModal.sections.clearSearch' => 'Очистить поиск',
			'settingsModal.sections.applicationGroup' => 'Приложение',
			'settingsModal.sections.contentGroup' => 'Контент',
			'settingsModal.sections.systemGroup' => 'Система',
			'settingsModal.sections.appearanceSearchTerms' => 'яркость тема темы палитра акцент контраст цвет оформление плотность анимация обложка обложки тёмная светлая графит свой hex глубокий чёрный catppuccin малиновая фьорд песочная хвойная монохром язык иконка боковая панель подкатегории размытие размыть размывать скрытие обложек',
			'settingsModal.sections.sourcesSearchTerms' => 'источники API ключи парсеры',
			'settingsModal.sections.searchSearchTerms' => 'категории поиск порядок источники алиасы команды',
			'settingsModal.sections.networkSearchTerms' => 'прокси офлайн режим базы',
			'settingsModal.sections.storageSearchTerms' => 'место хранения папка кэш франшизы обслуживание статистика подсчёт как 1 сущность каждый экземпляр отдельно быстрый поиск по библиотеке',
			'settingsModal.sections.backupSearchTerms' => 'резервная копия восстановление сброс библиотеки настройки JSON CSV',
			'settingsModal.sections.apiTokensSearchTerms' => 'серверы подключение токен авторизация',
			'settingsModal.sections.desktopSearchTerms' => 'окно трей выход подтверждения',
			'settingsModal.sections.updateSearchTerms' => 'версия установка обновления',
			'settingsModal.sections.readingSearchTerms' => 'скорость книги манга чтение',
			'shellFlow.storageCheckFailed' => 'Не удалось проверить, где сервер хранит библиотеку.',
			'smartFlow.loading' => 'Проверяем совпадения…',
			'smartFlow.invalid' => 'Проверьте значения и диапазоны условий.',
			'smartFlow.unreadable' => 'Не удалось прочитать условия. Перед сохранением задайте их заново.',
			'smartFlow.unavailable' => 'Предпросмотр недоступен',
			'sort.created' => 'По дате добавления',
			'sort.label' => 'Сортировка',
			'sort.newest' => 'Сначала новые',
			'sort.oldest' => 'Сначала старые',
			'sort.rating' => 'По рейтингу',
			'sort.title' => 'По алфавиту',
			'sort.updated' => 'По активности',
			'sort.priorityTitle' => 'Приоритет сортировки',
			'sort.titlesTab' => 'Тайтлы',
			'sort.statusGroupsOrder' => 'Порядок статусов',
			'sort.reset' => 'Сбросить',
			'sort.descending' => 'По убыванию',
			'sort.ascending' => 'По возрастанию',
			'sort.criteria.completedAt' => 'Дата завершения',
			'sort.criteria.title' => 'Название',
			'sort.criteria.userRating' => 'Моя оценка',
			'sort.criteria.releaseYear' => 'Год выхода',
			'sort.criteria.createdAt' => 'Дата добавления',
			'sort.criteria.progress' => 'Прогресс',
			'sort.shortCriteria.completedAt' => 'Дата завершения',
			'sort.shortCriteria.title' => 'Название',
			'sort.shortCriteria.userRating' => 'Оценка',
			'sort.shortCriteria.releaseYear' => 'Год',
			'sort.shortCriteria.createdAt' => 'Добавлено',
			'sort.shortCriteria.progress' => 'Прогресс',
			'staleTriage.actionDrop' => 'Бросить',
			'staleTriage.actionFocus' => 'В фокус',
			'staleTriage.actionOnHold' => 'На паузу',
			'staleTriage.actionToPlanned' => 'В планы',
			'staleTriage.daysInactive' => ({required num days, required String date}) => '⏱ Без активности: ${days} дн. (с ${date})',
			'staleTriage.foundCount' => ({required num count}) => 'Найдено висяков: ${count}',
			'staleTriage.staleBadge' => 'без активности >180 дн.',
			'staleTriage.staleCountBadge' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} без активности >180 дн.', many: '${count} без активности >180 дн.', one: '${count} без активности >180 дн.', other: '${count} без активности >180 дн.', zero: '${count} без активности >180 дн.', ), 
			'staleTriage.staleTriageSubtitle' => 'Тайтлы в процессе, к которым вы давно не возвращались. Разгрузите список в 1 клик.',
			'staleTriage.staleTriageTitle' => 'Ревизия заброшенного бэклога',
			'staleTriage.threshold180' => '180 дней (полгода)',
			'staleTriage.threshold365' => '1 год (365 дн.)',
			'staleTriage.threshold90' => '90 дней (3 мес)',
			'staleTriage.toastDropped' => 'Помечено как брошенное',
			'staleTriage.toastFocus' => 'Возвращено в фокус',
			'staleTriage.toastOnHold' => 'Отложено на паузу',
			'staleTriage.toastPlanned' => 'Перенесено в планы',
			'staleTriage.triageActionLink' => 'Провести ревизию заброшенных тайтлов →',
			'staleTriage.triageCompleteText' => ({required num threshold}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(threshold, few: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.', many: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.', one: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дня. Внимание свободно для актуальных историй.', other: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дня. Внимание свободно для актуальных историй.', zero: 'В бэклоге нет заброшенных тайтлов старше ${threshold} дней. Внимание свободно для актуальных историй.', ), 
			'staleTriage.triageCompleteTitle' => 'Отличная работа!',
			'stats.achievements' => 'Достижения медиатеки',
			'stats.activityStreak' => 'Стрик активности',
			'stats.anime' => 'Аниме',
			'stats.averageByCategory' => 'Средний балл по категориям',
			'stats.averagePrefix' => 'Средняя',
			'stats.averageScore' => 'Средний балл',
			'stats.averageScoreChip' => ({required num score}) => 'Средняя: ${score} ★',
			'stats.backlogTitle' => 'Баланс медиатеки (Индекс Цундоку)',
			'stats.badges.bibliophile.description' => 'Прочитать 1,000+ страниц или глав',
			'stats.badges.bibliophile.title' => 'Библиофил',
			'stats.badges.hundredClub.description' => 'Завершить 100 произведений',
			'stats.badges.hundredClub.title' => 'Клуб сотен',
			'stats.badges.omnivore.description' => 'Активность хотя бы в 4 форматах медиа',
			'stats.badges.omnivore.title' => 'Культурный омнивор',
			'stats.badges.perfectionist.description' => 'Поставить 10 звезд хотя бы 3 тайтлам',
			'stats.badges.perfectionist.title' => 'Перфекционист',
			'stats.badges.streakMaster.description' => 'Удержать стрик активности от 7 дней',
			'stats.badges.streakMaster.title' => 'Мастер стриков',
			'stats.badges.timeKeeper.description' => 'Провести суммарно 100+ часов за медиа',
			'stats.badges.timeKeeper.title' => 'Хранитель времени',
			'stats.balancedVerdict' => '🟡 Здоровый культурный баланс. Коллекция планомерно пополняется и осваивается.',
			'stats.books' => 'Книги',
			'stats.booksCompleted' => 'Прочитано книг',
			'stats.chapters' => 'Глав прочитано',
			'stats.chaptersFormattedValue' => ({required String count}) => '${count} гл.',
			'stats.chaptersShort' => 'гл.',
			'stats.completed' => 'Завершено',
			'stats.completedInYear' => ({required num count}) => '${count} за год',
			'stats.completedItems' => 'Завершено',
			'stats.completedOnDateTooltip' => ({required String date, required String completedText}) => '${date}: ${completedText}',
			'stats.completedTooltip' => ({required num count}) => '${count} завершено',
			'stats.emptyVerdict' => 'Ваша медиатека пока пуста. Добавьте свои первые произведения!',
			'stats.episodes' => 'Серий просмотрено',
			'stats.episodesFormattedValue' => ({required String count}) => '${count} эп.',
			'stats.episodesShort' => 'эп.',
			'stats.games' => 'Игры',
			'stats.gamesCompleted' => 'Пройдено игр',
			'stats.genreCategories.all' => 'Все',
			'stats.genreCategories.anime' => 'Аниме',
			'stats.genreCategories.book' => 'Книги',
			'stats.genreCategories.game' => 'Игры',
			'stats.genreCategories.manga' => 'Манга',
			'stats.genreCategories.movie' => 'Фильмы',
			'stats.genreCategories.series' => 'Сериалы',
			'stats.heatmapTitle' => 'Активность за год',
			'stats.heatmapTooltip' => ({required num count, required String date}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${date}: ${count} действия', many: '${date}: ${count} действий', one: '${date}: ${count} действие', other: '${date}: ${count} действия', zero: '${date}: ${count} действий', ), 
			'stats.heatmapTotal' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} действия за год', many: '${count} действий за год', one: '${count} действие за год', other: '${count} действия за год', zero: '${count} действий за год', ), 
			'stats.heroSubtitle' => ({required String days}) => 'Это ${days} дн. непрерывных историй, миров и приключений.',
			'stats.heroTitle' => ({required String hours, required String titles}) => 'Вы провели ${hours} ч. за ${titles} тайтлами.',
			'stats.hours' => 'Часов в играх',
			'stats.hoursFormattedValue' => ({required String hours}) => '${hours} ч.',
			'stats.hoursShort' => 'ч.',
			'stats.hoursValue' => ({required num hours}) => '${hours} ч.',
			'stats.inProgress' => 'В процессе',
			'stats.inProgressItems' => 'В процессе',
			'stats.less' => 'Меньше',
			'stats.manga' => 'Манга',
			'stats.monthlyActivity' => 'Активность за 12 месяцев',
			'stats.months.apr' => 'Апр',
			'stats.months.aug' => 'Авг',
			'stats.months.dec' => 'Дек',
			'stats.months.feb' => 'Фев',
			'stats.months.jan' => 'Янв',
			'stats.months.jul' => 'Июл',
			'stats.months.jun' => 'Июн',
			'stats.months.mar' => 'Мар',
			'stats.months.may' => 'Май',
			'stats.months.nov' => 'Ноя',
			'stats.months.oct' => 'Окт',
			'stats.months.sep' => 'Сен',
			'stats.more' => 'Больше',
			'stats.movies' => 'Фильмы',
			'stats.moviesCompleted' => 'Просмотрено фильмов',
			'stats.pages' => 'Страниц прочитано',
			'stats.pagesFormattedValue' => ({required String count}) => '${count} стр.',
			'stats.pagesShort' => 'стр.',
			'stats.planned' => 'В планах',
			'stats.plannedItems' => 'Запланировано',
			'stats.productiveVerdict' => '🟢 Высокая продуктивность! Вы завершаете больше половины того, что начинаете. Бэклог под полным контролем.',
			'stats.progress' => 'Прогресс',
			'stats.ratingDistribution' => 'Распределение оценок',
			'stats.ratingPsychology' => 'Психология оценок',
			'stats.scopeAll' => 'Все с прогрессом',
			'stats.scopeCompleted' => 'Только завершённые',
			'stats.segmentTooltip' => ({required String label, required num count, required num percent}) => '${label}: ${count} (${percent}%)',
			'stats.series' => 'Сериалы',
			'stats.streakDays' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} дн. активности подряд', many: '${count} дн. активности подряд', one: '${count} дн. активности подряд', other: '${count} дн. активности подряд', zero: '${count} дн. активности подряд', ), 
			'stats.tabSummary' => 'Сводка',
			'stats.tabTaste' => 'Профиль вкуса',
			'stats.taste.comparisonDivider' => 'и',
			'stats.taste.disappointment' => 'Главное разочарование',
			'stats.taste.disappointmentHint' => 'Мир в восторге, а вы — нет',
			'stats.taste.divergenceBadge' => 'Разрыв',
			'stats.taste.divergenceEmpty' => 'Пока нет тайтлов с оценкой и внешним рейтингом.',
			'stats.taste.divergenceTitle' => 'Я против всего мира',
			'stats.taste.dropAnalytics.averageProgress' => ({required String value}) => 'ср. ${value}%',
			'stats.taste.dropAnalytics.avgDropText' => ({required num avg}) => 'В среднем вы бросаете произведения на ${avg}% пути',
			'stats.taste.dropAnalytics.earlyDrop' => 'Ранний дроп (<20%)',
			'stats.taste.dropAnalytics.earlyDropStat' => ({required int count, required int percent}) => 'Ранний дроп (<20%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.empty' => 'Нет брошенных тайтлов — все начатое доведено до конца или отложено.',
			'stats.taste.dropAnalytics.insight' => 'Большинство дропов происходит на раннем этапе (до 20% прогресса).',
			'stats.taste.dropAnalytics.lateDrop' => 'В шаге от финала (>70%)',
			'stats.taste.dropAnalytics.lateDropStat' => ({required int count, required int percent}) => 'В шаге от финала (>70%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.midDrop' => 'В середине (20–70%)',
			'stats.taste.dropAnalytics.midDropStat' => ({required int count, required int percent}) => 'В середине (20–70%): ${count} (${percent}%)',
			'stats.taste.dropAnalytics.noReturnTitle' => 'Точка невозврата',
			'stats.taste.dropAnalytics.title' => 'Анатомия дропа',
			'stats.taste.dropAnalytics.topReasonsTitle' => 'Топ причин дропа',
			'stats.taste.dropAnalytics.totalDropped' => ({required num count}) => 'Всего брошено: ${count}',
			'stats.taste.emptyData' => 'Недостаточно данных — добавьте и оцените тайтлы, чтобы профиль вкуса раскрылся.',
			'stats.taste.eraHint' => 'Десятилетия ваших любимых произведений (оценка 8+ или завершенные)',
			'stats.taste.eraTitle' => 'Золотая эпоха',
			'stats.taste.eras.1980s' => '1980-е',
			'stats.taste.eras.1990s' => '1990-е',
			'stats.taste.eras.2000s' => '2000-е',
			'stats.taste.eras.2010s' => '2010-е',
			'stats.taste.eras.2020s' => '2020-е',
			'stats.taste.eras.pre-1980' => 'До 1980-х',
			'stats.taste.hiddenGem' => 'Мой тайный шедевр',
			'stats.taste.hiddenGemHint' => 'Ваша оценка заметно выше мировой',
			'stats.taste.paradoxCompletion' => 'Завершение',
			'stats.taste.paradoxDrop' => 'Дроп',
			'stats.taste.paradoxTitle' => 'Парадокс жанров',
			'stats.taste.personaBadge' => 'Архетип вкуса',
			'stats.taste.personas.action_junkie.description' => 'В вашей библиотеке преобладают боевики, сёнэн и триллеры.',
			'stats.taste.personas.action_junkie.title' => 'Адреналиновый искатель',
			'stats.taste.personas.action_junkie.traits.0' => 'Высокий темп',
			'stats.taste.personas.action_junkie.traits.1' => 'Драйв и зрелищность',
			'stats.taste.personas.action_junkie.traits.2' => 'Боевой дух',
			'stats.taste.personas.archivist.description' => 'Коллекция собрана без перекоса в один жанр или формат.',
			'stats.taste.personas.archivist.title' => 'Вдумчивый архивариус',
			'stats.taste.personas.archivist.traits.0' => 'Спокойный темп',
			'stats.taste.personas.archivist.traits.1' => 'Глубина, а не скорость',
			'stats.taste.personas.archivist.traits.2' => 'Осознанный выбор',
			'stats.taste.personas.bookworm.description' => 'Основная доля времени и завершённых тайтлов приходится на книги.',
			'stats.taste.personas.bookworm.title' => 'Литературный эстет',
			'stats.taste.personas.bookworm.traits.0' => 'Сила слова',
			'stats.taste.personas.bookworm.traits.1' => 'Вдумчивое чтение',
			'stats.taste.personas.bookworm.traits.2' => 'Богатое воображение',
			'stats.taste.personas.cinephile.description' => 'Полнометражные фильмы занимают основную долю вашего просмотра.',
			'stats.taste.personas.cinephile.title' => 'Киноман-эстет',
			'stats.taste.personas.cinephile.traits.0' => 'Визуальный язык',
			'stats.taste.personas.cinephile.traits.1' => 'Авторское кино',
			'stats.taste.personas.cinephile.traits.2' => 'Режиссерский почерк',
			'stats.taste.personas.cozy_hedonist.description' => 'Чаще всего вы выбираете повседневность, комедии и романтику.',
			'stats.taste.personas.cozy_hedonist.title' => 'Уютный гедонист',
			'stats.taste.personas.cozy_hedonist.traits.0' => 'Уютная атмосфера',
			'stats.taste.personas.cozy_hedonist.traits.1' => 'Доброта историй',
			'stats.taste.personas.cozy_hedonist.traits.2' => 'Антистресс',
			'stats.taste.personas.critic.description' => 'Ваши оценки в среднем строже большинства, высокие баллы получают немногие тайтлы.',
			'stats.taste.personas.critic.title' => 'Строгий критик',
			'stats.taste.personas.critic.traits.0' => 'Высокие стандарты',
			'stats.taste.personas.critic.traits.1' => 'Честные оценки',
			'stats.taste.personas.critic.traits.2' => 'Неподкупный вкус',
			'stats.taste.personas.dark_philosopher.description' => 'В библиотеке преобладают психологические, философские и мрачные сюжеты.',
			'stats.taste.personas.dark_philosopher.title' => 'Сэйнэн-мыслитель',
			'stats.taste.personas.dark_philosopher.traits.0' => 'Мрачный реализм',
			'stats.taste.personas.dark_philosopher.traits.1' => 'Психологизм',
			'stats.taste.personas.dark_philosopher.traits.2' => 'Философский подтекст',
			'stats.taste.personas.enthusiast.description' => 'Вы ставите высокие оценки большинству завершённых произведений.',
			'stats.taste.personas.enthusiast.title' => 'Щедрый вдохновитель',
			'stats.taste.personas.enthusiast.traits.0' => 'Искренний восторг',
			'stats.taste.personas.enthusiast.traits.1' => 'Высокие оценки',
			'stats.taste.personas.enthusiast.traits.2' => 'Открытое сердце',
			'stats.taste.personas.gamer.description' => 'Видеоигры занимают основную часть вашего времени в медиатеке.',
			'stats.taste.personas.gamer.title' => 'Хардкорный геймер',
			'stats.taste.personas.gamer.traits.0' => 'Глубокое погружение',
			'stats.taste.personas.gamer.traits.1' => 'Мастер механик',
			'stats.taste.personas.gamer.traits.2' => 'Интерактивность',
			'stats.taste.personas.manga_reader.description' => 'Основной фокус вашей библиотеки приходится на мангу и манхву.',
			'stats.taste.personas.manga_reader.title' => 'Исследователь манги',
			'stats.taste.personas.manga_reader.traits.0' => 'Охотник за главами',
			'stats.taste.personas.manga_reader.traits.1' => 'Знаток манхвы',
			'stats.taste.personas.manga_reader.traits.2' => 'Визуальный темп',
			'stats.taste.personas.omnivore.description' => 'Вы равномерно распределяете время между играми, кино, сериалами, книгами и мангой.',
			'stats.taste.personas.omnivore.title' => 'Культурный омнивор',
			'stats.taste.personas.omnivore.traits.0' => 'Все форматы',
			'stats.taste.personas.omnivore.traits.1' => 'Без жанровых рамок',
			'stats.taste.personas.omnivore.traits.2' => 'Энциклопедичность',
			'stats.taste.personas.otaku.description' => 'Значительную долю вашего просмотра составляет аниме.',
			'stats.taste.personas.otaku.title' => 'Аниме-синефил',
			'stats.taste.personas.otaku.traits.0' => 'Фокус на аниме',
			'stats.taste.personas.otaku.traits.1' => 'Знаток студий',
			'stats.taste.personas.otaku.traits.2' => 'Сакуга-эстет',
			'stats.taste.personas.perfectionist.description' => 'Вы доводите до конца подавляющее большинство начатых произведений.',
			'stats.taste.personas.perfectionist.title' => 'Перфекционист-завершитель',
			'stats.taste.personas.perfectionist.traits.0' => 'Доводит до конца',
			'stats.taste.personas.perfectionist.traits.1' => 'Не бросает начатое',
			'stats.taste.personas.perfectionist.traits.2' => 'Железный фокус',
			'stats.taste.personas.serial_binger.description' => 'Сериалы и длинные многосезонные истории занимают основную часть вашего времени.',
			'stats.taste.personas.serial_binger.title' => 'Сериальный марафонец',
			'stats.taste.personas.serial_binger.traits.0' => 'Запоем по сезонам',
			'stats.taste.personas.serial_binger.traits.1' => 'Сюжетные арки',
			'stats.taste.personas.serial_binger.traits.2' => 'Телеман',
			'stats.taste.personas.tsundoku_master.description' => 'Количество запланированных тайтлов заметно превышает число завершённых.',
			'stats.taste.personas.tsundoku_master.title' => 'Хранитель Цундоку',
			'stats.taste.personas.tsundoku_master.traits.0' => 'Бесконечный бэклог',
			'stats.taste.personas.tsundoku_master.traits.1' => 'Охотник за сокровищами',
			'stats.taste.personas.tsundoku_master.traits.2' => 'Мечтатель',
			'stats.taste.personas.visionary.description' => 'Научная фантастика и киберпанк лидируют среди жанров вашей коллекции.',
			'stats.taste.personas.visionary.title' => 'Футурист-визионер',
			'stats.taste.personas.visionary.traits.0' => 'Жанры будущего',
			'stats.taste.personas.visionary.traits.1' => 'Технологии и космос',
			'stats.taste.personas.visionary.traits.2' => 'Широкий горизонт',
			'stats.taste.radarHint' => 'Площадь — доля жанра в библиотеке, ★ — средняя ваша оценка',
			'stats.taste.radarTitle' => 'Радар вкуса',
			'stats.taste.scoreComparisonHeader' => 'Ваша оценка · Мировая оценка',
			'stats.taste.sunkCostAdvice' => 'Учитываются брошенные тайтлы и оценки 5 и ниже.',
			'stats.taste.sunkCostCategoryHours' => ({required String category, required num hours}) => '${category}: ${hours} ч.',
			'stats.taste.sunkCostMessage' => ({required String hours, required String percent}) => '${hours} ч. (${percent}% всего времени) ушло на непонравившиеся или брошенные произведения',
			'stats.taste.sunkCostOther' => 'Остальное',
			'stats.taste.sunkCostTitle' => 'Синдром потерянного времени',
			'stats.taste.sunkCostTitlesCount' => ({required num count}) => 'тайтлов в убыточной зоне: ${count}',
			'stats.taste.traits.all_formats' => 'Все форматы',
			'stats.taste.traits.anime_focus' => 'Фокус на аниме',
			'stats.taste.traits.auteur_cinema' => 'Авторское кино',
			'stats.taste.traits.chapter_hunter' => 'Охотник за главами',
			'stats.taste.traits.complex_plotlines' => 'Сюжетные арки',
			'stats.taste.traits.cozy_vibes' => 'Уютная атмосфера',
			'stats.taste.traits.deep_immersion' => 'Глубокое погружение',
			'stats.taste.traits.depth_over_speed' => 'Глубина, а не скорость',
			'stats.taste.traits.directorial_style' => 'Режиссерский почерк',
			'stats.taste.traits.dreamer' => 'Мечтатель',
			'stats.taste.traits.eclectic_appetite' => 'Энциклопедичность',
			'stats.taste.traits.expansive_horizons' => 'Широкий горизонт',
			'stats.taste.traits.fighting_spirit' => 'Боевой дух',
			'stats.taste.traits.finisher' => 'Доводит до конца',
			'stats.taste.traits.future_genres' => 'Жанры будущего',
			'stats.taste.traits.generous_marks' => 'Высокие оценки',
			'stats.taste.traits.grim_realism' => 'Мрачный реализм',
			'stats.taste.traits.high_standards' => 'Высокие стандарты',
			'stats.taste.traits.high_tempo' => 'Высокий темп',
			'stats.taste.traits.honest_reviews' => 'Честные оценки',
			'stats.taste.traits.infinite_backlog' => 'Бесконечный бэклог',
			'stats.taste.traits.intentional_curation' => 'Осознанный выбор',
			'stats.taste.traits.interactive_focus' => 'Интерактивность',
			'stats.taste.traits.iron_focus' => 'Железный фокус',
			'stats.taste.traits.kinetic_spectacle' => 'Драйв и зрелищность',
			'stats.taste.traits.manhwa_connoisseur' => 'Знаток манхвы',
			'stats.taste.traits.mechanics_master' => 'Мастер механик',
			'stats.taste.traits.mindful_pace' => 'Спокойный темп',
			'stats.taste.traits.mindful_reading' => 'Вдумчивое чтение',
			'stats.taste.traits.no_dnf' => 'Не бросает начатое',
			'stats.taste.traits.no_genre_limits' => 'Без жанровых рамок',
			'stats.taste.traits.open_heart' => 'Открытое сердце',
			'stats.taste.traits.philosophical_nuance' => 'Философский подтекст',
			'stats.taste.traits.power_of_prose' => 'Сила слова',
			'stats.taste.traits.psychological_depth' => 'Психологизм',
			'stats.taste.traits.pure_enthusiasm' => 'Искренний восторг',
			'stats.taste.traits.rich_imagination' => 'Богатое воображение',
			'stats.taste.traits.sakuga_lover' => 'Сакуга-эстет',
			'stats.taste.traits.season_binger' => 'Запоем по сезонам',
			'stats.taste.traits.serial_enthusiast' => 'Телеман',
			'stats.taste.traits.stress_free_comfort' => 'Антистресс',
			'stats.taste.traits.studio_connoisseur' => 'Знаток студий',
			'stats.taste.traits.tech_and_space' => 'Технологии и космос',
			'stats.taste.traits.treasure_hunter' => 'Охотник за сокровищами',
			'stats.taste.traits.uncompromising_taste' => 'Неподкупный вкус',
			'stats.taste.traits.visual_language' => 'Визуальный язык',
			'stats.taste.traits.visual_pacing' => 'Визуальный темп',
			'stats.taste.traits.warmhearted_tales' => 'Доброта историй',
			'stats.taste.worldScore' => 'Мировая оценка',
			'stats.taste.yourScore' => 'Ваша оценка',
			'stats.title' => 'Статистика',
			'stats.topGenres' => 'Любимые жанры',
			'stats.totalItems' => 'Тайтлов в библиотеке',
			'stats.totalTime' => 'Всего времени',
			'stats.tsundokuVerdict' => 'Истинный дух Цундоку! Стопка запланированного внушительна — библиотека полна будущих открытий. Самое время выбрать тайтл на вечер.',
			'stats.unlocked' => 'РАЗБЛОКИРОВАНО ✓',
			'stats.unlockedCount' => ({required num count, required num percent}) => '${count} из 6 разблокировано (${percent}%)',
			'stats.dropInsightEarly' => 'Большинство дропов происходит до 20% прогресса.',
			'stats.dropInsightLate' => 'Значительная доля дропов приходится на этап после 70% прогресса.',
			'stats.dropInsightEven' => 'Дропы распределены равномерно по мере прохождения.',
			'stats.noGenresInCategory' => 'Нет данных о жанрах в этой категории',
			'statsFlow.unmeasurableDrops' => ({required num count}) => 'Прогресс неизвестен — ${count}',
			'status.all' => 'Все',
			'status.completed' => 'Завершено',
			'status.dropped' => 'Брошено',
			'status.inProgress' => 'В процессе',
			'status.label' => 'Статус',
			'status.paused' => 'Отложено',
			'status.planned' => 'В планах',
			'timeBudget.applyCustomTime' => 'Применить',
			'timeBudget.customTimePlaceholder' => 'Время…',
			'timeBudget.emptyHint' => ({required String timeLabel}) => 'За ${timeLabel} не нашлось подходящих тайтлов. Выберите больше времени или добавьте более короткие тайтлы.',
			_ => null,
		} ?? switch (path) {
			'timeBudget.emptyTitle' => 'Ничего не подошло',
			'timeBudget.filterTitle' => 'Сколько есть времени?',
			'timeBudget.options.all' => 'Все',
			'timeBudget.options.h1' => '1 ч',
			'timeBudget.options.h1_5' => '1.5 ч',
			'timeBudget.options.h2_plus' => '2 ч+',
			'timeBudget.options.m15' => '15 м',
			'timeBudget.options.m30' => '30 м',
			'timeBudget.options.m45' => '45 м',
			'timeBudget.reset' => 'Сбросить',
			'timeBudget.summary' => ({required num finishable, required num fitting}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(finishable, few: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}', many: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}', one: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}', other: 'Подходит тайтлов: ${fitting} • 🔥 Можно добить: ${finishable}', zero: 'Подходит тайтлов: ${fitting}', ), 
			'timeBudget.unitHours' => 'ч',
			'timeBudget.unitMin' => 'мин',
			'timeBudget.chipMinutes' => ({required int minutes}) => '${minutes} м',
			'timeBudget.chipHours' => ({required String hours}) => '${hours} ч',
			'timeBudget.chipHoursMinutes' => ({required int hours, required int minutes}) => '${hours}ч ${minutes}м',
			'timeBudget.movieEntire' => ({required int minutes}) => '🔥 Целиком: ${minutes} мин.',
			'timeBudget.episodesFinish' => ({required int count, required int minutes}) => '🔥 Добить финал: ${count} эп. (~${minutes} мин.)',
			'timeBudget.episodesSession' => ({required int count, required int minutes}) => 'Успеете: ${count} эп. (~${minutes} мин.)',
			'timeBudget.oneEpisode' => ({required int minutes}) => '1 эп. (~${minutes} мин.)',
			'timeBudget.pagesFinish' => ({required int count, required int minutes}) => '🔥 Дочитать до конца: ${count} стр. (~${minutes} мин.)',
			'timeBudget.pagesSession' => ({required int count}) => 'За сессию: ~${count} стр.',
			'timeBudget.chaptersFinish' => ({required int count, required int minutes}) => '🔥 Дочитать финал: ${count} гл. (~${minutes} мин.)',
			'timeBudget.chaptersSession' => ({required int count}) => 'Успеете: ~${count} гл.',
			'timeBudget.oneChapter' => ({required int minutes}) => '~1 гл. (~${minutes} мин.)',
			'timeBudget.gameSession' => ({required int minutes}) => 'Игровая сессия: ${minutes} мин.',
			'toast.actionFailed' => 'Действие не выполнено',
			'toast.close' => 'Закрыть',
			'toast.collapse' => 'Свернуть',
			'toast.descActionDone' => 'Действие выполнено успешно.',
			'toast.descAuth' => 'Токен авторизации сохранён, запросы к источнику будут выполняться от вашего аккаунта.',
			'toast.descAuthOff' => 'Привязка аккаунта отвязана, источник доступен без авторизации.',
			'toast.descCopied' => 'Значение скопировано в буфер обмена.',
			'toast.descCreated' => 'Новый элемент добавлен в библиотеку и готов к работе.',
			'toast.descDeleted' => 'Элемент удалён из библиотеки безвозвратно.',
			'toast.descNoItems' => 'Добавьте хотя бы один тайтл в библиотеку, чтобы получить рекомендацию.',
			'toast.descOpened' => 'Файл открыт в системном приложении по умолчанию.',
			'toast.descResolved' => 'Выбор применён: дубликат обработан согласно решению.',
			'toast.descRetry' => 'Проверьте подключение к серверу и повторите попытку.',
			'toast.descRevealed' => 'Папка с файлом открыта в проводнике.',
			'toast.descSaved' => 'Изменения сохранены в библиотеке и останутся после перезагрузки страницы.',
			'toast.descUpdated' => 'Данные успешно обновлены в библиотеке.',
			'toast.descValidation' => 'Проверьте введённые значения и исправьте выделенные поля.',
			'toast.expand' => 'Развернуть',
			'toast.keepStatus' => 'Не менять статус',
			'toast.ok' => 'Ок',
			'toast.statusAutoChangedDesc' => ({required String title}) => 'Прогресс по тайтлу «${title}» увеличен с 0 до 1, поэтому статус автоматически переведён в «В процессе».',
			'toast.statusAutoChangedTitle' => 'Статус изменён на «В процессе»',
			'toast.undo' => 'Откатить',
			'types.book' => 'Книга',
			'types.game' => 'Игра',
			'types.manga' => 'Манга',
			'types.movie' => 'Фильм',
			'types.tvshow' => 'Сериал',
			'views.smartMembershipHint' => 'Смарт-списки заполняются автоматически по правилам.',
			'views.allDays' => 'Все дни',
			'views.backlogSubtitle' => 'Успеть к релизу',
			'views.backlogTitle' => 'Дедлайны бэклога',
			'views.calendarAllDays' => 'Все дни',
			'views.calendarBacklogPaceEveryDays' => ({required num days, required String unit}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(days, few: 'Темп: 1 ${unit} в ${days} дня', many: 'Темп: 1 ${unit} в ${days} дней', one: 'Темп: 1 ${unit} в ${days} день', other: 'Темп: 1 ${unit} в ${days} дня', zero: 'Темп: 1 ${unit} в ${days} дней', ), 
			'views.calendarBacklogPacePerDay' => ({required String rate, required String unit}) => 'Темп: ~${rate} ${unit} в день',
			'views.calendarCategoryLabel' => 'Категория',
			'views.calendarCellModeIcons' => 'Значки',
			'views.calendarCellModePosters' => 'Обложки',
			'views.calendarCheckNow' => 'Проверить',
			'views.calendarCheckUpdatesTooltip' => 'Проверить обновления',
			'views.calendarChecking' => 'Проверка...',
			'views.calendarCurrentMonth' => 'Текущий месяц',
			'views.calendarEmptyHint' => 'Здесь появятся даты автопроверок ваших онгоингов и расписание выхода серий',
			'views.calendarEmptyTitle' => 'В этом месяце нет запланированных событий',
			'views.calendarEventKindLabel' => 'Тип события',
			'views.calendarEventsCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} события', many: '${count} событий', one: '${count} событие', other: '${count} события', zero: '${count} событий', ), 
			'views.calendarExportIcs' => 'Экспорт .ICS',
			'views.calendarExportIcsTitle' => 'Скачать календарь в формате iCalendar (Apple Calendar, Google Calendar, Thunderbird)',
			'views.calendarFilterAirDate' => 'Выход серий',
			'views.calendarFilterAll' => 'Все события',
			'views.calendarFilterAllCategories' => 'Все категории',
			'views.calendarFilterAllEvents' => 'Все события',
			'views.calendarFilterAutoRefresh' => 'Автопроверки',
			'views.calendarFilterNoAutoRefresh' => 'Без автопроверок (только релизы и серии)',
			'views.calendarFilterOnlyAirDate' => 'Выход серий',
			'views.calendarFilterOnlyAutoRefresh' => 'Только автопроверки',
			'views.calendarFilterOnlyRelease' => 'Премьеры и релизы',
			'views.calendarFilterRelease' => 'Релизы',
			'views.calendarKindCheck' => 'Проверка',
			'views.calendarKindEpisode' => 'Эпизод',
			'views.calendarKindEvent' => 'Событие',
			'views.calendarMoreEvents' => ({required num count}) => '+${count} ещё',
			'views.calendarNextMonth' => 'Следующий месяц',
			'views.calendarNoEvents' => 'Нет событий',
			'views.calendarNoEventsOnDate' => 'В этот день нет запланированных событий',
			'views.calendarPrevMonth' => 'Предыдущий месяц',
			'views.calendarReset' => 'Сбросить',
			'views.calendarSelectDay' => 'Выберите день в календаре',
			'views.calendarSubtitle' => 'Расписание выхода серий, премьер и автоматических проверок новых глав',
			'views.calendarTitle' => 'Календарь релизов и обновлений',
			'views.calendarToday' => 'Сегодня',
			'views.calendarTomorrow' => 'Завтра',
			'views.calendarViewFeed' => 'Лента ближайших',
			'views.calendarViewMonth' => 'Сетка месяца',
			'views.clearHistory' => 'Очистить историю',
			'views.confirmClearHistory' => 'Удалить события и даты текущих прохождений? Даты прошлых прохождений сохранятся.',
			'views.confirmDeleteHistoryEntry' => 'Удалить эту запись из истории?',
			'views.emptyChronicleHint' => 'Отметьте тайтлы как завершённые — они появятся здесь по годам.',
			'views.emptyChronicleTitle' => 'Хроника пуста',
			'views.filterByDate' => 'Фильтр по дате',
			'views.goalsTitle' => 'Цели и вызовы',
			'views.groupByType' => 'Группировать по типу',
			'views.historyAchievementUnlocked' => ({required String title}) => 'Достижения медиатеки ${title}',
			'views.historyCleared' => 'История очищена',
			'views.historyConfirmDeleteBtn' => 'Удалить',
			'views.historyEntryDeleted' => 'Запись удалена из истории',
			'views.historyHint' => 'Здесь отображаются даты начала и завершения из вашей медиатеки.',
			'views.historyProgressChange' => ({required String from, required String to}) => 'Прогресс: ${from} → ${to}',
			'views.historyProgressSingle' => ({required String value}) => 'Прогресс: ${value}',
			'views.historyReadChange' => ({required String from, required String to}) => 'Прочитано: ${from} → ${to}',
			'views.historyReadSingle' => ({required String value}) => 'Прочитано: ${value}',
			'views.historyScoreChange' => ({required String from, required String to}) => 'Оценка: ${from} → ${to}',
			'views.historyStatusChange' => ({required String from, required String to}) => 'Статус: ${from} → ${to}',
			'views.historyTitle' => 'История активности',
			'views.homeTitle' => 'Моя медиатека',
			'views.includeInProgress' => 'Включая начатые',
			'views.listAddTo' => 'В списки',
			'views.listAdded' => ({required String name}) => 'Добавлено в список «${name}»',
			'views.listBack' => 'Назад к спискам',
			'views.listColor' => 'Цвет',
			'views.listConfirmDelete' => ({required String name}) => 'Удалить список «${name}»? Тайтлы останутся в медиатеке.',
			'views.listConfirmDeleteBtn' => 'Удалить',
			'views.listCreate' => 'Создать список',
			'views.listCreateFirst' => 'Создать первый список',
			'views.listDelete' => 'Удалить список',
			'views.listDeleted' => 'Список удалён',
			'views.listDescription' => 'Описание',
			'views.listDescriptionPlaceholder' => 'О чём эта подборка...',
			'views.listEdit' => 'Редактировать список',
			'views.listIcon' => 'Иконка',
			'views.listLoadError' => 'Не удалось загрузить списки',
			'views.listMetaUpdated' => ({required String titles, required String date}) => '${titles} · Обновлён ${date}',
			'views.listModal.cancel' => 'Отмена',
			'views.listModal.save' => 'Сохранить',
			'views.listModal.saving' => 'Сохранение…',
			'views.listModalHint' => 'Подберите название и стиль для вашей коллекции.',
			'views.listName' => 'Название',
			'views.listNamePlaceholder' => 'Напр. Любимая фантастика',
			'views.listNew' => '+ Новый список',
			'views.listPickerEmpty' => 'Списков пока нет',
			'views.listPickerTitle' => 'Добавить в списки',
			'views.listRemoveItem' => 'Убрать из списка',
			'views.listRemoved' => ({required String name}) => 'Удалено из списка «${name}»',
			'views.listTitles' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} тайтла', many: '${count} тайтлов', one: '${count} тайтл', other: '${count} тайтла', zero: '${count} тайтлов', ), 
			'views.listTypeManual' => 'Обычный список',
			'views.listTypeSmart' => 'Умный список',
			'views.listUpdated' => 'Обновлён',
			'views.listsCreate' => '+ Создать список',
			'views.listsCreateHint' => 'Пользовательские списки пока не реализованы — раздел готовится.',
			'views.listsEmptyHint' => 'Собирайте тайтлы в тематические подборки и возвращайтесь к ним в любой момент.',
			'views.listsEmptyTitle' => 'Создайте свою первую коллекцию',
			'views.listsHint' => 'Здесь появятся ваши собственные коллекции: собранные вручную подборки, сезоны, избранное и очереди на просмотр.',
			'views.listsPresetFavorites' => 'Избранное',
			'views.listsPresetSeason' => 'Этот сезон',
			'views.listsPresetWatchlist' => 'Очередь просмотра',
			'views.listsTitle' => 'Списки',
			'views.noActivity' => 'Нет записей активности',
			'views.noActivityForDate' => 'Нет записей активности за выбранный день',
			'views.noSeasons' => 'У этого сериала пока нет сезонов.',
			'views.progressPrefix' => 'Прогресс:',
			'views.readPrefix' => 'Прочитано:',
			'views.resetDate' => 'Сбросить дату',
			'views.scaleMonths' => 'По месяцам',
			'views.scaleYears' => 'По годам',
			'views.scorePrefix' => 'Оценка:',
			'views.seasonsBack' => 'Назад',
			'views.seasonsOf' => ({required String title}) => 'Сезоны: ${title}',
			'views.smartBadge' => 'Умный',
			'views.smartCategories' => 'Типы медиа',
			'views.smartCategoryAnime' => 'Аниме',
			'views.smartCategoryBook' => 'Книги',
			'views.smartCategoryGame' => 'Игры',
			'views.smartCategoryManga' => 'Манга',
			'views.smartCategoryMovie' => 'Фильмы',
			'views.smartCategoryTvShow' => 'Сериалы',
			'views.smartCreator' => 'Студия, режиссёр или автор',
			'views.smartCreatorPlaceholder' => 'напр. Ghibli',
			'views.smartEditRules' => 'Изменить правила',
			'views.smartLimit' => 'Лимит',
			'views.smartLimitPlaceholder' => 'напр. 50',
			'views.smartMaxChapters' => 'Макс. глав',
			'views.smartMaxChaptersPlaceholder' => 'Макс. глав',
			'views.smartMaxDuration' => 'Макс. минут (фильм/серия)',
			'views.smartMaxDurationPlaceholder' => 'Макс. минут',
			'views.smartMaxEpisodes' => 'Макс. серий',
			'views.smartMaxEpisodesPlaceholder' => 'Макс. серий',
			'views.smartMaxPages' => 'Макс. страниц',
			'views.smartMaxPagesPlaceholder' => 'Макс. страниц',
			'views.smartMinExternalRating' => 'Внешний рейтинг от',
			'views.smartMinScore' => 'Личная оценка от',
			'views.smartOnlyUnrated' => 'Только без моей оценки',
			'views.smartPresetHighRated' => 'Высокий рейтинг в планах (≥ 8.0)',
			'views.smartPresetMasterpieces' => 'Шедевры (9–10 ★)',
			'views.smartPresetMovieNight' => 'Фильмы на вечер (< 100 мин)',
			'views.smartPresetShortAnime' => 'Короткое аниме (≤ 13 эп.)',
			'views.smartPresetShortBooks' => 'Быстрые книги (≤ 250 стр.)',
			'views.smartPresets' => 'Быстрые пресеты',
			'views.smartPreviewCount' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(n, few: 'Сейчас подходит: ${n} тайтла', many: 'Сейчас подходит: ${n} тайтлов', one: 'Сейчас подходит: ${n} тайтл', other: 'Сейчас подходит: ${n} тайтла', zero: 'Сейчас подходит: ${n} тайтлов', ), 
			'views.smartReleaseStatusAnnounced' => 'Анонс / Заморожен',
			'views.smartReleaseStatusAny' => 'Любой',
			'views.smartReleaseStatusFinished' => 'Выпуск завершён (Finished)',
			'views.smartReleaseStatusLabel' => 'Статус релиза произведения',
			'views.smartReleaseStatusReleasing' => 'Онгоинг (Выходит)',
			'views.smartSectionPeriod' => 'Период и авторство',
			'views.smartSectionQuality' => 'Оценки и качество',
			'views.smartSectionScope' => 'Охват библиотеки',
			'views.smartSectionSort' => 'Сортировка и лимит',
			'views.smartSectionVolumes' => 'Объёмы и ограничения',
			'views.smartSortAsc' => 'По возрастанию',
			'views.smartSortBy' => 'Сортировка',
			'views.smartSortCreatedAt' => 'По дате добавления',
			'views.smartSortDesc' => 'По убыванию',
			'views.smartSortExternalRating' => 'По рейтингу баз',
			'views.smartSortOrder' => 'Направление',
			'views.smartSortReleaseYear' => 'По году',
			'views.smartSortScore' => 'По оценке',
			'views.smartSortTitle' => 'По алфавиту',
			'views.smartStatuses' => 'Статусы',
			'views.smartUnitChapters' => 'гл.',
			'views.smartUnitEpisodes' => 'эп.',
			'views.smartUnitMinutes' => 'мин.',
			'views.smartUnitPages' => 'стр.',
			'views.smartYearFrom' => 'Год от',
			'views.smartYearTo' => 'Год до',
			'views.statusPrefix' => 'Статус:',
			'views.storageMigrate' => 'Перенести текущую базу и обложки',
			'views.storageTitle' => 'Где хранить данные?',
			'views.tabActivity' => 'Активность',
			'views.tabChronicle' => 'Хроника',
			'views.titleAdded' => 'Тайтл добавлен',
			'views.titleDeleted' => 'Тайтл удалён',
			'views.undatedCompletedTitle' => ({required num count}) => 'Завершено без точной даты (${count})',
			'views.yearAvgScore' => ({required String score}) => '★ ${score}',
			'views.yearFavorite' => ({required String title}) => 'Топ года: ${title}',
			'views.yearSummaryCount' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('ru'))(count, few: '${count} тайтла', many: '${count} тайтлов', one: '${count} тайтл', other: '${count} тайтла', zero: '${count} тайтлов', ), 
			'views.calendarInDays' => ({required int days}) => 'Через ${days} дн.',
			'views.calendarChapterUnit' => 'гл.',
			'views.calendarEpisodeUnit' => 'эп.',
			'views.calendarSeriesUnit' => 'сер.',
			'views.calendarPageUnit' => 'стр.',
			'views.calendarBacklogRemaining' => ({required int count, required String unit}) => 'Осталось ${count} ${unit}',
			'views.calendarFinishFirst' => ({required String title}) => 'Сначала: ${title}',
			'views.calendarRelease' => 'Релиз',
			'views.calendarEpisodeShort' => 'Серия',
			'views.calendarEveryDays' => ({required int days}) => 'раз в ${days} дн.',
			'views.listMaxEpisodes' => ({required int count}) => '≤${count} эп.',
			'views.listMaxDuration' => ({required int count}) => '≤${count} мин',
			'views.listMaxPages' => ({required int count}) => '≤${count} стр.',
			'views.listMaxDurationCompact' => ({required int count}) => '≤${count}м',
			_ => null,
		};
	}
}
