using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using MediaTracker.Server.Features.Settings.NavigationCategories;

namespace MediaTracker.Server.Features.Settings.UnifiedConfig;

/// <summary>
/// Генерирует settings.schema.json (JSON Schema 2020-12) рядом с settings.jsonc:
/// редакторы показывают автодополнение, перечисления и подсказки прямо в файле.
/// Печатается Utf8JsonWriter'ом — без рефлексии, полностью NativeAOT.
/// </summary>
internal static class SettingsSchemaComposer
{
    private static readonly JavaScriptEncoder Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping;

    public static string Compose()
    {
        using var buffer = new MemoryStream();
        using (var writer = new Utf8JsonWriter(buffer, new JsonWriterOptions { Indented = true, Encoder = Encoder }))
        {
            writer.WriteStartObject();
            writer.WriteString("$schema", "https://json-schema.org/draft/2020-12/schema");
            writer.WriteString("title", "Tsundoku Settings");
            writer.WriteString("description",
                "Единый файл настроек Tsundoku. Допустимы комментарии // и /* */, а также висячие запятые. " +
                "Секреты (пароль прокси, API-ключи) хранятся отдельно, в зашифрованном виде.");
            writer.WriteString("type", "object");

            writer.WriteStartObject("properties");

            writer.WritePropertyName("$schema");
            WriteStringType(writer, "Ссылка на JSON-схему для подсказок редактора.", [UnifiedSettingValues.SchemaReference]);

            WriteWindow(writer);
            WriteAppearance(writer);
            WriteStorage(writer);
            WriteNetwork(writer);
            WriteSourcesAndSearch(writer);
            WriteImportPresets(writer);
            WriteReadingAndPace(writer);
            WriteMediaDetail(writer);
            WriteLibraryView(writer);

            writer.WriteEndObject(); // properties
            writer.WriteEndObject();
        }

        return Encoding.UTF8.GetString(buffer.ToArray());
    }

    private static void WriteWindow(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("window");
        writer.WriteString("description", "Геометрия окна приложения и действие при закрытии.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteInt(writer, "width", "Ширина окна (px).", minimum: 320, maximum: 10000);
        WriteInt(writer, "height", "Высота окна (px).", minimum: 240, maximum: 10000);
        WriteNullableInt(writer, "x", "Позиция окна по горизонтали (null — решает оконный менеджер).");
        WriteNullableInt(writer, "y", "Позиция окна по вертикали (null — решает оконный менеджер).");
        WriteBool(writer, "isMaximized", "Разворачивать окно на весь экран при запуске.");
        WriteStringEnum(writer, "closeBehavior", "Действие при закрытии окна.", UnifiedSettingValues.CloseBehavior);
        writer.WriteEndObject(); // properties
        writer.WriteEndObject();
    }

    private static void WriteAppearance(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("appearance");
        writer.WriteString("description", "Язык, тема, акцент и размеры постеров каста/персонала.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteStringEnum(writer, "language", "Язык интерфейса.", UnifiedSettingValues.Language);
        WriteStringEnum(writer, "theme", "Тема оформления.", UnifiedSettingValues.Theme);
        WriteStringEnum(writer, "accentColor", "Акцентный цвет интерфейса.", UnifiedSettingValues.AccentColor);
        WriteStringEnum(writer, "appIcon", "Иконка приложения.", UnifiedSettingValues.AppIcon);
        WriteBool(writer, "quotesNotesSideBySide", "Показывать цитаты и заметки рядом.");
        WriteDouble(writer, "quotesNotesRatio", "Доля ширины панели цитат.", 0, 1);
        WriteStringEnum(writer, "defaultCastSize", "Размер постеров актёров по умолчанию.", UnifiedSettingValues.CastSize);
        WriteStringEnum(writer, "defaultStaffSize", "Размер постеров персонала по умолчанию.", UnifiedSettingValues.CastSize);
        WriteStringMap(writer, "castSizeByCategory", "Переопределения размера постеров каста по категориям.", UnifiedSettingValues.CastSize);
        WriteStringMap(writer, "staffSizeByCategory", "Переопределения размера постеров персонала по категориям.", UnifiedSettingValues.CastSize);
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteStorage(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("storage");
        writer.WriteString("description", "Расположение каталога данных приложения.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteStringEnum(writer, "mode", "Режим хранилища.", UnifiedSettingValues.StorageMode);
        writer.WriteStartObject("customPath");
        writer.WriteString("description", "Каталог данных для режима \"custom\".");
        WriteTypeUnion(writer, "string", "null");
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteNetwork(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("network");
        writer.WriteString("description",
            "Прокси для внешних источников. Пароль прокси и API-ключи в файле не хранятся — только зашифрованными в каталоге данных.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteBool(writer, "proxyEnabled", "Проксировать выбранные источники.");
        writer.WriteStartObject("proxyUrl");
        writer.WriteString("description", "Адрес прокси: http(s):// или socks5(h)://host:port.");
        writer.WriteString("type", "string");
        writer.WriteString("format", "uri");
        writer.WriteEndObject();
        writer.WriteStartObject("proxyUsername");
        writer.WriteString("description", "Логин прокси (пароль — только в зашифрованном хранилище).");
        WriteTypeUnion(writer, "string", "null");
        writer.WriteEndObject();
        WriteStringArray(writer, "proxiedSources", "ID источников, ходящих через прокси.");
        WriteStringEnum(writer, "authRequirementMode", "Режим требования API-токена по IP клиента.", UnifiedSettingValues.AuthRequirementMode);
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteSourcesAndSearch(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("sourcesAndSearch");
        writer.WriteString("description", "Порядок категорий, вынесенные подкатегории и приоритеты источников.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteStringArray(writer, "categoryOrder",
            "Порядок категорий в сайдбаре и в сводном поиске «Все»: anime, movie, tvshow, manga, game, book.");
        writer.WritePropertyName("promotedSubcategories");
        WritePromotedSubcategoryArray(writer);
        writer.WriteStartObject("autoExternalSearch");
        writer.WriteString("description", "Автоматический внешний поиск при отсутствии совпадений в медиатеке.");
        WriteTypeUnion(writer, "boolean", "null");
        writer.WriteEndObject();
        writer.WriteStartObject("searchAliases");
        writer.WriteString("description", "Список алиасов поиска. Без поля используются стандартные алиасы.");
        WriteTypeUnion(writer, "array", "null");
        writer.WriteStartObject("items");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        writer.WriteStartObject("alias");
        writer.WriteString("type", "string");
        writer.WriteNumber("minLength", 1);
        writer.WriteEndObject();
        writer.WriteStartObject("target");
        writer.WriteString("type", "string");
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteStartArray("required");
        writer.WriteStringValue("alias");
        writer.WriteStringValue("target");
        writer.WriteEndArray();
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteStartObject("enabledSources");
        writer.WriteString("description", "Включённые источники: false — источник отключён в поиске и агрегации.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("additionalProperties");
        writer.WriteString("type", "boolean");
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteStartObject("sourcePriorities");
        writer.WriteString("description", "Порядок обхода источников для каждого типа медиа (anime, movie, …).");
        writer.WriteString("type", "object");
        writer.WriteStartObject("additionalProperties");
        writer.WriteString("type", "array");
        writer.WriteStartObject("items");
        writer.WriteString("type", "string");
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteEndObject(); // properties
        writer.WriteEndObject();
    }

    private static void WritePromotedSubcategoryArray(Utf8JsonWriter writer)
    {
        writer.WriteStartObject();
        writer.WriteString("description", "Вынесенные подкатегории сайдбара (комиксы, ранобэ, пользовательские).");
        writer.WriteString("type", "array");
        writer.WriteStartObject("items");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        writer.WriteStartObject("id");
        writer.WriteString("description", "Slug категории (a-z, 0-9, «-»).");
        writer.WriteString("type", "string");
        writer.WriteString("pattern", "^[a-z0-9-]{2,40}$");
        writer.WriteEndObject();
        writer.WriteStartObject("label");
        writer.WriteString("description", "Отображаемое название.");
        writer.WriteString("type", "string");
        writer.WriteNumber("maxLength", 64);
        writer.WriteEndObject();
        writer.WriteStartObject("icon");
        writer.WriteString("description", "Имя иконки из набора фронтенда.");
        writer.WriteString("type", "string");
        writer.WriteEndObject();
        writer.WritePropertyName("parentType");
        WriteStringType(writer, "Родительский тип медиа.", PromotedSubcategory.KnownParents);
        writer.WritePropertyName("matchKind");
        WriteStringType(writer, "Способ сопоставления.", PromotedMatchKind.All);
        writer.WriteStartObject("matchValue");
        writer.WriteString("description", "Значение для сопоставления элементов библиотеки.");
        writer.WriteString("type", "string");
        writer.WriteNumber("maxLength", 120);
        writer.WriteEndObject();
        writer.WriteEndObject(); // properties
        WriteRequired(writer, "id", "label", "parentType", "matchKind", "matchValue");
        writer.WriteEndObject(); // items
        writer.WriteEndObject();
    }

    private static void WriteImportPresets(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("importPresets");
        writer.WriteString("description",
            "Пресеты импорта по провайдерам (anilist, mangalib, mal, shikimori, letterboxd, goodreads, steam, anixart, custom).");
        writer.WriteString("type", "object");
        writer.WriteStartObject("additionalProperties");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteStringEnum(writer, "mode", "Способ импорта: по профилю, из файла или сборщиком MangaLib.", UnifiedSettingValues.ImportMode);
        writer.WriteStartObject("lastUsername");
        writer.WriteString("description", "Логин профиля, импортированного в последний раз.");
        WriteTypeUnion(writer, "string", "null");
        writer.WriteEndObject();
        WriteStringArray(writer, "selectedLists", "Выбранные списки провайдера (статусы, полки).");
        WriteStringArray(writer, "selectedSites", "Выбранные сайты экосистемы (для MangaLib/SocialLib).");
        WriteBool(writer, "skipDuplicates", "Пропускать уже имеющиеся в библиотеке тайтлы.");
        WriteBool(writer, "addToList", "Добавлять импортированные тайтлы в список.");
        writer.WriteStartObject("targetListId");
        writer.WriteString("description", "ID списка-приёмника, если импорт добавлял тайтлы в список.");
        WriteTypeUnion(writer, "string", "null");
        writer.WriteEndObject();
        writer.WriteStartObject("includeCustomFolders");
        writer.WriteString("description", "MangaLib: заходить и в пользовательские папки.");
        WriteTypeUnion(writer, "boolean", "null");
        writer.WriteEndObject();
        writer.WriteStartObject("syncAchievements");
        writer.WriteString("description", "Steam: синхронизировать достижения после импорта.");
        WriteTypeUnion(writer, "boolean", "null");
        writer.WriteEndObject();
        writer.WriteStartObject("skipShortSessions");
        writer.WriteString("description", "Steam: не учитывать сессии короче двух часов.");
        WriteTypeUnion(writer, "boolean", "null");
        writer.WriteEndObject();
        writer.WriteEndObject(); // properties
        writer.WriteEndObject(); // additionalProperties
        writer.WriteEndObject();
    }

    private static void WriteReadingAndPace(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("readingAndPace");
        writer.WriteString("description", "Скорость чтения и шаги прогресса по умолчанию.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteDouble(writer, "bookMinutesPerPage", "Минут на страницу книги.", 0.2, 10.0);
        WriteDouble(writer, "mangaMinutesPerChapter", "Минут на главу манги.", 0.5, 30.0);
        WriteDouble(writer, "novelMinutesPerChapter", "Минут на главу ранобэ.", 0.5, 30.0);
        WriteDouble(writer, "comicsMinutesPerChapter", "Минут на главу комикса.", 0.5, 30.0);
        WriteInt(writer, "defaultEpisodePace", "Шаг эпизодов по умолчанию.", minimum: 1, maximum: 100);
        WriteInt(writer, "defaultChapterPace", "Шаг глав по умолчанию.", minimum: 1, maximum: 100);
        WriteInt(writer, "defaultPagePace", "Шаг страниц по умолчанию.", minimum: 1, maximum: 500);
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteMediaDetail(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("mediaDetail");
        writer.WriteString("description", "Избранная озвучка и период автообновления метаданных.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        WriteStringListMap(writer, "voiceFavorites", "Избранные студии озвучки / форматы чтения по категориям.");
        WriteStringListMap(writer, "customVoiceOptions", "Введённые пользователем варианты озвучки / форматов.");
        WriteInt(writer, "autoRefreshIntervalDays", "Базовый интервал автообновления метаданных (дни).", minimum: 1, maximum: 60);
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteLibraryView(Utf8JsonWriter writer)
    {
        writer.WriteStartObject("libraryView");
        writer.WriteString("description", "Сортировка, группировка и компоновка библиотеки.");
        writer.WriteString("type", "object");
        writer.WriteStartObject("properties");
        writer.WriteStartObject("defaultSort");
        writer.WriteString("description",
            "Сортировка по умолчанию: свободный слаг клиента (updatedAt, newest, updated, rating, title, …).");
        writer.WriteString("type", "string");
        writer.WriteString("pattern", "^[a-z0-9_-]{1,32}$");
        writer.WriteEndObject();
        WriteBool(writer, "sortDescending", "Сортировать по убыванию.");
        writer.WriteStartObject("defaultGroupBy");
        writer.WriteString("description", "Группировка по умолчанию: свободный слаг клиента (status, type, none, …).");
        writer.WriteString("type", "string");
        writer.WriteString("pattern", "^[a-z0-9_-]{1,32}$");
        writer.WriteEndObject();
        WriteBool(writer, "homeClampRows", "Ограничивать ряды полок на главном экране.");
        WriteStringArray(writer, "statusGroupOrder", "Порядок групп статусов библиотеки.");
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    // ── Примитивы схемы ──

    /// <summary>Печатает объединение типов JSON Schema: "type": ["string", "null"].</summary>
    private static void WriteTypeUnion(Utf8JsonWriter writer, params string[] types)
    {
        writer.WritePropertyName("type");
        writer.WriteStartArray();
        foreach (var type in types)
        {
            writer.WriteStringValue(type);
        }

        writer.WriteEndArray();
    }

    private static void WriteStringType(Utf8JsonWriter writer, string description, string[] values)
    {
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "string");
        writer.WriteStartArray("enum");
        foreach (var value in values)
        {
            writer.WriteStringValue(value);
        }

        writer.WriteEndArray();
        writer.WriteEndObject();
    }

    private static void WriteStringEnum(Utf8JsonWriter writer, string name, string description, string[] values)
    {
        writer.WritePropertyName(name);
        WriteStringType(writer, description, values);
    }

    private static void WriteStringArray(Utf8JsonWriter writer, string name, string description)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "array");
        writer.WriteStartObject("items");
        writer.WriteString("type", "string");
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteStringMap(Utf8JsonWriter writer, string name, string description, string[] allowedValues)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "object");
        writer.WritePropertyName("additionalProperties");
        WriteStringType(writer, string.Empty, allowedValues);
        writer.WriteEndObject();
    }

    private static void WriteStringListMap(Utf8JsonWriter writer, string name, string description)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "object");
        writer.WriteStartObject("additionalProperties");
        writer.WriteString("type", "array");
        writer.WriteStartObject("items");
        writer.WriteString("type", "string");
        writer.WriteEndObject();
        writer.WriteEndObject();
        writer.WriteEndObject();
    }

    private static void WriteBool(Utf8JsonWriter writer, string name, string description)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "boolean");
        writer.WriteEndObject();
    }

    private static void WriteInt(Utf8JsonWriter writer, string name, string description, double? minimum = null, double? maximum = null)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "integer");
        if (minimum is { } min)
        {
            writer.WriteNumber("minimum", min);
        }

        if (maximum is { } max)
        {
            writer.WriteNumber("maximum", max);
        }

        writer.WriteEndObject();
    }

    private static void WriteNullableInt(Utf8JsonWriter writer, string name, string description)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        WriteTypeUnion(writer, "integer", "null");
        writer.WriteEndObject();
    }

    private static void WriteDouble(Utf8JsonWriter writer, string name, string description, double minimum, double maximum)
    {
        writer.WritePropertyName(name);
        writer.WriteStartObject();
        writer.WriteString("description", description);
        writer.WriteString("type", "number");
        writer.WriteNumber("minimum", minimum);
        writer.WriteNumber("maximum", maximum);
        writer.WriteEndObject();
    }

    private static void WriteRequired(Utf8JsonWriter writer, params string[] names)
    {
        writer.WriteStartArray("required");
        foreach (var name in names)
        {
            writer.WriteStringValue(name);
        }

        writer.WriteEndArray();
    }
}
