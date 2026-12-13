using System.Buffers;
using System.Globalization;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization.Metadata;

namespace MediaTracker.Server.Features.Settings.UnifiedConfig;

/// <summary>
/// Печатает <see cref="TsundokuSettingsConfig"/> в человекочитаемый JSONC с русскими
/// комментариями-заголовками секций. Вызывается при каждой записи settings.jsonc
/// (сохранение из UI, импорт, первичная миграция), поэтому файл остаётся
/// комментированным независимо от того, кто его перезаписал последним.
/// Строковые значения экранируются <see cref="JavaScriptEncoder.UnsafeRelaxedJsonEscaping"/>,
/// чтобы кириллица и пути оставались читаемыми, а структурированные значения
/// (словари, пресеты, подкатегории) сериализуются source-gen контекстом и
/// переотступаются — ни одной рефлексии, полностью NativeAOT.
/// </summary>
internal static class SettingsJsoncComposer
{
    private const string SectionPrefix = "    // ─── ";
    private const string SectionSuffix = " ────────────────────────────────────────────────────────";
    private static readonly JavaScriptEncoder Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping;

    public static string Compose(TsundokuSettingsConfig config)
    {
        var window = config.Window ?? new WindowSettings();
        var appearance = config.Appearance ?? new AppearanceSettings();
        var storage = config.Storage ?? new StorageSettings();
        var network = config.Network ?? new NetworkSettings();
        var sources = config.SourcesAndSearch ?? new SourcesAndSearchSettings();
        var pace = config.ReadingAndPace ?? new ReadingAndPaceSettings();
        var detail = config.MediaDetail ?? new MediaDetailSettings();
        var view = config.LibraryView ?? new LibraryViewSettings();

        var sb = new StringBuilder(4096);
        sb.AppendLine(Header);

        sb.AppendLine("{");
        sb.AppendLine("    \"$schema\": " + Quote(config.Schema ?? UnifiedSettingValues.SchemaReference) + ',');

        Section(sb, "Окно приложения");
        sb.AppendLine("    \"window\": {");
        sb.AppendLine("        // Размер окна по умолчанию (px).");
        sb.AppendLine("        \"width\": " + Num(window.Width) + ',');
        sb.AppendLine("        \"height\": " + Num(window.Height) + ',');
        sb.AppendLine("        // Позиция окна на экране; null — решает оконный менеджер.");
        sb.AppendLine("        \"x\": " + NullableInt(window.X) + ',');
        sb.AppendLine("        \"y\": " + NullableInt(window.Y) + ',');
        sb.AppendLine("        // Разворачивать окно на весь экран при запуске.");
        sb.AppendLine("        \"isMaximized\": " + Flag(window.IsMaximized) + ',');
        sb.AppendLine("        // Действие при закрытии окна: \"ask\" (спрашивать) | \"tray\" (свернуть в трей) | \"exit\" (завершить).");
        sb.AppendLine("        \"closeBehavior\": " + Quote(window.CloseBehavior));
        sb.AppendLine("    },");

        Section(sb, "Внешний вид");
        sb.AppendLine("    \"appearance\": {");
        sb.AppendLine("        // Язык интерфейса: \"ru\" | \"en\".");
        sb.AppendLine("        \"language\": " + Quote(appearance.Language) + ',');
        sb.AppendLine("        // Тема оформления: \"obsidian\".");
        sb.AppendLine("        \"theme\": " + Quote(appearance.Theme) + ',');
        sb.AppendLine("        // Акцентный цвет интерфейса.");
        sb.AppendLine("        \"accentColor\": " + Quote(appearance.AccentColor) + ',');
        sb.AppendLine("        // Иконка приложения: \"default\" | \"alt\".");
        sb.AppendLine("        \"appIcon\": " + Quote(appearance.AppIcon) + ',');
        sb.AppendLine("        // Цитаты и заметки рядом; доля ширины панели цитат от 0 до 1.");
        sb.AppendLine("        \"quotesNotesSideBySide\": " + Flag(appearance.QuotesNotesSideBySide) + ',');
        sb.AppendLine("        \"quotesNotesRatio\": " + Fraction(appearance.QuotesNotesRatio) + ',');
        sb.AppendLine("        // Размер постеров актёров и персонала по умолчанию: \"large\" | \"compact\".");
        sb.AppendLine("        \"defaultCastSize\": " + Quote(appearance.DefaultCastSize) + ',');
        sb.AppendLine("        \"defaultStaffSize\": " + Quote(appearance.DefaultStaffSize) + ',');
        sb.AppendLine("        // Переопределения размера постеров по категориям, например: \"anime\": \"compact\".");
        sb.AppendLine("        \"castSizeByCategory\": " + Indent(appearance.CastSizeByCategory, 8) + ',');
        sb.AppendLine("        \"staffSizeByCategory\": " + Indent(appearance.StaffSizeByCategory, 8));
        sb.AppendLine("    },");

        Section(sb, "Хранилище");
        sb.AppendLine("    \"storage\": {");
        sb.AppendLine("        // Где лежат данные: \"default\" (профиль ОС) | \"portable\" (рядом с программой) | \"custom\" (customPath).");
        sb.AppendLine("        \"mode\": " + Quote(storage.Mode) + ',');
        sb.AppendLine("        // Каталог данных для режима \"custom\".");
        sb.AppendLine("        \"customPath\": " + (storage.CustomPath is null ? "null" : Quote(storage.CustomPath)));
        sb.AppendLine("    },");

        Section(sb, "Сеть и прокси");
        sb.AppendLine("    \"network\": {");
        sb.AppendLine("        // Проксировать выбранные внешние источники (пароль хранится отдельно, зашифрованным).");
        sb.AppendLine("        \"proxyEnabled\": " + Flag(network.ProxyEnabled) + ',');
        sb.AppendLine("        // Адрес прокси: http(s):// или socks5(h)://host:port.");
        sb.AppendLine("        \"proxyUrl\": " + Quote(network.ProxyUrl) + ',');
        sb.AppendLine("        \"proxyUsername\": " + (network.ProxyUsername is null ? "null" : Quote(network.ProxyUsername)) + ',');
        sb.AppendLine("        // ID источников, ходящих через прокси.");
        sb.AppendLine("        \"proxiedSources\": " + InlineStringArray(network.ProxiedSources) + ',');
        sb.AppendLine("        // Режим требования API-токена: \"disabled\" | \"public_ip_only\" | \"external_only\" | \"always\".");
        sb.AppendLine("        \"authRequirementMode\": " + Quote(network.AuthRequirementMode));
        sb.AppendLine("    },");

        Section(sb, "Источники и поиск");
        sb.AppendLine("    \"sourcesAndSearch\": {");
        sb.AppendLine("        // Порядок категорий в сайдбаре и в сводном поиске «Все».");
        sb.AppendLine("        \"categoryOrder\": " + InlineStringArray(sources.CategoryOrder) + ',');
        sb.AppendLine("        // Вынесенные подкатегории сайдбара (комиксы, ранобэ, пользовательские).");
        sb.AppendLine("        \"promotedSubcategories\": " + Indent(sources.PromotedSubcategories, 8) + ',');
        sb.AppendLine("        // Включённые источники: false — источник отключён.");
        sb.AppendLine("        \"enabledSources\": " + Indent(sources.EnabledSources, 8) + ',');
        sb.AppendLine("        // Порядок обхода источников для каждого типа медиа.");
        sb.Append("        \"sourcePriorities\": " + Indent(sources.SourcePriorities, 8));
        if (sources.SearchAliases is { } aliases)
        {
            sb.AppendLine(",");
            sb.AppendLine("        // Алиасы команд: alias — написание, target — категория или источник.");
            sb.Append("        \"searchAliases\": " +
                Indent(aliases, UnifiedSettingsJsonContext.Default.ListSearchAliasSetting, 8));
        }
        if (sources.AutoExternalSearch is { } autoExternal)
        {
            sb.AppendLine(",");
            sb.AppendLine("        // Автоматический внешний поиск, если в медиатеке нет совпадений.");
            sb.Append("        \"autoExternalSearch\": " + (autoExternal ? "true" : "false"));
        }
        sb.AppendLine();
        sb.AppendLine("    },");

        sb.AppendLine();
        sb.AppendLine("    // ─── Пресеты импорта ──────────────────────────────────────────────────");
        sb.AppendLine("    // Ключ — провайдер: anilist, mangalib, mal, shikimori, letterboxd, goodreads, steam, anixart, custom.");
        sb.AppendLine("    // mode: \"profile\" — импорт по логину, \"file\" — импорт файла, \"collector\" — сборщик MangaLib.");
        sb.AppendLine("    \"importPresets\": " + Indent(config.ImportPresets, 4) + ',');

        Section(sb, "Чтение и темпы прогресса");
        sb.AppendLine("    \"readingAndPace\": {");
        sb.AppendLine("        // Минут на страницу книги.");
        sb.AppendLine("        \"bookMinutesPerPage\": " + Fraction(pace.BookMinutesPerPage) + ',');
        sb.AppendLine("        // Минут на главу манги / ранобэ / комикса.");
        sb.AppendLine("        \"mangaMinutesPerChapter\": " + Fraction(pace.MangaMinutesPerChapter) + ',');
        sb.AppendLine("        \"novelMinutesPerChapter\": " + Fraction(pace.NovelMinutesPerChapter) + ',');
        sb.AppendLine("        \"comicsMinutesPerChapter\": " + Fraction(pace.ComicsMinutesPerChapter) + ',');
        sb.AppendLine("        // Шаги прогресса по умолчанию в деталях тайтла.");
        sb.AppendLine("        \"defaultEpisodePace\": " + Num(pace.DefaultEpisodePace) + ',');
        sb.AppendLine("        \"defaultChapterPace\": " + Num(pace.DefaultChapterPace) + ',');
        sb.AppendLine("        \"defaultPagePace\": " + Num(pace.DefaultPagePace));
        sb.AppendLine("    },");

        Section(sb, "Детали тайтла");
        sb.AppendLine("    \"mediaDetail\": {");
        sb.AppendLine("        // Избранные студии озвучки / форматы чтения по категориям.");
        sb.AppendLine("        \"voiceFavorites\": " + Indent(detail.VoiceFavorites, 8) + ',');
        sb.AppendLine("        // Введённые пользователем варианты озвучки / форматов.");
        sb.AppendLine("        \"customVoiceOptions\": " + Indent(detail.CustomVoiceOptions, 8) + ',');
        sb.AppendLine("        // Базовый интервал автообновления метаданных (дни).");
        sb.AppendLine("        \"autoRefreshIntervalDays\": " + Num(detail.AutoRefreshIntervalDays));
        sb.AppendLine("    },");

        Section(sb, "Вид библиотеки");
        sb.AppendLine("    \"libraryView\": {");
        sb.AppendLine("        // Сортировка по умолчанию: \"updatedAt\" | \"title\" | \"score\" | \"progress\" | \"releaseYear\".");
        sb.AppendLine("        \"defaultSort\": " + Quote(view.DefaultSort) + ',');
        sb.AppendLine("        \"sortDescending\": " + Flag(view.SortDescending) + ',');
        sb.AppendLine("        // Группировка по умолчанию: \"status\" | \"type\" | \"none\".");
        sb.AppendLine("        \"defaultGroupBy\": " + Quote(view.DefaultGroupBy) + ',');
        sb.AppendLine("        // Ограничивать ряды полок на главном экране.");
        sb.Append("        \"homeClampRows\": " + Flag(view.HomeClampRows));
        if (view.SortPriorities is { } priorities)
        {
            sb.AppendLine(",");
            sb.Append("        \"sortPriorities\": " +
                Indent(priorities, UnifiedSettingsJsonContext.Default.ListSortPriorityRuleSetting, 8));
        }
        if (view.StatusGroupOrder is { } order)
        {
            sb.AppendLine(",");
            sb.Append("        \"statusGroupOrder\": " + Indent(order, 8));
        }
        sb.AppendLine();
        sb.AppendLine("    }");

        sb.AppendLine("}");
        return sb.ToString();
    }

    private const string Header = """
        // ─────────────────────────────────────────────────────────────────────────────
        // Tsundoku — единый файл настроек (JSONC).
        //
        // Допустимы комментарии «//» и «/* … */», а также висячие запятые.
        // Файл можно править в любом редакторе: сервер подхватывает изменения на лету
        // (debounce ~300 мс). Поле "$schema" включает автодополнение и подсказки в
        // VS Code / Rider — файл settings.schema.json создаётся автоматически.
        //
        // Секреты (пароль прокси, API-ключи источников) в этом файле не хранятся —
        // только в зашифрованном виде в каталоге данных.
        // ─────────────────────────────────────────────────────────────────────────────
        """;

    private static void Section(StringBuilder sb, string title)
    {
        sb.AppendLine();
        sb.AppendLine(SectionPrefix + title + SectionSuffix);
    }

    /// <summary>Строка в кавычках с экранированием, безопасным для локального конфига.</summary>
    private static string Quote(string? value) =>
        "\"" + JsonEncodedText.Encode(value ?? string.Empty, Encoder).ToString() + "\"";

    private static string Num(int value) => value.ToString(CultureInfo.InvariantCulture);

    private static string Flag(bool value) => value ? "true" : "false";

    private static string NullableInt(int? value) =>
        value?.ToString(CultureInfo.InvariantCulture) ?? "null";

    /// <summary>Дробные числа без локали: «1.5», «6.0» — стабильный round-trip и читаемость.</summary>
    internal static string Fraction(double value) => value.ToString("0.0###", CultureInfo.InvariantCulture);

    private static string InlineStringArray(IEnumerable<string>? items)
    {
        if (items is null)
        {
            return "[]";
        }

        var quoted = items
            .Where(item => !string.IsNullOrWhiteSpace(item))
            .Select(item => Quote(item.Trim()));
        return "[" + string.Join(", ", quoted) + "]";
    }

    /// <summary>
    /// Сериализует значение source-gen контекстом и переотступает его под текущий уровень:
    /// пустые коллекции остаются компактными («{}», «[]»), непустые печатаются построчно.
    /// </summary>
    private static string Indent<T>(T value, JsonTypeInfo<T> typeInfo, int indent)
    {
        var compact = JsonSerializer.Serialize(value, typeInfo);
        using var document = JsonDocument.Parse(compact);
        var buffer = new ArrayBufferWriter<byte>(compact.Length * 2);
        using (var writer = new Utf8JsonWriter(buffer, new JsonWriterOptions { Indented = true, Encoder = Encoder }))
        {
            document.WriteTo(writer);
        }

        var text = Encoding.UTF8.GetString(buffer.WrittenSpan);
        if (text.IndexOf('\n') < 0)
        {
            return text;
        }

        return text.Replace("\n", "\n" + new string(' ', indent));
    }

    private static string Indent(Dictionary<string, string> value, int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.DictionaryStringString, indent);

    private static string Indent(Dictionary<string, bool> value, int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.DictionaryStringBoolean, indent);

    private static string Indent(Dictionary<string, List<string>> value, int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.DictionaryStringListString, indent);

    private static string Indent(Dictionary<string, ProviderImportPreset> value, int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.DictionaryStringProviderImportPreset, indent);

    private static string Indent(List<string> value, int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.ListString, indent);

    private static string Indent(
        List<MediaTracker.Server.Features.Settings.NavigationCategories.PromotedSubcategory> value,
        int indent) =>
        Indent(value, UnifiedSettingsJsonContext.Default.ListPromotedSubcategory, indent);
}
