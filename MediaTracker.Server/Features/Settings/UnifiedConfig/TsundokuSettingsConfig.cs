using System.Text.Json;
using System.Text.Json.Serialization;
using MediaTracker.Server.Features.Settings.NavigationCategories;

namespace MediaTracker.Server.Features.Settings.UnifiedConfig;

/// <summary>
/// Единая типизированная модель настроек Tsundoku, сериализуемая в человекочитаемый
/// <c>settings.jsonc</c> в каталоге данных. JSONC: допускает <c>//</c> и
/// <c>/* */</c> комментарии и висячие запятые — читается через
/// <see cref="UnifiedSettingsJsonContext"/> (ReadCommentHandling = Skip,
/// AllowTrailingCommas = true) и записывается композером
/// <see cref="SettingsJsoncComposer"/>, который восстанавливает русские
/// комментарии секций после каждого сохранения из UI.
/// Секреты (пароль прокси, API-ключи источников) в файл не попадают: они остаются
/// в зашифрованном хранилище <c>EncryptionService</c>.
/// Все типы модели зарегистрированы в <c>AppJsonSerializerContext</c> — 100% NativeAOT.
/// </summary>
public sealed class TsundokuSettingsConfig
{
    /// <summary>Ссылка на JSON-схему для автодополнения в редакторе (VS Code / Rider).</summary>
    [JsonPropertyName("$schema")]
    public string Schema { get; set; } = "./settings.schema.json";

    public WindowSettings Window { get; set; } = new();

    public AppearanceSettings Appearance { get; set; } = new();

    public StorageSettings Storage { get; set; } = new();

    public NetworkSettings Network { get; set; } = new();

    public SourcesAndSearchSettings SourcesAndSearch { get; set; } = new();

    /// <summary>Пресеты импорта по каждому провайдеру (anilist, mangalib, mal, …).</summary>
    public Dictionary<string, ProviderImportPreset> ImportPresets { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    public ReadingAndPaceSettings ReadingAndPace { get; set; } = new();

    public MediaDetailSettings MediaDetail { get; set; } = new();

    public LibraryViewSettings LibraryView { get; set; } = new();

    /// <summary>
    /// Глубокая копия через исходно-генерированный JSON (NativeAOT-безопасно): PATCH
    /// применяет изменения к копии, чтобы невалидный патч не успел испортить живой снимок.
    /// </summary>
    public TsundokuSettingsConfig Clone() =>
        JsonSerializer.Deserialize(
            JsonSerializer.Serialize(this, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig),
            UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig) ?? new TsundokuSettingsConfig();

    /// <summary>Возвращает копию с заменой секций, переданных в патче (null = секция не тронута).</summary>
    public TsundokuSettingsConfig ApplyPatch(UnifiedSettingsPatch patch)
    {
        var merged = Clone();
        if (patch.Window is not null) merged.Window = patch.Window;
        if (patch.Appearance is not null) merged.Appearance = patch.Appearance;
        if (patch.Storage is not null) merged.Storage = patch.Storage;
        if (patch.Network is not null) merged.Network = patch.Network;
        if (patch.SourcesAndSearch is not null) merged.SourcesAndSearch = patch.SourcesAndSearch;
        if (patch.ImportPresets is not null)
        {
            merged.ImportPresets = new Dictionary<string, ProviderImportPreset>(
                patch.ImportPresets, StringComparer.OrdinalIgnoreCase);
        }

        if (patch.ReadingAndPace is not null) merged.ReadingAndPace = patch.ReadingAndPace;
        if (patch.MediaDetail is not null) merged.MediaDetail = patch.MediaDetail;
        if (patch.LibraryView is not null) merged.LibraryView = patch.LibraryView;
        return merged;
    }
}

/// <summary>Геометрия окна приложения и действие при закрытии.</summary>
public sealed class WindowSettings
{
    public int Width { get; set; } = 1440;
    public int Height { get; set; } = 900;

    /// <summary>null = позицию выбирает оконный менеджер.</summary>
    public int? X { get; set; }
    public int? Y { get; set; }

    public bool IsMaximized { get; set; }

    /// <summary>"ask" | "tray" | "exit".</summary>
    public string CloseBehavior { get; set; } = "ask";
}

/// <summary>Язык, тема, акцент, иконка и размеры постеров каста/персонала.</summary>
public sealed class AppearanceSettings
{
    public string Language { get; set; } = "ru";
    public string Theme { get; set; } = "obsidian";
    public string AccentColor { get; set; } = "indigo";
    public string AppIcon { get; set; } = "default";
    public bool QuotesNotesSideBySide { get; set; } = true;
    public double QuotesNotesRatio { get; set; } = 0.5;
    public string DefaultCastSize { get; set; } = "large";
    public string DefaultStaffSize { get; set; } = "large";

    /// <summary>Переопределения размера постеров каста по категориям ("anime" → "compact").</summary>
    public Dictionary<string, string> CastSizeByCategory { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    public Dictionary<string, string> StaffSizeByCategory { get; set; } = new(StringComparer.OrdinalIgnoreCase);
}

/// <summary>Режим хранилища: зеркало секции storage-config.json.</summary>
public sealed class StorageSettings
{
    /// <summary>"default" | "portable" | "custom".</summary>
    public string Mode { get; set; } = "default";
    public string? CustomPath { get; set; }
}

/// <summary>
/// Сетевые настройки. Пароль прокси и API-ключи источников здесь не хранятся —
/// только шифротекстом в отдельном хранилище.
/// </summary>
public sealed class NetworkSettings
{
    public bool ProxyEnabled { get; set; }
    public string ProxyUrl { get; set; } = string.Empty;
    public string? ProxyUsername { get; set; }

    /// <summary>Какие источники ходят через прокси.</summary>
    public List<string> ProxiedSources { get; set; } = [];

    /// <summary>Режим требования API-токена: "disabled" | "public_ip_only" | "external_only" | "always".</summary>
    public string AuthRequirementMode { get; set; } = "public_ip_only";
}

/// <summary>Порядок категорий, вынесенные подкатегории и приоритеты источников.</summary>
public sealed class SourcesAndSearchSettings
{
    /// <summary>Порядок категорий в сайдбаре и в поиске «Все».</summary>
    public List<string> CategoryOrder { get; set; } =
        ["anime", "movie", "tvshow", "manga", "game", "book"];

    /// <summary>Вынесенные подкатегории сайдбара (комиксы, ранобэ, пользовательские).</summary>
    public List<PromotedSubcategory> PromotedSubcategories { get; set; } = [];

    /// <summary>Какие источники включены (true) / выключены (false).</summary>
    public Dictionary<string, bool> EnabledSources { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Приоритеты источников по каждому типу медиа.</summary>
    public Dictionary<string, List<string>> SourcePriorities { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Null uses built-in aliases. An empty list turns off all aliases.</summary>
    public List<SearchAliasSetting>? SearchAliases { get; set; }
    public bool? AutoExternalSearch { get; set; }
}

public sealed record SearchAliasSetting(string Alias, string Target);

/// <summary>Пресет импорта одного провайдера: как пользователь импортировал библиотеку в последний раз.</summary>
public sealed class ProviderImportPreset
{
    /// <summary>"profile" (импорт по логину) | "file" (импорт выгрузки) | "collector" (сборщик MangaLib).</summary>
    public string Mode { get; set; } = "profile";

    public string? LastUsername { get; set; }

    /// <summary>Какие списки выбраны у этого провайдера (например статусы AniList).</summary>
    public List<string> SelectedLists { get; set; } = [];

    /// <summary>Выбранные сайты экосистемы для MangaLib (id сайтов SocialLib).</summary>
    public List<string> SelectedSites { get; set; } = [];

    public bool SkipDuplicates { get; set; }

    /// <summary>Добавлять импортированные тайтлы в список.</summary>
    public bool AddToList { get; set; }

    public string? TargetListId { get; set; }

    /// <summary>MangaLib: заходить и в пользовательские папки, а не только в стандартные статусы.</summary>
    public bool? IncludeCustomFolders { get; set; }

    /// <summary>Steam: синхронизировать достижения после импорта.</summary>
    public bool? SyncAchievements { get; set; }

    /// <summary>Steam: не учитывать сессии короче двух часов.</summary>
    public bool? SkipShortSessions { get; set; }
}

/// <summary>Скорость чтения и темпы по умолчанию для степперов прогресса.</summary>
public sealed class ReadingAndPaceSettings
{
    public double BookMinutesPerPage { get; set; } = 1.5;
    public double MangaMinutesPerChapter { get; set; } = 6.0;
    public double NovelMinutesPerChapter { get; set; } = 6.0;
    public double ComicsMinutesPerChapter { get; set; } = 4.0;

    public int DefaultEpisodePace { get; set; } = 2;
    public int DefaultChapterPace { get; set; } = 5;
    public int DefaultPagePace { get; set; } = 20;
}

/// <summary>Избранная озвучка/форматы чтения и период автообновления метаданных.</summary>
public sealed class MediaDetailSettings
{
    /// <summary>Избранные студии озвучки / форматы чтения по категориям.</summary>
    public Dictionary<string, List<string>> VoiceFavorites { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Введённые пользователем варианты озвучки / форматов.</summary>
    public Dictionary<string, List<string>> CustomVoiceOptions { get; set; } = new(StringComparer.OrdinalIgnoreCase);

    /// <summary>Базовый интервал автообновления метаданных (дни).</summary>
    public int AutoRefreshIntervalDays { get; set; } = 7;
}

/// <summary>Сортировка, группировка и компоновка библиотеки.</summary>
public sealed class LibraryViewSettings
{
    public string DefaultSort { get; set; } = "updatedAt";
    public bool SortDescending { get; set; } = true;
    public string DefaultGroupBy { get; set; } = "status";

    /// <summary>Ограничивать ли ряды полок на главном экране.</summary>
    public bool HomeClampRows { get; set; } = true;

    /// <summary>Многоуровневая цепочка приоритетов сортировки библиотеки.</summary>
    public List<SortPriorityRuleSetting>? SortPriorities { get; set; }

    public List<string>? StatusGroupOrder { get; set; }
}

/// <summary>Один уровень в цепочке приоритетов сортировки библиотеки.</summary>
public sealed class SortPriorityRuleSetting
{
    public string Criterion { get; set; } = "completedAt";
    public bool Enabled { get; set; } = true;
    public string Direction { get; set; } = "desc";
}

/// <summary>
/// Тело <c>PATCH /api/settings/unified</c>: секция null = не изменять, секция задана =
/// заменить целиком. Обновление поля внутри секции — через PUT с полным объектом
/// (UI всегда держит свежий GET-снимок).
/// </summary>
public sealed record UnifiedSettingsPatch(
    WindowSettings? Window,
    AppearanceSettings? Appearance,
    StorageSettings? Storage,
    NetworkSettings? Network,
    SourcesAndSearchSettings? SourcesAndSearch,
    Dictionary<string, ProviderImportPreset>? ImportPresets,
    ReadingAndPaceSettings? ReadingAndPace,
    MediaDetailSettings? MediaDetail,
    LibraryViewSettings? LibraryView);

/// <summary>Допустимые значения перечислимых настроек — единая точка для валидации и JSON-схемы.</summary>
public static class UnifiedSettingValues
{
    public const string SchemaReference = "./settings.schema.json";

    public static readonly string[] CloseBehavior = ["ask", "tray", "exit"];
    public static readonly string[] Language = ["ru", "en"];
    public static readonly string[] Theme = ["obsidian"];
    public static readonly string[] AccentColor = ["indigo"];
    public static readonly string[] AppIcon = ["default", "alt"];
    public static readonly string[] CastSize = ["large", "compact"];
    public static readonly string[] StorageMode = ["default", "portable", "custom"];
    public static readonly string[] AuthRequirementMode = ["disabled", "public_ip_only", "external_only", "always"];
    public static readonly string[] ImportMode = ["profile", "file", "collector"];
    // Клиентский словарь сортировок шире серверного (у Flutter свои wire-значения:
    // "newest", "updated", "rating", …), поэтому валидируется слагом, а не перечислением.
    // Списки ниже — подсказки для JSON-схемы.
    public static readonly string[] LibrarySort = ["updatedAt", "title", "score", "progress", "releaseYear"];
    public static readonly string[] LibraryGroupBy = ["status", "type", "none"];

    /// <summary>Свободный slug настройки вида библиотеки: a-z, 0-9, "_" и "-", до 32 символов.</summary>
    public static bool IsViewSlug(string? value) =>
        !string.IsNullOrWhiteSpace(value)
        && value.Length <= 32
        && value.All(c => char.IsAsciiLetterOrDigit(c) || c is '_' or '-');
}
