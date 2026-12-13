using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Data.Sqlite;
using MediaTracker.Server.Infrastructure.Desktop;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.Settings.ProxySettings;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Settings.UnifiedConfig;

/// <summary>SQLite-only parts of one legacy route's edit. Never serialized into settings.jsonc.</summary>
public sealed class LegacySettingsWrite
{
    internal string? LaunchMode { get; init; }
    internal string? FranchiseMode { get; init; }
    internal string? ProxyPassword { get; init; }
    internal Func<SqliteConnection, SqliteTransaction, Task>? ResetRows { get; init; }
}

/// <summary>
/// Публичный контракт единого хранилища настроек settings.jsonc: живой снимок для
/// горячей перечитки, валидация, атомарная запись и синхронизация с существующими
/// хендлерами (которые по-прежнему читают SQLite-таблицу Settings).
/// </summary>
public interface IUnifiedSettingsService
{
    /// <summary>Текущий снимок настроек. Заменяется целиком при загрузке/сохранении — можно читать без блокировок.</summary>
    TsundokuSettingsConfig Current { get; }

    /// <summary>Путь к settings.jsonc в каталоге данных.</summary>
    string SettingsFilePath { get; }

    /// <summary>Путь к рядом лежащей JSON-схеме для автодополнения в редакторах.</summary>
    string SchemaFilePath { get; }

    /// <summary>Первичная загрузка: миграция из SQLite + storage-config.json при первом старте, иначе чтение файла.</summary>
    Task InitializeAsync(CancellationToken ct = default, bool requireReadableFile = false, bool restoreLegacySettings = false);

    /// <summary>Валидирует конфиг и атомарно записывает settings.jsonc, затем синхронизирует legacy-хранилища.</summary>
    Task<Result<TsundokuSettingsConfig>> SaveAsync(TsundokuSettingsConfig config, CancellationToken ct = default);

    Task<Result<TsundokuSettingsConfig>> PatchAsync(JsonElement patch, bool merge, CancellationToken ct = default);

    Task<IDisposable> LockSnapshotAsync(CancellationToken ct);

    Task<Result<TsundokuSettingsConfig>> MutateAsync(
        Func<TsundokuSettingsConfig, string?> edit, CancellationToken ct,
        LegacySettingsWrite? legacy = null);

    /// <summary>Разбирает текст JSONC (импорт файла с другого устройства) и сохраняет как <see cref="SaveAsync"/>.</summary>
    Task<Result<TsundokuSettingsConfig>> SaveRawAsync(string rawJsonc, CancellationToken ct = default);

    /// <summary>Перечитывает файл с диска и синхронизирует legacy-хранилища (горячая перечитка и тесты).</summary>
    Task<Result<TsundokuSettingsConfig>> ReloadFromDiskAsync(CancellationToken ct = default);

    /// <summary>Валидация конфига: список ошибок (пустой = валидно).</summary>
    IReadOnlyList<string> Validate(TsundokuSettingsConfig config);

    /// <summary>Сырой текст файла с комментариями (для GET /unified/raw и экспорта).</summary>
    string ReadRawText();
}

/// <summary>
/// Единое хранилище настроек settings.jsonc в каталоге данных.
///
/// Обязанности:
///  • первый старт — миграция из AppSettingStore (SQLite) и storage-config.json;
///  • горячая перечитка — FileSystemWatcher с debounce 300 мс: правка блокнотом
///    подхватывается сервером и проталкивается в существующие хендлеры
///    (GetCategoryOrder, GetSourcePriority, GetReadingSettings, Proxy, …);
///  • запись — всегда через <see cref="SettingsJsoncComposer"/> (комментарии секций
///    восстанавливаются) атомарно: temp-файл + переименование;
///  • рядом автоматически поддерживается settings.schema.json.
/// Пароль прокси и API-ключи в файл не пишутся — они остаются шифротекстом
/// <see cref="IEncryptionService"/> в каталоге данных.
/// </summary>
public sealed class SettingsJsoncStore(
    AppPaths appPaths,
    IServiceScopeFactory scopeFactory,
    IEncryptionService encryption,
    IProxySettingsService proxySettings,
    INavigationCategoriesService navigationCategories,
    ISourcePriorityService priorityService,
    IMemoryCache cache,
    string? appDirectoryOverride = null) : IUnifiedSettingsService, IDisposable
{
    private const string CategoryOrderKey = "SearchCategoryOrder";
    private const string SourcePriorityKey = "SourcePriority";
    private const string DisabledSourcesKey = "DisabledSources";
    private const string NavigationCategoriesKey = "App_NavigationCategories";
    private const string CloseActionKey = "App_CloseAction";

    public const string SettingsFileName = "settings.jsonc";
    public const string SchemaFileName = "settings.schema.json";
    private static readonly TimeSpan DebounceDelay = TimeSpan.FromMilliseconds(300);
    private static readonly UTF8Encoding Utf8NoBom = new(encoderShouldEmitUTF8Identifier: false);
    private static readonly HashSet<string> SearchAliasTargets = new(StringComparer.OrdinalIgnoreCase)
    {
        "game", "anime", "manga", "book", "movie", "tvshow",
        "steam", "anilist", "animelib", "mangalib", "hentailib", "shikimori", "anixart", "rawg",
        "tmdb", "openlibrary", "livelib", "kitsu", "mangadex", "mangaupdates",
    };

    private volatile TsundokuSettingsConfig _current = new();
    private readonly string _settingsFilePath = appDirectoryOverride is null
        ? appPaths.SettingsJsoncPath : Path.Combine(appDirectoryOverride, SettingsFileName);
    private readonly string _schemaFilePath = Path.Combine(appDirectoryOverride ?? appPaths.DataDirectory, SchemaFileName);
    private bool _initialized;
    private FileSystemWatcher? _watcher;
    private Timer? _debounceTimer;
    private readonly SemaphoreSlim _ioLock = new(1, 1);

    private volatile string? _appliedText;

    // Exercise serializer and filesystem failures without depending on OS permissions or timing.
    internal Func<TsundokuSettingsConfig, string> Compose { get; set; } = SettingsJsoncComposer.Compose;
    internal Action<string, string, string?> Publish { get; set; } = static (temp, path, previous) =>
    {
        if (previous is null) File.Move(temp, path);
        else File.Replace(temp, path, previous);
    };

    // Backup and storage migration hold this only for the SQLite snapshot and JSONC copy.
    public async Task<IDisposable> LockSnapshotAsync(CancellationToken ct)
    {
        await _ioLock.WaitAsync(ct);
        return new SnapshotLease(_ioLock);
    }

    private sealed class SnapshotLease(SemaphoreSlim semaphore) : IDisposable
    {
        public void Dispose() => semaphore.Release();
    }

    public TsundokuSettingsConfig Current => _current;

    public string SettingsFilePath => _settingsFilePath;

    public string SchemaFilePath => _schemaFilePath;

    /// <summary>Остановка вотчера при выключении приложения (синглтон в DI-контейнере).</summary>
    public void Dispose()
    {
        if (_watcher is not null)
        {
            _watcher.EnableRaisingEvents = false;
            _watcher.Changed -= OnSettingsFileEvent;
            _watcher.Created -= OnSettingsFileEvent;
            _watcher.Renamed -= OnSettingsFileRenamed;
            _watcher.Dispose();
        }

        _debounceTimer?.Dispose();
        _ioLock.Dispose();
    }

    public async Task InitializeAsync(CancellationToken ct = default, bool requireReadableFile = false, bool restoreLegacySettings = false)
    {
        await _ioLock.WaitAsync(ct);
        try
        {
            if (_initialized)
            {
                return;
            }

            if (requireReadableFile && !File.Exists(_settingsFilePath))
            {
                throw new IOException("The restored settings file is missing.");
            }

            if (File.Exists(_settingsFilePath))
            {
                var loaded = await LoadCoreAsync(ct, restoreLegacySettings);
                if (loaded.IsFailure)
                {
                    if (requireReadableFile || restoreLegacySettings) throw new IOException(loaded.Error?.Message);
                    // Preserve invalid external edits and watch for a corrected version.
                    Serilog.Log.Warning("[UnifiedSettings] Unable to apply {Path}: {Error}",
                        _settingsFilePath, loaded.Error?.Message);
                }
            }
            else
            {
                TsundokuSettingsConfig? legacy = null;
                if (!restoreLegacySettings && appDirectoryOverride is null && !appPaths.IsDevSandboxEnabled)
                {
                    var path = Path.Combine(AppPaths.GetAppDirectory(), SettingsFileName);
                    if (File.Exists(path)) legacy = await ReadLegacyFileAsync(path, ct);
                }
                var migrated = await SaveCoreAsync(legacy ?? await BuildFromLegacyAsync(ct), ct);
                if (migrated.IsFailure) throw new IOException(migrated.Error?.Message);
            }

            _initialized = true;
            StartWatcher();
        }
        finally
        {
            _ioLock.Release();
        }
    }

    public async Task<Result<TsundokuSettingsConfig>> SaveAsync(TsundokuSettingsConfig config, CancellationToken ct = default)
    {
        await _ioLock.WaitAsync(ct);
        try
        {
            return await SaveCoreAsync(config, ct);
        }
        finally
        {
            _ioLock.Release();
        }
    }

    // Legacy routes edit only their own fields on the latest committed generation.
    // Extra SQLite-only fields belong to the same transaction, never to the JSONC.
    public async Task<Result<TsundokuSettingsConfig>> MutateAsync(
        Func<TsundokuSettingsConfig, string?> edit, CancellationToken ct,
        LegacySettingsWrite? legacy = null)
    {
        using var lease = await LockSnapshotAsync(ct);
        if (File.Exists(_settingsFilePath))
        {
            var loaded = await LoadCoreAsync(ct);
            if (loaded.IsFailure) return loaded;
        }

        var next = _current.Clone();
        var error = edit(next);
        return error is null
            ? await SaveCoreAsync(next, ct, legacy)
            : Invalid(error);
    }

    public async Task<Result<TsundokuSettingsConfig>> SaveRawAsync(string rawJsonc, CancellationToken ct = default)
    {
        var parsed = ReadSettings(rawJsonc);
        return parsed.TryGetValue(out var config) ? await SaveAsync(config, ct) : parsed;
    }

    internal static Result<TsundokuSettingsConfig> ReadSettings(string rawJsonc)
    {
        TsundokuSettingsConfig? parsed;
        try
        {
            parsed = JsonSerializer.Deserialize(
                rawJsonc, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig);
        }
        catch (JsonException error)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation(
                $"settings.jsonc повреждён: {error.Message}"));
        }

        if (parsed is null)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation("Файл настроек пуст."));
        }

        return Result<TsundokuSettingsConfig>.Success(parsed);
    }

    public async Task<Result<TsundokuSettingsConfig>> PatchAsync(
        JsonElement patch, bool merge, CancellationToken ct = default)
    {
        if (patch.ValueKind != JsonValueKind.Object)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation("Expected an object for settings patch."));
        }

        await _ioLock.WaitAsync(ct);
        try
        {
            // An editor may have saved during the file watcher's debounce window.
            if (File.Exists(_settingsFilePath))
            {
                var loaded = await LoadCoreAsync(ct);
                if (loaded.IsFailure) return loaded;
            }
            TsundokuSettingsConfig merged;
            if (merge)
            {
                var schema = UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig;
                var current = JsonSerializer.SerializeToNode(_current, schema)!.AsObject();
                MergeSettingsObject(current, patch);
                merged = current.Deserialize(schema)!;
            }
            else
            {
                var sections = patch.Deserialize(Common.Json.AppJsonSerializerContext.Default.UnifiedSettingsPatch)!;
                merged = _current.ApplyPatch(sections);
            }

            return await SaveCoreAsync(merged, ct);
        }
        catch (JsonException error)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation(error.Message));
        }
        finally
        {
            _ioLock.Release();
        }
    }

    private static void MergeSettingsObject(JsonObject target, JsonElement patch, bool root = true)
    {
        foreach (var property in patch.EnumerateObject())
        {
            if (root && property.NameEquals("$schema"))
            {
                continue;
            }
            if (property.Value.ValueKind == JsonValueKind.Null)
            {
                target.Remove(property.Name);
            }
            else if (property.Value.ValueKind == JsonValueKind.Object)
            {
                if (target[property.Name] is not JsonObject nested)
                {
                    nested = new JsonObject();
                    target[property.Name] = nested;
                }
                MergeSettingsObject(nested, property.Value, root: false);
            }
            else
            {
                target[property.Name] = JsonNode.Parse(property.Value.GetRawText());
            }
        }
    }

    internal async Task<TsundokuSettingsConfig?> ReadLegacyFileAsync(string path, CancellationToken ct)
    {
        try
        {
            var raw = await File.ReadAllTextAsync(path, ct);
            if (IsClientMirror(raw)) return null;
            var parsed = ReadSettings(raw);
            if (parsed.TryGetValue(out var config) && Validate(config).Count == 0) return config;
            Serilog.Log.Warning("[UnifiedSettings] Invalid legacy settings file preserved at {Path}", path);
        }
        catch (Exception ex) when (IsPersistenceError(ex))
        {
            Serilog.Log.Warning(ex, "[UnifiedSettings] Cannot migrate legacy settings from {Path}", path);
        }
        return null;
    }

    private static bool IsClientMirror(string text)
    {
        using var document = JsonDocument.Parse(text, new JsonDocumentOptions
        {
            CommentHandling = JsonCommentHandling.Skip,
            AllowTrailingCommas = true,
        });
        return document.RootElement.ValueKind == JsonValueKind.Object &&
            (document.RootElement.TryGetProperty("_serverUrl", out _) ||
             document.RootElement.TryGetProperty("_profileId", out _) ||
             document.RootElement.TryGetProperty("_authenticated", out _));
    }

    public async Task<Result<TsundokuSettingsConfig>> ReloadFromDiskAsync(CancellationToken ct = default)
    {
        await _ioLock.WaitAsync(ct);
        try
        {
            return await LoadCoreAsync(ct);
        }
        finally
        {
            _ioLock.Release();
        }
    }

    public IReadOnlyList<string> Validate(TsundokuSettingsConfig config)
    {
        var errors = new List<string>();
        if (config.Window is null || config.Appearance is null || config.Storage is null ||
            config.Network?.ProxiedSources is null || config.SourcesAndSearch?.CategoryOrder is null ||
            config.SourcesAndSearch.EnabledSources is null || config.SourcesAndSearch.SourcePriorities is null ||
            config.SourcesAndSearch.SourcePriorities.Values.Any(list => list is null) ||
            config.SourcesAndSearch.PromotedSubcategories is null ||
            config.SourcesAndSearch.PromotedSubcategories.Any(item => item is null) ||
            config.ImportPresets is null || config.ReadingAndPace is null ||
            config.MediaDetail is null || config.LibraryView is null)
        {
            return ["Settings sections and required collections cannot be null."];
        }

        var window = config.Window ?? new WindowSettings();
        var appearance = config.Appearance ?? new AppearanceSettings();
        var storage = config.Storage ?? new StorageSettings();
        var network = config.Network ?? new NetworkSettings();
        var sources = config.SourcesAndSearch ?? new SourcesAndSearchSettings();
        var pace = config.ReadingAndPace ?? new ReadingAndPaceSettings();
        var detail = config.MediaDetail ?? new MediaDetailSettings();
        var view = config.LibraryView ?? new LibraryViewSettings();

        if (window.Width is < 320 or > 10000)
        {
            errors.Add("window.width должен быть в диапазоне 320–10000.");
        }

        if (window.Height is < 240 or > 10000)
        {
            errors.Add("window.height должен быть в диапазоне 240–10000.");
        }

        ValidateValue(errors, "window.closeBehavior", window.CloseBehavior, UnifiedSettingValues.CloseBehavior);
        ValidateValue(errors, "appearance.language", appearance.Language, UnifiedSettingValues.Language);
        ValidateValue(errors, "appearance.theme", appearance.Theme, UnifiedSettingValues.Theme);
        ValidateValue(errors, "appearance.accentColor", appearance.AccentColor, UnifiedSettingValues.AccentColor);
        ValidateValue(errors, "appearance.appIcon", appearance.AppIcon, UnifiedSettingValues.AppIcon);
        if (!double.IsFinite(appearance.QuotesNotesRatio) || appearance.QuotesNotesRatio is < 0 or > 1)
        {
            errors.Add("appearance.quotesNotesRatio должен быть в диапазоне от 0 до 1.");
        }
        ValidateValue(errors, "appearance.defaultCastSize", appearance.DefaultCastSize, UnifiedSettingValues.CastSize);
        ValidateValue(errors, "appearance.defaultStaffSize", appearance.DefaultStaffSize, UnifiedSettingValues.CastSize);
        ValidateSizeMap(errors, "appearance.castSizeByCategory", appearance.CastSizeByCategory);
        ValidateSizeMap(errors, "appearance.staffSizeByCategory", appearance.StaffSizeByCategory);

        ValidateValue(errors, "storage.mode", storage.Mode, UnifiedSettingValues.StorageMode);
        if (string.Equals(storage.Mode, "custom", StringComparison.OrdinalIgnoreCase)
            && string.IsNullOrWhiteSpace(storage.CustomPath))
        {
            errors.Add("storage.customPath обязателен для режима \"custom\".");
        }

        if (network.ProxyEnabled && string.IsNullOrWhiteSpace(network.ProxyUrl))
        {
            errors.Add("network.proxyUrl обязателен при network.proxyEnabled = true.");
        }
        else if (!string.IsNullOrWhiteSpace(network.ProxyUrl)
            && !(Uri.TryCreate(network.ProxyUrl.Trim(), UriKind.Absolute, out var proxyUri)
                && ProxySettingsSnapshot.AllowedSchemes.Contains(proxyUri.Scheme, StringComparer.OrdinalIgnoreCase)))
        {
            errors.Add("network.proxyUrl должен быть http(s):// или socks5(h):// адресом.");
        }

        ValidateValue(errors, "network.authRequirementMode", network.AuthRequirementMode, UnifiedSettingValues.AuthRequirementMode);

        if (sources.CategoryOrder is { Count: 0 })
        {
            errors.Add("sourcesAndSearch.categoryOrder не может быть пустым.");
        }
        else if (sources.CategoryOrder is not null
            && sources.CategoryOrder.Distinct(StringComparer.OrdinalIgnoreCase).Count()
                != sources.CategoryOrder.Count)
        {
            errors.Add("sourcesAndSearch.categoryOrder содержит дубликаты.");
        }

        if (sources.SearchAliases is { } aliases)
        {
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var entry in aliases)
            {
                if (entry?.Alias is not { Length: > 0 } alias ||
                    alias.Any(c => char.IsWhiteSpace(c) || c is '-' or '\\' or '/'))
                {
                    errors.Add("sourcesAndSearch.searchAliases: алиас не может быть пустым или содержать пробелы, дефис или косую черту.");
                    continue;
                }
                if (!seen.Add(alias))
                    errors.Add($"sourcesAndSearch.searchAliases: повторяющийся алиас «{alias}».");
                if (!SearchAliasTargets.Contains(entry.Target))
                    errors.Add($"sourcesAndSearch.searchAliases: неизвестная категория или источник «{entry.Target}».");
            }
        }

        if (sources.PromotedSubcategories is { Count: > 0 })
        {
            var (_, promotedError) = PromotedSubcategory.NormalizeList(sources.PromotedSubcategories);
            if (promotedError is not null)
            {
                errors.Add($"sourcesAndSearch.promotedSubcategories: {promotedError}");
            }
        }

        foreach (var preset in config.ImportPresets)
        {
            if (string.IsNullOrWhiteSpace(preset.Key))
            {
                errors.Add("importPresets: ключ провайдера не может быть пустым.");
                continue;
            }

            ValidateValue(
                errors, $"importPresets.{preset.Key}.mode", preset.Value?.Mode, UnifiedSettingValues.ImportMode);
        }

        ValidatePace(errors, "readingAndPace.bookMinutesPerPage", pace.BookMinutesPerPage, 0.2, 10.0);
        ValidatePace(errors, "readingAndPace.mangaMinutesPerChapter", pace.MangaMinutesPerChapter, 0.5, 30.0);
        ValidatePace(errors, "readingAndPace.novelMinutesPerChapter", pace.NovelMinutesPerChapter, 0.5, 30.0);
        ValidatePace(errors, "readingAndPace.comicsMinutesPerChapter", pace.ComicsMinutesPerChapter, 0.5, 30.0);
        ValidateRange(errors, "readingAndPace.defaultEpisodePace", pace.DefaultEpisodePace, 1, 100);
        ValidateRange(errors, "readingAndPace.defaultChapterPace", pace.DefaultChapterPace, 1, 100);
        ValidateRange(errors, "readingAndPace.defaultPagePace", pace.DefaultPagePace, 1, 500);
        ValidateRange(errors, "mediaDetail.autoRefreshIntervalDays", detail.AutoRefreshIntervalDays, 1, 60);

        ValidateSlug(errors, "libraryView.defaultSort", view.DefaultSort);
        ValidateSlug(errors, "libraryView.defaultGroupBy", view.DefaultGroupBy);

        return errors;
    }

    public string ReadRawText() => _appliedText ?? SettingsJsoncComposer.Compose(_current);

    // All reads, validation and publication below run under _ioLock.
    private async Task<Result<TsundokuSettingsConfig>> LoadCoreAsync(
        CancellationToken ct, bool restoreLegacySettings = false)
    {
        try
        {
            var text = await File.ReadAllTextAsync(_settingsFilePath, ct);
            if (text == _appliedText) return Result<TsundokuSettingsConfig>.Success(_current);
            var parsed = ReadSettings(text);
            if (!parsed.TryGetValue(out var config)) return parsed;
            var errors = Validate(config);
            if (errors.Count != 0) return Invalid(string.Join(' ', errors));

            if (restoreLegacySettings)
            {
                // Capture restored rows BEFORE projecting the pre-restore file into SQLite.
                var restored = await BuildFromLegacyAsync(ct);
                config.Window.CloseBehavior = restored.Window.CloseBehavior;
                config.ReadingAndPace = restored.ReadingAndPace;
                config.SourcesAndSearch = restored.SourcesAndSearch;
                config.Network.ProxyEnabled = restored.Network.ProxyEnabled;
                config.Network.ProxyUrl = restored.Network.ProxyUrl;
                config.Network.ProxyUsername = restored.Network.ProxyUsername;
                config.Network.ProxiedSources = restored.Network.ProxiedSources;
                return await SaveCoreAsync(config, ct);
            }

            var result = await CommitAsync(config, text, null, ct);
            if (result.IsSuccess) EnsureSchemaFile();
            return result;
        }
        catch (Exception ex) when (IsPersistenceError(ex))
        {
            return PersistenceFailure(ex);
        }
    }

    private async Task<Result<TsundokuSettingsConfig>> SaveCoreAsync(
        TsundokuSettingsConfig config, CancellationToken ct,
        LegacySettingsWrite? legacy = null)
    {
        var temp = $"{_settingsFilePath}.{Guid.NewGuid():N}.tmp";
        try
        {
            var errors = Validate(config);
            if (errors.Count != 0) return Invalid(string.Join(' ', errors));
            var text = Compose(config);
            var parsed = ReadSettings(text);
            if (!parsed.TryGetValue(out var canonical)) return parsed;
            errors = Validate(canonical);
            if (errors.Count != 0) return Invalid(string.Join(' ', errors));

            Directory.CreateDirectory(Path.GetDirectoryName(_settingsFilePath)!);
            await File.WriteAllTextAsync(temp, text, Utf8NoBom, ct);
            var result = await CommitAsync(canonical, text, temp, ct, legacy);
            if (result.IsSuccess) WriteSchemaFile();
            return result;
        }
        catch (Exception ex) when (IsPersistenceError(ex))
        {
            return PersistenceFailure(ex);
        }
        finally
        {
            TryDelete(temp);
        }
    }

    private static Result<TsundokuSettingsConfig> Invalid(string message) =>
        Result<TsundokuSettingsConfig>.Failure(Error.Validation(message));

    private static bool IsPersistenceError(Exception error) =>
        error is IOException or UnauthorizedAccessException or SqliteException or JsonException or ArgumentException;

    private static Result<TsundokuSettingsConfig> PersistenceFailure(Exception error)
    {
        Serilog.Log.Warning(error, "[UnifiedSettings] Unable to apply settings");
        return Invalid("Unable to apply settings.jsonc. Check the server log and retry.");
    }

    private static void TryDelete(string path)
    {
        try { File.Delete(path); }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Serilog.Log.Warning(ex, "[UnifiedSettings] Failed to remove temporary file {Path}", path);
        }
    }

    private void EnsureSchemaFile()
    {
        if (!File.Exists(_schemaFilePath))
        {
            WriteSchemaFile();
        }
    }

    private void WriteSchemaFile()
    {
        try
        {
            File.WriteAllText(_schemaFilePath, SettingsSchemaComposer.Compose(), Utf8NoBom);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Serilog.Log.Warning(error, "[UnifiedSettings] Не удалось записать схему {Path}", _schemaFilePath);
        }
    }

    // ── Горячая перечитка ──

    private void StartWatcher()
    {
        if (OperatingSystem.IsBrowser())
        {
            return;
        }

        try
        {
            var directory = Path.GetDirectoryName(_settingsFilePath);
            if (string.IsNullOrEmpty(directory) || !Directory.Exists(directory))
            {
                return;
            }

            _debounceTimer = new Timer(_ => _ = DebouncedReloadAsync(), null, Timeout.Infinite, Timeout.Infinite);
            _watcher = new FileSystemWatcher(directory, SettingsFileName)
            {
                NotifyFilter = NotifyFilters.LastWrite | NotifyFilters.Size
                    | NotifyFilters.FileName | NotifyFilters.CreationTime,
                EnableRaisingEvents = true,
            };
            _watcher.Changed += OnSettingsFileEvent;
            _watcher.Created += OnSettingsFileEvent;
            _watcher.Renamed += OnSettingsFileRenamed;
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error,
                "[UnifiedSettings] Горячая перечитка settings.jsonc недоступна (вотчер не запущен)");
        }
    }

    private void OnSettingsFileEvent(object sender, FileSystemEventArgs e) => ScheduleDebouncedReload();

    private void OnSettingsFileRenamed(object sender, RenamedEventArgs e) => ScheduleDebouncedReload();

    private void ScheduleDebouncedReload()
    {
        try
        {
            _debounceTimer?.Change(DebounceDelay, Timeout.InfiniteTimeSpan);
        }
        catch (ObjectDisposedException)
        {
        }
    }

    private async Task DebouncedReloadAsync()
    {
        try
        {
            var result = await ReloadFromDiskAsync();
            if (result.IsFailure) Serilog.Log.Warning("[UnifiedSettings] Reload failed: {Error}", result.Error?.Message);
        }
        catch (Exception error)
        {
            Serilog.Log.Warning(error, "[UnifiedSettings] Горячая перечитка settings.jsonc не удалась");
        }
    }

    // ── Миграция из legacy-хранилищ (первый старт) ──

    /// <summary>
    /// Собирает снимок настроек из существующих хранилищ: SQLite-таблица Settings
    /// (AppSettingStore) и storage-config.json. Вызывается, только когда
    /// settings.jsonc ещё не существует.
    /// </summary>
    private async Task<TsundokuSettingsConfig> BuildFromLegacyAsync(CancellationToken ct)
    {
        var config = new TsundokuSettingsConfig();
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

        config.Window = new WindowSettings
        {
            CloseBehavior = await MapLegacyCloseBehaviorAsync(db, ct),
        };

        var storageConfig = appPaths.GetOrRecreateStorageConfig();
        config.Storage = new StorageSettings
        {
            Mode = string.IsNullOrWhiteSpace(storageConfig.Mode) ? "default" : storageConfig.Mode.ToLowerInvariant(),
            CustomPath = storageConfig.CustomPath,
        };

        var proxyBlob = await ProxySettingsStorage.ReadAsync(db, ct);
        config.Network = new NetworkSettings
        {
            ProxyEnabled = proxyBlob.Enabled,
            ProxyUrl = proxyBlob.Url ?? string.Empty,
            ProxyUsername = string.IsNullOrWhiteSpace(proxyBlob.Username) ? null : proxyBlob.Username,
            ProxiedSources = [.. proxyBlob.Sources],
        };

        var categoryOrder = JsonSettings.TryDeserialize<string[]>(
            await AppSettingStore.ReadAsync(db, CategoryOrderKey, ct));
        if (categoryOrder is { Length: > 0 })
        {
            config.SourcesAndSearch.CategoryOrder = [.. categoryOrder];
        }

        var storedCategories = JsonSettings.TryDeserialize<PromotedSubcategory[]>(
            await AppSettingStore.ReadAsync(db, NavigationCategoriesKey, ct));
        if (storedCategories is { Length: > 0 })
        {
            var (normalized, _) = PromotedSubcategory.NormalizeList(storedCategories);
            config.SourcesAndSearch.PromotedSubcategories = [.. normalized];
        }

        var disabledRaw = JsonSettings.TryDeserialize<List<string>>(
            await AppSettingStore.ReadAsync(db, DisabledSourcesKey, ct));
        var disabled = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (disabledRaw is not null)
        {
            foreach (var source in disabledRaw)
            {
                disabled.Add(SourceKey(source));
            }
        }

        foreach (var id in disabled) config.SourcesAndSearch.EnabledSources[id] = false;
        foreach (var provider in scope.ServiceProvider.GetServices<IMetadataProvider>())
        {
            var id = MediaMerger.NormalizeSourceKey(provider.Id);
            if (!string.IsNullOrWhiteSpace(id))
            {
                config.SourcesAndSearch.EnabledSources[id] = !disabled.Contains(id);
            }
        }

        var storedPriorities = JsonSettings.TryDeserialize<Dictionary<string, string[]>>(
            await AppSettingStore.ReadAsync(db, SourcePriorityKey, ct));
        config.SourcesAndSearch.SourcePriorities = SourcePriorityService.MergeWithDefaults(storedPriorities)
            .ToDictionary(pair => pair.Key, pair => pair.Value.ToList(), StringComparer.OrdinalIgnoreCase);

        config.ReadingAndPace = new ReadingAndPaceSettings
        {
            BookMinutesPerPage = ReadLegacyPace(
                await AppSettingStore.ReadAsync(db, GetReadingSettingsHandler.BookPageMinutesKey, ct),
                GetReadingSettingsHandler.DefaultBookPageMinutes, 0.2, 10.0),
            MangaMinutesPerChapter = ReadLegacyPace(
                await AppSettingStore.ReadAsync(db, GetReadingSettingsHandler.MangaChapterMinutesKey, ct),
                GetReadingSettingsHandler.DefaultMangaChapterMinutes, 0.5, 30.0),
        };

        return config;
    }

    private static async Task<string> MapLegacyCloseBehaviorAsync(AppDbContext db, CancellationToken ct)
    {
        var stored = await AppSettingStore.ReadAsync(db, CloseActionKey, ct);
        return stored switch
        {
            "minimize_to_tray" => "tray",
            "exit_all" => "exit",
            "ask" => "ask",
            _ => "tray",
        };
    }

    // Offline file IDs can contain provider names, but identify individual databases.
    internal static string SourceKey(string id) =>
        id.StartsWith("offline:", StringComparison.OrdinalIgnoreCase)
            ? id.ToLowerInvariant() : MediaMerger.NormalizeSourceKey(id);

    private static double ReadLegacyPace(string? stored, double fallback, double min, double max) =>
        double.TryParse(stored, CultureInfo.InvariantCulture, out var value) && value is >= 0.2 and <= 30.0
            ? Math.Clamp(value, min, max)
            : fallback;

    private async Task<Result<TsundokuSettingsConfig>> CommitAsync(
        TsundokuSettingsConfig config, string text, string? temp, CancellationToken ct,
        LegacySettingsWrite? legacy = null)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var network = config.Network;
        await db.OpenConnectionAsync(ct);
        var password = legacy?.ProxyPassword switch
        {
            null => (await ProxySettingsStorage.ReadAsync(db, ct)).PasswordEncrypted,
            "" => null,
            var plain => encryption.Encrypt(plain),
        };
        var proxy = new ProxySettingsBlob(network.ProxyUrl, network.ProxyUsername ?? string.Empty,
            password, network.ProxyEnabled, [.. network.ProxiedSources]);
        var (snapshot, error) = ProxySettingsSnapshot.Build(proxy.Enabled, proxy.Url, proxy.Username,
            string.IsNullOrWhiteSpace(password) ? null : encryption.Decrypt(password), proxy.Sources);
        if (error is not null) return Invalid(error);

        var sources = config.SourcesAndSearch;
        var (navigation, navigationError) = PromotedSubcategory.NormalizeList(sources.PromotedSubcategories);
        if (navigationError is not null) return Invalid(navigationError);
        var disabled = sources.EnabledSources.Where(pair => !pair.Value)
            .Select(pair => SourceKey(pair.Key))
            .Where(id => !string.IsNullOrWhiteSpace(id)).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
        var close = config.Window.CloseBehavior.ToLowerInvariant() switch
        {
            "tray" => "minimize_to_tray",
            "exit" => "exit_all",
            _ => "ask",
        };
        var pace = config.ReadingAndPace;
        var values = new Dictionary<string, string>
        {
            [CategoryOrderKey] = JsonSettings.Serialize(sources.CategoryOrder.ToArray()),
            [SourcePriorityKey] = JsonSettings.Serialize(sources.SourcePriorities.ToDictionary(
                p => p.Key, p => p.Value.ToArray(), StringComparer.OrdinalIgnoreCase)),
            [DisabledSourcesKey] = JsonSettings.Serialize(disabled),
            [NavigationCategoriesKey] = JsonSettings.Serialize(navigation),
            [GetReadingSettingsHandler.BookPageMinutesKey] = SettingsJsoncComposer.Fraction(pace.BookMinutesPerPage),
            [GetReadingSettingsHandler.MangaChapterMinutesKey] = SettingsJsoncComposer.Fraction(pace.MangaMinutesPerChapter),
            [CloseActionKey] = close,
            [ProxySettingsStorage.SettingsKey] = JsonSettings.Serialize(proxy),
        };

        if (legacy?.LaunchMode is { } launchMode) values[BrowserLauncher.LaunchModeKey] = launchMode;
        if (legacy?.FranchiseMode is { } franchiseMode) values[FranchiseCountingSettings.Key] = franchiseMode;

        // Stage file bytes and compute every projection before taking the SQLite writer lock.
        // If COMMIT fails after replacement, restore the original file before releasing _ioLock.
        var previous = temp is not null && File.Exists(_settingsFilePath) ? temp + ".rollback" : null;
        using (var transaction = db.Connection.BeginTransaction())
        {
            if (legacy?.ResetRows is { } reset) await reset(db.Connection, transaction);
            await AppSettingStore.WriteAsync(db, transaction, values, ct);
            ct.ThrowIfCancellationRequested();
            if (temp is not null) Publish(temp, _settingsFilePath, previous);
            try
            {
                transaction.Commit();
            }
            catch
            {
                if (previous is not null) File.Move(previous, _settingsFilePath, overwrite: true);
                else if (temp is not null) File.Delete(_settingsFilePath);
                throw;
            }
        }

        if (previous is not null) TryDelete(previous);
        _current = config;
        _appliedText = text;
        BrowserLauncher.ApplySettings(legacy?.LaunchMode ?? BrowserLauncher.LaunchMode, close);
        proxySettings.Update(snapshot);
        navigationCategories.Update(navigation);
        priorityService.InvalidateCache();
        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
        return Result<TsundokuSettingsConfig>.Success(config);
    }

    // ── Хелперы валидации ──

    private static void ValidateSlug(IList<string> errors, string field, string? value)
    {
        if (!UnifiedSettingValues.IsViewSlug(value))
        {
            errors.Add($"{field} должен быть коротким слагом (a-z, 0-9, \"_\", \"-\"), до 32 символов.");
        }
    }

    private static void ValidateValue(IList<string> errors, string field, string? value, string[] allowed)
    {
        if (value is null || !allowed.Contains(value, StringComparer.OrdinalIgnoreCase))
        {
            errors.Add($"{field} должен быть одним из: {string.Join(", ", allowed)}.");
        }
    }

    private static void ValidateSizeMap(IList<string> errors, string field, Dictionary<string, string>? map)
    {
        if (map is null)
        {
            return;
        }

        foreach (var (key, value) in map)
        {
            if (string.IsNullOrWhiteSpace(key))
            {
                errors.Add($"{field}: ключ категории не может быть пустым.");
            }
            else if (!UnifiedSettingValues.CastSize.Contains(value, StringComparer.OrdinalIgnoreCase))
            {
                errors.Add($"{field}[\"{key}\"] должен быть одним из: {string.Join(", ", UnifiedSettingValues.CastSize)}.");
            }
        }
    }

    private static void ValidatePace(IList<string> errors, string field, double value, double min, double max)
    {
        if (double.IsNaN(value) || double.IsInfinity(value) || value < min || value > max)
        {
            errors.Add($"{field} должен быть числом от {min.ToString(CultureInfo.InvariantCulture)} до {max.ToString(CultureInfo.InvariantCulture)}.");
        }
    }

    private static void ValidateRange(IList<string> errors, string field, int value, int min, int max)
    {
        if (value < min || value > max)
        {
            errors.Add($"{field} должен быть от {min} до {max}.");
        }
    }
}
