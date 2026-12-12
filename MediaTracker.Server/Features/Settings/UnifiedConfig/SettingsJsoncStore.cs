using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Threading;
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
    Task InitializeAsync(CancellationToken ct = default, bool requireReadableFile = false);

    /// <summary>Валидирует конфиг и атомарно записывает settings.jsonc, затем синхронизирует legacy-хранилища.</summary>
    Task<Result<TsundokuSettingsConfig>> SaveAsync(TsundokuSettingsConfig config, CancellationToken ct = default);

    Task<Result<TsundokuSettingsConfig>> PatchAsync(JsonElement patch, bool merge, CancellationToken ct = default);

    Task RestoreLegacySettingsAsync(CancellationToken ct = default);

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

    /// <summary>Текст, который мы сами записали последними: вотчер срабатывает и на наши записи,
    /// поэтому совпадение содержимого — сигнал «перечитывать нечего».</summary>
    private string? _lastWrittenText;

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

    public async Task InitializeAsync(CancellationToken ct = default, bool requireReadableFile = false)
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

            if (appDirectoryOverride is null && !appPaths.IsDevSandboxEnabled && !File.Exists(_settingsFilePath))
            {
                var legacyFile = Path.Combine(AppPaths.GetAppDirectory(), SettingsFileName);
                if (File.Exists(legacyFile))
                {
                    await WriteAtomicallyAsync(_settingsFilePath, await File.ReadAllTextAsync(legacyFile, ct), ct);
                    WriteSchemaFile();
                }
            }

            if (File.Exists(_settingsFilePath))
            {
                var loaded = await LoadCoreAsync(ct);
                if (loaded.IsFailure)
                {
                    if (requireReadableFile) throw new IOException(loaded.Error?.Message);
                    // Битый файл не затираем: пользователь мог дописывать его прямо сейчас.
                    // Работаем на дефолтном снимке; правка файла подхватится вотчером.
                    Serilog.Log.Warning(
                        "[UnifiedSettings] Не удалось разобрать {Path}: {Error}. Работаем на значениях по умолчанию до исправления файла.",
                        _settingsFilePath, loaded.Error?.Message);
                }
            }
            else
            {
                var migrated = await BuildFromLegacyAsync(ct);
                await SaveCoreAsync(migrated, writeSchema: true, ct);
                Serilog.Log.Information(
                    "[UnifiedSettings] settings.jsonc не найден — мигрировал настройки из SQLite и storage.json в {Path}",
                    _settingsFilePath);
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
        var errors = Validate(config);
        if (errors.Count > 0)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation(string.Join(' ', errors)));
        }

        await _ioLock.WaitAsync(ct);
        try
        {
            return await SaveCoreAsync(config, writeSchema: true, ct);
        }
        finally
        {
            _ioLock.Release();
        }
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

            var errors = Validate(merged);
            return errors.Count == 0
                ? await SaveCoreAsync(merged, writeSchema: true, ct)
                : Result<TsundokuSettingsConfig>.Failure(Error.Validation(string.Join(' ', errors)));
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

    public async Task RestoreLegacySettingsAsync(CancellationToken ct = default)
    {
        await _ioLock.WaitAsync(ct);
        try
        {
            var merged = _current.Clone();
            var restored = await BuildFromLegacyAsync(ct);
            merged.Window.CloseBehavior = restored.Window.CloseBehavior;
            merged.ReadingAndPace = restored.ReadingAndPace;
            merged.SourcesAndSearch = restored.SourcesAndSearch;
            merged.Network.ProxyEnabled = restored.Network.ProxyEnabled;
            merged.Network.ProxyUrl = restored.Network.ProxyUrl;
            merged.Network.ProxyUsername = restored.Network.ProxyUsername;
            merged.Network.ProxiedSources = restored.Network.ProxiedSources;
            var result = await SaveCoreAsync(merged, writeSchema: true, ct);
            if (result.IsFailure)
            {
                throw new IOException(result.Error?.Message);
            }
        }
        finally
        {
            _ioLock.Release();
        }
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

    public string ReadRawText()
    {
        try
        {
            if (File.Exists(_settingsFilePath))
            {
                return File.ReadAllText(_settingsFilePath);
            }
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            Serilog.Log.Warning(error, "[UnifiedSettings] Не удалось прочитать {Path}", _settingsFilePath);
        }

        return SettingsJsoncComposer.Compose(_current);
    }

    // ── Ядро чтения/записи (вызывается под _ioLock) ──

    private async Task<Result<TsundokuSettingsConfig>> LoadCoreAsync(CancellationToken ct)
    {
        if (!File.Exists(_settingsFilePath))
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation("Файл настроек отсутствует."));
        }

        string text;
        try
        {
            text = await File.ReadAllTextAsync(_settingsFilePath, ct);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation(
                $"Файл настроек недоступен: {error.Message}"));
        }

        if (!string.IsNullOrEmpty(_lastWrittenText) && string.Equals(text, _lastWrittenText, StringComparison.Ordinal))
        {
            // Наша же запись (вотчер на temp + rename): содержимое совпадает — перечитывать нечего.
            return Result<TsundokuSettingsConfig>.Success(_current);
        }

        var read = ReadSettings(text);
        if (!read.TryGetValue(out var parsed))
        {
            return read;
        }

        _current = parsed;
        await SyncToLegacyStoresAsync(parsed, ct);
        EnsureSchemaFile();
        Serilog.Log.Debug("[UnifiedSettings] Перечитан {Path}", _settingsFilePath);
        return Result<TsundokuSettingsConfig>.Success(parsed);
    }

    private async Task<Result<TsundokuSettingsConfig>> SaveCoreAsync(
        TsundokuSettingsConfig config, bool writeSchema, CancellationToken ct)
    {
        var text = SettingsJsoncComposer.Compose(config);
        try
        {
            await WriteAtomicallyAsync(_settingsFilePath, text, ct);
            if (writeSchema)
            {
                WriteSchemaFile();
            }
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or OperationCanceledException)
        {
            Serilog.Log.Warning(error, "[UnifiedSettings] Не удалось записать {Path}", _settingsFilePath);
            return Result<TsundokuSettingsConfig>.Failure(Error.Validation(
                $"Не удалось записать settings.jsonc: {error.Message}"));
        }

        _current = config;
        _lastWrittenText = text;
        await SyncToLegacyStoresAsync(config, ct);
        return Result<TsundokuSettingsConfig>.Success(config);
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

    /// <summary>Атомарная запись: temp-файл в том же каталоге + переименование с перезаписью.</summary>
    private static async Task WriteAtomicallyAsync(string path, string text, CancellationToken ct)
    {
        var directory = Path.GetDirectoryName(path);
        if (!string.IsNullOrEmpty(directory))
        {
            Directory.CreateDirectory(directory);
        }

        var tempPath = path + ".tmp";
        try
        {
            await File.WriteAllTextAsync(tempPath, text, Utf8NoBom, ct);
            for (var attempt = 1; ; attempt++)
            {
                try
                {
                    File.Move(tempPath, path, overwrite: true);
                    return;
                }
                catch (IOException) when (attempt < 3)
                {
                    await Task.Delay(120, ct);
                }
            }
        }
        finally
        {
            if (File.Exists(tempPath))
            {
                try
                {
                    File.Delete(tempPath);
                }
                catch (IOException)
                {
                }
            }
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
            await ReloadFromDiskAsync();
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
                disabled.Add(MediaMerger.NormalizeSourceKey(source));
            }
        }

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

    private static double ReadLegacyPace(string? stored, double fallback, double min, double max) =>
        double.TryParse(stored, CultureInfo.InvariantCulture, out var value) && value is >= 0.2 and <= 30.0
            ? Math.Clamp(value, min, max)
            : fallback;

    // ── Синхронизация unified → legacy (сохранение и горячая перечитка) ──

    /// <summary>
    /// Проталкивает снимок настроек в существующие хранилища и живые снимки: SQLite-строки
    /// AppSettingStore (их читают GetCategoryOrder, GetSourcePriority, GetReadingSettings и т.д.),
    /// снапшоты прокси и навигации, кэши приоритетов и статистики. Все записи идемпотентны.
    /// </summary>
    private async Task SyncToLegacyStoresAsync(TsundokuSettingsConfig config, CancellationToken ct)
    {
        try
        {
            using var scope = scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            var sources = config.SourcesAndSearch ?? new SourcesAndSearchSettings();

            if (sources.CategoryOrder is { Count: > 0 })
            {
                await AppSettingStore.SetAsync(
                    db, CategoryOrderKey, JsonSettings.Serialize(sources.CategoryOrder.ToArray()), ct);
            }

            if (sources.SourcePriorities is { Count: > 0 })
            {
                await AppSettingStore.SetAsync(db, SourcePriorityKey, JsonSettings.Serialize(
                    sources.SourcePriorities.ToDictionary(p => p.Key, p => p.Value.ToArray(), StringComparer.OrdinalIgnoreCase)), ct);
                priorityService.InvalidateCache();
            }

            if (sources.EnabledSources is { Count: > 0 })
            {
                var disabled = sources.EnabledSources
                    .Where(pair => !pair.Value)
                    .Select(pair => MediaMerger.NormalizeSourceKey(pair.Key))
                    .Where(id => !string.IsNullOrWhiteSpace(id))
                    .Distinct(StringComparer.OrdinalIgnoreCase)
                    .ToList();
                await AppSettingStore.SetAsync(db, DisabledSourcesKey, JsonSettings.Serialize(disabled), ct);
                priorityService.InvalidateCache();
            }

            if (sources.PromotedSubcategories is { Count: > 0 })
            {
                var (normalized, error) = PromotedSubcategory.NormalizeList(sources.PromotedSubcategories);
                if (error is null)
                {
                    await AppSettingStore.SetAsync(
                        db, NavigationCategoriesKey, JsonSettings.Serialize(normalized), ct);
                    navigationCategories.Update(normalized);
                }
                else
                {
                    Serilog.Log.Warning(
                        "[UnifiedSettings] Вынесенные подкатегории не прошли нормализацию, оставлены прежние: {Error}",
                        error);
                }
            }

            var pace = config.ReadingAndPace;
            if (pace is not null)
            {
                await AppSettingStore.SetAsync(
                    db,
                    GetReadingSettingsHandler.BookPageMinutesKey,
                    pace.BookMinutesPerPage.ToString("0.0#", CultureInfo.InvariantCulture),
                    ct);
                await AppSettingStore.SetAsync(
                    db,
                    GetReadingSettingsHandler.MangaChapterMinutesKey,
                    pace.MangaMinutesPerChapter.ToString("0.0#", CultureInfo.InvariantCulture),
                    ct);
                AdvancedStatsCalculator.InvalidateCache(cache);
                TasteProfileCalculator.InvalidateCache(cache);
            }

            var mappedCloseAction = (config.Window?.CloseBehavior) switch
            {
                "tray" => "minimize_to_tray",
                "exit" => "exit_all",
                "ask" => "ask",
                _ => null,
            };
            if (mappedCloseAction is not null)
            {
                await AppSettingStore.SetAsync(db, CloseActionKey, mappedCloseAction, ct);
            }

            await SyncProxyAsync(db, config.Network, ct);
        }
        catch (Exception error) when (error is not OperationCanceledException)
        {
            // Файл уже записан — сбой синхронизации не должен ломать сохранение настроек.
            Serilog.Log.Warning(error, "[UnifiedSettings] Синхронизация settings.jsonc с legacy-хранилищами частично не удалась");
        }
    }

    /// <summary>
    /// Перезаписывает JSON-блоб прокси, сохраняя зашифрованный пароль из существующего блоба
    /// (в settings.jsonc пароля нет и быть не должно), и обновляет живой снимок.
    /// </summary>
    private async Task SyncProxyAsync(AppDbContext db, NetworkSettings? network, CancellationToken ct)
    {
        if (network is null)
        {
            return;
        }

        var existing = await ProxySettingsStorage.ReadAsync(db, ct);
        var blob = new ProxySettingsBlob(
            network.ProxyUrl,
            network.ProxyUsername ?? string.Empty,
            existing.PasswordEncrypted,
            network.ProxyEnabled,
            [.. network.ProxiedSources]);
        await ProxySettingsStorage.WriteAsync(db, blob, ct);

        var (snapshot, error) = ProxySettingsSnapshot.Build(
            blob.Enabled,
            blob.Url,
            string.IsNullOrWhiteSpace(blob.Username) ? null : blob.Username,
            string.IsNullOrWhiteSpace(blob.PasswordEncrypted) ? null : encryption.Decrypt(blob.PasswordEncrypted),
            blob.Sources);
        if (error is null)
        {
            proxySettings.Update(snapshot);
        }
        else
        {
            Serilog.Log.Warning(
                "[UnifiedSettings] Адрес прокси из settings.jsonc не применён: {Error}", error);
        }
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
