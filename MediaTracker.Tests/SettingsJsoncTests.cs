using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Features.Settings.ResetData;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using MediaTracker.Server.Features.Settings;
using MediaTracker.Server.Features.Settings.ProxySettings;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Features.Settings.SaveCategoryOrder;
using MediaTracker.Server.Features.Settings.SaveSourcePriority;
using MediaTracker.Server.Features.Settings.ToggleSource;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Features.Settings.UnifiedConfig;
using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Common.Proxy;
using MediaTracker.Server.Infrastructure.ExternalApis.Offline;
using MediaTracker.Server.Infrastructure.Persistence;
using MediaTracker.Server.Infrastructure.Security;
using MediaTracker.Server.Infrastructure.Storage;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Единый файл настроек settings.jsonc: чтение JSONC с комментариями и висячими запятыми,
/// запись с восстановлением комментариев, round-trip всех секций, миграция из SQLite,
/// горячая перечитка и синхронизация с legacy-хендлерами.
/// </summary>
public class SettingsJsoncTests : IDisposable
{
    private readonly string _root = Path.Combine(
        Path.GetTempPath(), "tsundoku-jsonc-" + Guid.NewGuid().ToString("N"));

    [Fact]
    public void Read_WithLineAndBlockComments_AndTrailingCommas_ParsesCorrectly()
    {
        const string jsonc = """
            // ─── Шапка ───
            // Файл настроек с комментариями.
            {
                "$schema": "./settings.schema.json", // ссылка на схему

                /* Окно приложения:
                   размер и поведение закрытия */
                "window": {
                    "width": 1024,
                    "height": 768,
                    "x": 12,
                    "y": null,
                    "isMaximized": true,
                    "closeBehavior": "tray",
                },

                // Пресеты импорта с висячей запятой после последнего пресета.
                "importPresets": {
                    "anilist": {
                        "mode": "profile",
                        "lastUsername": "tsundoku-fan",
                        "selectedLists": ["watching", "completed",],
                        "selectedSites": [],
                        "skipDuplicates": true,
                        "addToList": false,
                        "targetListId": "d0b2a1a6-9f0e-4a54-8f7d-1c2b3a4d5e6f",
                    },
                },
            }
            """;

        var config = JsonSerializer.Deserialize(jsonc, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig);

        config.Should().NotBeNull();
        config!.Schema.Should().Be("./settings.schema.json");
        config.Window.Width.Should().Be(1024);
        config.Window.Height.Should().Be(768);
        config.Window.X.Should().Be(12);
        config.Window.Y.Should().BeNull();
        config.Window.IsMaximized.Should().BeTrue();
        config.Window.CloseBehavior.Should().Be("tray");
        config.ImportPresets.Should().ContainKey("anilist");
        var anilist = config.ImportPresets["anilist"];
        anilist.Mode.Should().Be("profile");
        anilist.LastUsername.Should().Be("tsundoku-fan");
        anilist.SelectedLists.Should().Equal("watching", "completed");
        anilist.SkipDuplicates.Should().BeTrue();
        anilist.AddToList.Should().BeFalse();
        anilist.TargetListId.Should().Be("d0b2a1a6-9f0e-4a54-8f7d-1c2b3a4d5e6f");
    }

    [Fact]
    public void Write_PreservesSectionComments_AndSchemaField()
    {
        var jsonc = SettingsJsoncComposer.Compose(new TsundokuSettingsConfig());

        jsonc.Should().Contain("\"$schema\"");
        jsonc.Should().Contain("./settings.schema.json");
        jsonc.Should().Contain("// ─── Окно приложения ───");
        jsonc.Should().Contain("// ─── Внешний вид ───");
        jsonc.Should().Contain("// ─── Хранилище ───");
        jsonc.Should().Contain("// ─── Сеть и прокси ───");
        jsonc.Should().Contain("// ─── Источники и поиск ───");
        jsonc.Should().Contain("// ─── Пресеты импорта ───");
        jsonc.Should().Contain("// ─── Чтение и темпы прогресса ───");
        jsonc.Should().Contain("// ─── Детали тайтла ───");
        jsonc.Should().Contain("// ─── Вид библиотеки ───");

        // Записанный файл обязан читаться обратно (JSONC-допустимые конструкции не ломают парсер).
        var roundTrip = JsonSerializer.Deserialize(jsonc, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig);
        roundTrip.Should().NotBeNull();
        roundTrip!.Window.Width.Should().Be(1440);
        roundTrip.Window.CloseBehavior.Should().Be("ask");
        roundTrip.Appearance.Language.Should().Be("ru");
        roundTrip.ReadingAndPace.BookMinutesPerPage.Should().Be(1.5);
    }

    [Fact]
    public async Task SearchAliases_AreReplacedByMergePatchAndRoundTripInJsonc()
    {
        using var harness = CreateStore();
        await harness.Store.InitializeAsync();
        using var initial = JsonDocument.Parse("""
            { "sourcesAndSearch": { "autoExternalSearch": false, "searchAliases": [{"alias":"st","target":"steam"},{"alias":"ма","target":"manga"}] } }
            """);
        (await harness.Store.PatchAsync(initial.RootElement, merge: true)).IsSuccess.Should().BeTrue();
        using var replace = JsonDocument.Parse("""
            { "sourcesAndSearch": { "searchAliases": [{"alias":"al","target":"anilist"}] } }
            """);
        (await harness.Store.PatchAsync(replace.RootElement, merge: true)).IsSuccess.Should().BeTrue();
        var saved = JsonSerializer.Deserialize(harness.Store.ReadRawText(), UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig)!;
        saved.SourcesAndSearch.SearchAliases.Should().Equal(new SearchAliasSetting("al", "anilist"));
        saved.SourcesAndSearch.AutoExternalSearch.Should().BeFalse();
        using var duplicate = JsonDocument.Parse("""
            { "sourcesAndSearch": { "searchAliases": [{"alias":"ST","target":"game"},{"alias":"st","target":"steam"}] } }
            """);
        (await harness.Store.PatchAsync(duplicate.RootElement, merge: true)).IsFailure.Should().BeTrue();
    }

    [Theory]
    [InlineData("{}", true)]
    [InlineData("""{ "quotesNotesSideBySide": false }""", false)]
    public void QuotesNotesAppearance_DefaultsOnlyIfAbsent(string appearance, bool expected)
    {
        var config = JsonSerializer.Deserialize(
            $$"""{ "appearance": {{appearance}} }""", UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig)!;
        config.Appearance.QuotesNotesSideBySide.Should().Be(expected);
    }

    [Fact]
    public void QuotesNotesAppearance_RoundTripsInJsonc()
    {
        const string input = """
            { "appearance": { "quotesNotesSideBySide": true, "quotesNotesRatio": 0.73 } }
            """;
        var config = JsonSerializer.Deserialize(input, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig)!;
        var jsonc = SettingsJsoncComposer.Compose(config);

        jsonc.Should().Contain("\"quotesNotesSideBySide\": true");
        jsonc.Should().Contain("\"quotesNotesRatio\": 0.73");
    }

    [Fact]
    public void RoundTrip_ImportPresets_Window_SourcesAndSearch_Appearance_KeepsAllValues()
    {
        var original = new TsundokuSettingsConfig
        {
            Window = new WindowSettings
            {
                Width = 1600,
                Height = 1000,
                X = 100,
                Y = 200,
                IsMaximized = true,
                CloseBehavior = "exit",
            },
            Appearance = new AppearanceSettings
            {
                Language = "en",
                Theme = "obsidian",
                AccentColor = "indigo",
                AppIcon = "alt",
                DefaultCastSize = "compact",
                DefaultStaffSize = "large",
                CastSizeByCategory = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
                {
                    ["anime"] = "compact",
                    ["manga"] = "large",
                },
                StaffSizeByCategory = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
                {
                    ["book"] = "compact",
                },
            },
            SourcesAndSearch = new SourcesAndSearchSettings
            {
                CategoryOrder = ["manga", "anime", "book", "game"],
                PromotedSubcategories =
                [
                    new PromotedSubcategory("comics", "Комиксы", "book", "Book", "format", "comics"),
                    new PromotedSubcategory("light-novels", "Ранобэ", "book", "Book", "format", "light_novel"),
                ],
                EnabledSources = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase)
                {
                    ["anilist"] = true,
                    ["kitsu"] = false,
                },
                SourcePriorities = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase)
                {
                    ["manga"] = ["mangadex", "anilist", "kitsu"],
                    ["book"] = ["openlibrary", "livelib"],
                },
            },
            ImportPresets = new Dictionary<string, ProviderImportPreset>(StringComparer.OrdinalIgnoreCase)
            {
                // У anilist — профильный импорт с выбранными списками.
                ["anilist"] = new ProviderImportPreset
                {
                    Mode = "profile",
                    LastUsername = "reader",
                    SelectedLists = ["watching", "paused", "dropped"],
                    SkipDuplicates = true,
                    AddToList = true,
                    TargetListId = "3f6c1e2a-77b4-4a0e-9d1c-5a6b7c8d9e0f",
                },
                // У mangalib — файловый импорт с выбранными сайтами экосистемы.
                ["mangalib"] = new ProviderImportPreset
                {
                    Mode = "file",
                    SelectedSites = ["1", "5", "3"],
                    SkipDuplicates = false,
                },
            },
            ReadingAndPace = new ReadingAndPaceSettings
            {
                BookMinutesPerPage = 2.25,
                MangaMinutesPerChapter = 6.0,
                NovelMinutesPerChapter = 5.5,
                ComicsMinutesPerChapter = 4.0,
                DefaultEpisodePace = 3,
                DefaultChapterPace = 7,
                DefaultPagePace = 25,
            },
            MediaDetail = new MediaDetailSettings
            {
                VoiceFavorites = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase)
                {
                    ["anime"] = ["AniLibria.TV", "Studio Band"],
                },
                CustomVoiceOptions = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase)
                {
                    ["manga"] = ["Оригинал со субтитрами"],
                },
                AutoRefreshIntervalDays = 10,
            },
            LibraryView = new LibraryViewSettings
            {
                DefaultSort = "title",
                SortDescending = false,
                DefaultGroupBy = "type",
                HomeClampRows = false,
                SortPriorities = [new SortPriorityRuleSetting { Criterion = "title", Direction = "asc" }],
                StatusGroupOrder = ["planned", "completed", "inProgress", "onHold", "dropped"],
            },
        };

        var jsonc = SettingsJsoncComposer.Compose(original);
        var parsed = JsonSerializer.Deserialize(jsonc, UnifiedSettingsJsonContext.Default.TsundokuSettingsConfig);

        parsed.Should().NotBeNull();
        parsed!.Schema.Should().Be(original.Schema);
        parsed.Window.Should().BeEquivalentTo(original.Window);
        parsed.Appearance.Should().BeEquivalentTo(original.Appearance);
        parsed.Storage.Should().BeEquivalentTo(original.Storage);
        parsed.Network.Should().BeEquivalentTo(original.Network);
        parsed.SourcesAndSearch.Should().BeEquivalentTo(original.SourcesAndSearch);
        parsed.ImportPresets.Should().BeEquivalentTo(original.ImportPresets);
        parsed.ReadingAndPace.Should().BeEquivalentTo(original.ReadingAndPace);
        parsed.MediaDetail.Should().BeEquivalentTo(original.MediaDetail);
        parsed.LibraryView.Should().BeEquivalentTo(original.LibraryView);

        // Ключевые поля разных пресетов не перепутались при записи.
        parsed.ImportPresets["anilist"].SelectedLists.Should().Equal("watching", "paused", "dropped");
        parsed.ImportPresets["mangalib"].SelectedSites.Should().Equal("1", "5", "3");
        parsed.ImportPresets["anilist"].TargetListId.Should().Be("3f6c1e2a-77b4-4a0e-9d1c-5a6b7c8d9e0f");
        parsed.ImportPresets["mangalib"].TargetListId.Should().BeNull();
    }

    [Fact]
    public void CentralSerializerContext_ReadsJsonc_AndSerializesUnifiedConfig()
    {
        // PUT/PATCH /api/settings/unified связывают тело через AppJsonSerializerContext:
        // он обязан терпеть комментарии и висячие запятые, чтобы UI мог прислать фрагмент файла.
        const string jsonc = """
            {
                // правка окна вручную
                "window": { "width": 800, "height": 600, },
            }
            """;

        var config = JsonSerializer.Deserialize(
            jsonc, MediaTracker.Server.Common.Json.AppJsonSerializerContext.Default.TsundokuSettingsConfig);

        config.Should().NotBeNull();
        config!.Window.Width.Should().Be(800);
        config.Window.Height.Should().Be(600);
    }

    [Fact]
    public void ApplyPatch_ReplacesOnlyProvidedSections()
    {
        var current = new TsundokuSettingsConfig();
        var patch = new UnifiedSettingsPatch(
            Window: new WindowSettings { CloseBehavior = "tray" },
            Appearance: null,
            Storage: null,
            Network: null,
            SourcesAndSearch: null,
            ImportPresets: null,
            ReadingAndPace: null,
            MediaDetail: null,
            LibraryView: new LibraryViewSettings { DefaultSort = "title" });

        var merged = current.ApplyPatch(patch);

        merged.Window.CloseBehavior.Should().Be("tray");
        merged.LibraryView.DefaultSort.Should().Be("title");
        // Незатронутые секции остались прежними.
        merged.Appearance.Language.Should().Be("ru");
        merged.ReadingAndPace.BookMinutesPerPage.Should().Be(1.5);
        merged.Window.Width.Should().Be(1440);
        // Оригинальный снимок не испорчен.
        current.Window.CloseBehavior.Should().Be("ask");
        current.LibraryView.DefaultSort.Should().Be("updatedAt");
    }

    [Fact]
    public void SchemaComposer_ProducesValidJsonSchema_WithEnums()
    {
        var schema = SettingsSchemaComposer.Compose();

        using var document = JsonDocument.Parse(schema);
        var root = document.RootElement;
        root.GetProperty("$schema").GetString().Should().Be("https://json-schema.org/draft/2020-12/schema");
        root.GetProperty("type").GetString().Should().Be("object");

        var closeBehavior = root.GetProperty("properties")
            .GetProperty("window")
            .GetProperty("properties")
            .GetProperty("closeBehavior");
        closeBehavior.GetProperty("enum").EnumerateArray()
            .Select(value => value.GetString())
            .Should().BeEquivalentTo(["ask", "tray", "exit"]);

        var importPreset = root.GetProperty("properties")
            .GetProperty("importPresets")
            .GetProperty("additionalProperties");
        importPreset.GetProperty("properties").EnumerateObject().Should().NotBeEmpty();
    }

    [Fact]
    public async Task InitializeAsync_MigratesLegacySqlite_AndWritesCommentedFile()
    {
        using var harness = CreateStore(appDirectoryMode: "portable", legacyCloseAction: "minimize_to_tray");
        var store = harness.Store;

        await store.InitializeAsync();

        var filePath = Path.Combine(harness.AppDir, "settings.jsonc");
        File.Exists(filePath).Should().BeTrue("при первом старте settings.jsonc мигрирует из SQLite и storage-config");
        File.Exists(Path.Combine(harness.AppDir, "settings.schema.json")).Should().BeTrue();

        var raw = File.ReadAllText(filePath);
        raw.Should().Contain("// ─── Окно приложения ───");
        raw.Should().Contain("\"$schema\"");

        store.Current.Window.CloseBehavior.Should().Be("tray", "minimize_to_tray мигрирует в \"tray\"");
        store.Current.Storage.Mode.Should().Be("portable");
        store.Current.ReadingAndPace.BookMinutesPerPage.Should().Be(2.5, "мигрирует Reading_BookPageMinutes");
        store.Current.SourcesAndSearch.CategoryOrder.Should().Equal("book", "manga");
        store.Current.SourcesAndSearch.SourcePriorities.Should().NotBeEmpty("приоритеты дополняются дефолтными");
        store.Current.SourcesAndSearch.PromotedSubcategories.Should().Contain(c => c.Id == "comics");

        // Миграция двусторонне консистентна: перечитка файла даёт тот же снимок.
        var reloaded = await store.ReloadFromDiskAsync();
        reloaded.TryGetValue(out var reloadedConfig).Should().BeTrue();
        reloadedConfig!.Window.CloseBehavior.Should().Be("tray");
    }

    [Fact]
    public async Task MergePatch_ConcurrentEditsToOneSectionPreserveBoth()
    {
        using var harness = CreateStore();
        await harness.Store.InitializeAsync();
        using var width = JsonDocument.Parse("""{"window":{"width":1280}}""");
        using var height = JsonDocument.Parse("""{"window":{"height":800}}""");
        var updates = await Task.WhenAll(
            harness.Store.PatchAsync(width.RootElement, merge: true),
            harness.Store.PatchAsync(height.RootElement, merge: true));

        updates.Should().OnlyContain(result => result.IsSuccess);
        harness.Store.Current.Window.Width.Should().Be(1280);
        harness.Store.Current.Window.Height.Should().Be(800);
        harness.Store.Current.ReadingAndPace.BookMinutesPerPage.Should().Be(2.5);
    }

    [Fact]
    public async Task HotReload_ExternalEdit_UpdatesSnapshot_AndLegacyStores()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();

        var filePath = Path.Combine(harness.AppDir, "settings.jsonc");
        // В мигрированном файле темп = 2.5 (перенесён из legacy-ключа Reading_BookPageMinutes).
        var edited = File.ReadAllText(filePath)
            .Replace("\"closeBehavior\": \"tray\"", "\"closeBehavior\": \"exit\"")
            .Replace("\"bookMinutesPerPage\": 2.5", "\"bookMinutesPerPage\": 3.5");
        edited.Should().NotContain("\"closeBehavior\": \"tray\"", "тест правит существующий файл, а не пишет новый");
        File.WriteAllText(filePath, edited);

        var reloaded = await store.ReloadFromDiskAsync();
        reloaded.TryGetValue(out var config).Should().BeTrue();
        config!.Window.CloseBehavior.Should().Be("exit");
        config.ReadingAndPace.BookMinutesPerPage.Should().Be(3.5);
        store.Current.Window.CloseBehavior.Should().Be("exit");

        // Изменения проталкиваются в существующие хендлеры (они читают SQLite).
        await using var db = new AppDbContext(harness.ConnectionString);
        var closeAction = await AppSettingStore.ReadAsync(db, "App_CloseAction");
        closeAction.Should().Be("exit_all");
        var bookPace = await AppSettingStore.ReadAsync(db, "Reading_BookPageMinutes");
        bookPace.Should().Be("3.5");
    }

    [Fact]
    public async Task HotReload_Watcher_PicksUpNoteepadEdit()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();

        var filePath = Path.Combine(harness.AppDir, "settings.jsonc");
        var edited = File.ReadAllText(filePath).Replace(
            "\"defaultGroupBy\": \"status\"", "\"defaultGroupBy\": \"type\"");
        File.WriteAllText(filePath, edited);

        // Вотчер с debounce 300 мс: ждём до 5 секунд, опрашивая снимок.
        var deadline = DateTime.UtcNow.AddSeconds(5);
        while (store.Current.LibraryView.DefaultGroupBy != "type" && DateTime.UtcNow < deadline)
        {
            await Task.Delay(100);
        }

        store.Current.LibraryView.DefaultGroupBy.Should().Be("type");

        // The watcher publishes the snapshot before synchronizing SQLite. Wait for
        // the serialized reload only after asserting that the watcher did publish it.
        (await store.ReloadFromDiskAsync()).IsSuccess.Should().BeTrue();
    }

    [Fact]
    public async Task SaveAsync_Validates_AndAtomicallyWrites_WithLegacySync()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();

        var invalid = store.Current.Clone();
        invalid.Window.CloseBehavior = "banana";
        invalid.ReadingAndPace.BookMinutesPerPage = 99;
        var rejected = await store.SaveAsync(invalid);
        rejected.IsFailure.Should().BeTrue("невалидные значения не проходят валидацию");
        rejected.Error!.Message.Should().Contain("closeBehavior");
        rejected.Error.Message.Should().Contain("bookMinutesPerPage");
        store.Current.Window.CloseBehavior.Should().Be("tray", "снимок не меняется при отказе");

        var valid = store.Current.Clone();
        valid.Window.CloseBehavior = "tray";
        valid.SourcesAndSearch.EnabledSources["anilist"] = false;
        valid.SourcesAndSearch.SourcePriorities["manga"] = ["mangadex", "anilist"];
        valid.ImportPresets["mal"] = new ProviderImportPreset
        {
            Mode = "file",
            SkipDuplicates = true,
        };
        var saved = await store.SaveAsync(valid);
        saved.TryGetValue(out var savedConfig).Should().BeTrue();
        savedConfig!.Window.CloseBehavior.Should().Be("tray");

        // Файл на диске содержит новое значение и комментарии.
        var raw = File.ReadAllText(Path.Combine(harness.AppDir, "settings.jsonc"));
        raw.Should().Contain("\"closeBehavior\": \"tray\"");
        raw.Should().Contain("// ─── Пресеты импорта ───");

        // Новый экземпляр магазина на тех же путях читает файл (переносимость).
        using var secondHarness = CreateStore(existingRoot: _root);
        await secondHarness.Store.InitializeAsync();
        secondHarness.Store.Current.ImportPresets.Should().ContainKey("mal");
        secondHarness.Store.Current.ImportPresets["mal"].SkipDuplicates.Should().BeTrue();
        secondHarness.Store.Current.SourcesAndSearch.EnabledSources["anilist"].Should().BeFalse();

        // Синхронизация legacy-хендлеров: приоритеты и выключенный источник попали в SQLite.
        await using var db = new AppDbContext(harness.ConnectionString);
        var priority = await AppSettingStore.ReadAsync(db, "SourcePriority");
        priority.Should().Contain("mangadex");
        var disabled = await AppSettingStore.ReadAsync(db, "DisabledSources");
        disabled.Should().Contain("anilist");
        var closeAction = await AppSettingStore.ReadAsync(db, "App_CloseAction");
        closeAction.Should().Be("minimize_to_tray", "closeBehavior \"tray\" синхронизируется в legacy-ключ");
    }

    [Fact]
    public async Task SaveRawAsync_ImportsJsoncText_WithComments()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();

        const string imported = """
            // Настройки с другого устройства
            {
                "$schema": "./settings.schema.json",
                "window": { "closeBehavior": "exit", },
                "appearance": { "language": "en", },
            }
            """;

        var result = await store.SaveRawAsync(imported);
        result.TryGetValue(out var saved).Should().BeTrue();
        saved!.Window.CloseBehavior.Should().Be("exit");
        saved.Appearance.Language.Should().Be("en");
        // Незаполненные секции импорта не потерялись — файл печатается целиком с комментариями.
        File.ReadAllText(Path.Combine(harness.AppDir, "settings.jsonc"))
            .Should().Contain("// ─── Чтение и темпы прогресса ───");
    }

    [Fact]
    public void Validate_RejectsBadEnumAndBounds()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        var config = new TsundokuSettingsConfig
        {
            Window = new WindowSettings { Width = 100, CloseBehavior = "minimize" },
            Storage = new StorageSettings { Mode = "custom" },
            Network = new NetworkSettings { ProxyEnabled = true, ProxyUrl = "ftp://bad" },
            ReadingAndPace = new ReadingAndPaceSettings { BookMinutesPerPage = 0.05, DefaultPagePace = 0 },
            MediaDetail = new MediaDetailSettings { AutoRefreshIntervalDays = 400 },
            LibraryView = new LibraryViewSettings { DefaultSort = "Bad Sort!", DefaultGroupBy = "статус" },
        };

        var errors = store.Validate(config);

        errors.Should().Contain(e => e.Contains("window.width"));
        errors.Should().Contain(e => e.Contains("window.closeBehavior"));
        errors.Should().Contain(e => e.Contains("storage.customPath"));
        errors.Should().Contain(e => e.Contains("network.proxyUrl"));
        errors.Should().Contain(e => e.Contains("readingAndPace.bookMinutesPerPage"));
        errors.Should().Contain(e => e.Contains("readingAndPace.defaultPagePace"));
        errors.Should().Contain(e => e.Contains("mediaDetail.autoRefreshIntervalDays"));
        errors.Should().Contain(e => e.Contains("libraryView.defaultSort"));
        errors.Should().Contain(e => e.Contains("libraryView.defaultGroupBy"));
        // Клиентские слаги (Flutter-словарь сортировок) валидны:
        var clientView = new TsundokuSettingsConfig
        {
            LibraryView = new LibraryViewSettings { DefaultSort = "newest", DefaultGroupBy = "type" },
        };
        store.Validate(clientView).Should().NotContain(e => e.Contains("libraryView"));
        store.Validate(new TsundokuSettingsConfig()).Should().BeEmpty();
    }

    [Theory]
    [InlineData("serialize")]
    [InlineData("invalid-output")]
    [InlineData("publish")]
    [InlineData("commit")]
    public async Task FailedSave_PreservesCommittedFileRowsAndSnapshotAcrossRestart(string fault)
    {
        using (var harness = CreateStore())
        {
            var store = harness.Store;
            await store.InitializeAsync();
            var original = await File.ReadAllTextAsync(store.SettingsFilePath);
            using var db = new AppDbContext(harness.ConnectionString);
            await db.EnsureSchemaAsync();
            var replaced = false;
            var publish = store.Publish;
            store.Publish = (temp, target, previous) =>
            {
                Path.GetDirectoryName(temp).Should().Be(Path.GetDirectoryName(target));
                if (fault == "publish") throw new IOException("injected replacement failure");
                publish(temp, target, previous);
                replaced = true;
            };
            if (fault == "serialize") store.Compose = _ => throw new JsonException("injected serializer failure");
            if (fault == "invalid-output") store.Compose = _ => "{";
            if (fault == "commit")
            {
                // A deferred FK fails COMMIT, after the file has been published.
                using var command = db.Connection.CreateCommand();
                command.CommandText = """
                    CREATE TABLE parent (id INTEGER PRIMARY KEY);
                    CREATE TABLE child (id INTEGER REFERENCES parent(id) DEFERRABLE INITIALLY DEFERRED);
                    CREATE TRIGGER reject_commit AFTER UPDATE ON Settings WHEN NEW.Key = 'Reading_BookPageMinutes'
                    BEGIN INSERT INTO child VALUES (1); END;
                    """;
                await command.ExecuteNonQueryAsync();
            }

            var edit = store.Current.Clone();
            edit.ReadingAndPace.BookMinutesPerPage = 7;
            edit.Window.CloseBehavior = "exit";
            (await store.SaveAsync(edit)).IsFailure.Should().BeTrue();
            replaced.Should().Be(fault == "commit");
            store.Current.Window.CloseBehavior.Should().Be("tray");
            (await File.ReadAllTextAsync(store.SettingsFilePath)).Should().Be(original);
            (await db.GetSettingAsync("Reading_BookPageMinutes")).Should().Be("2.5");
            (await db.GetSettingAsync("App_CloseAction")).Should().Be("minimize_to_tray");
            Directory.GetFiles(harness.AppDir, "*.tmp*").Should().BeEmpty();

            if (fault == "commit")
            {
                using var command = db.Connection.CreateCommand();
                command.CommandText = "DROP TRIGGER reject_commit;";
                await command.ExecuteNonQueryAsync();
            }
        }

        using var restart = CreateStore(seed: false);
        await restart.Store.InitializeAsync(requireReadableFile: true);
        restart.Store.Current.Window.CloseBehavior.Should().Be("tray");
        restart.Store.Current.ReadingAndPace.BookMinutesPerPage.Should().Be(2.5);
    }

    [Fact]
    public async Task LegacyBackup_ReadsRestoredRowsBeforeApplyingRetainedFile()
    {
        using var harness = CreateStore();
        await File.WriteAllTextAsync(harness.Store.SettingsFilePath, """
            { "readingAndPace": { "bookMinutesPerPage": 9 }, "network": { "authRequirementMode": "always" } }
            """);
        await harness.Store.InitializeAsync(restoreLegacySettings: true);

        harness.Store.Current.ReadingAndPace.BookMinutesPerPage.Should().Be(2.5);
        harness.Store.Current.Network.AuthRequirementMode.Should().Be("always");
        using var db = new AppDbContext(harness.ConnectionString);
        (await db.GetSettingAsync("Reading_BookPageMinutes")).Should().Be("2.5");
    }

    [Fact]
    public async Task Reload_ValidatesExternalEditsAndRecognizesReturnToAnEarlierFile()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();
        var initial = store.ReadRawText();
        await File.WriteAllTextAsync(store.SettingsFilePath, """{"window":{"width":1280}}""");
        (await store.ReloadFromDiskAsync()).IsSuccess.Should().BeTrue();
        await File.WriteAllTextAsync(store.SettingsFilePath, """{"network":{"authRequirementMode":"bad"}}""");
        (await store.ReloadFromDiskAsync()).IsFailure.Should().BeTrue();
        store.Current.Window.Width.Should().Be(1280);
        await File.WriteAllTextAsync(store.SettingsFilePath, initial);
        (await store.ReloadFromDiskAsync()).IsSuccess.Should().BeTrue();
        store.Current.Window.Width.Should().Be(1440);
    }

    [Theory]
    [InlineData("""{"_serverUrl":"fixture","network":{}}""")]
    [InlineData("""{"_profileId":"fixture",}""")]
    [InlineData("""{"_authenticated":true}""")]
    [InlineData("""{"window":{"width":-1}}""")]
    [InlineData("{")]
    public async Task Migration_LeavesMalformedLegacyFilesAndFlutterProfileMirrorsUntouched(string text)
    {
        using var harness = CreateStore();
        var legacy = Path.Combine(_root, "legacy.jsonc");
        await File.WriteAllTextAsync(legacy, text);
        (await harness.Store.ReadLegacyFileAsync(legacy, default)).Should().BeNull();
        (await File.ReadAllTextAsync(legacy)).Should().Be(text);
        await File.WriteAllTextAsync(legacy, """{"window":{"width":1320}}""");
        (await harness.Store.ReadLegacyFileAsync(legacy, default))!.Window.Width.Should().Be(1320);
    }

    [Fact]
    public async Task LegacyWriters_SerializeWithReloadAndPatches_WithoutLosingUnrelatedFields()
    {
        using (var harness = CreateStore())
        {
            var store = harness.Store;
            await store.InitializeAsync();
            var reading = new SaveReadingSettingsHandler(store);
            using var patch = JsonDocument.Parse("""{"readingAndPace":{"defaultPagePace":72}}""");
            var gate = await store.LockSnapshotAsync(default);
            var first = reading.HandleAsync(new(2, 6), default);
            var other = store.PatchAsync(patch.RootElement, merge: true);
            var second = reading.HandleAsync(new(3.125, 8.625), default);
            var reload = store.ReloadFromDiskAsync();
            try
            {
                first.IsCompleted.Should().BeFalse();
                other.IsCompleted.Should().BeFalse();
                second.IsCompleted.Should().BeFalse();
                reload.IsCompleted.Should().BeFalse();
            }
            finally
            {
                gate.Dispose();
            }

            (await first).IsSuccess.Should().BeTrue();
            (await other).IsSuccess.Should().BeTrue();
            (await second).IsSuccess.Should().BeTrue();
            (await reload).IsSuccess.Should().BeTrue();
            using var db = new AppDbContext(harness.ConnectionString);
            var saved = await new GetReadingSettingsHandler(db).HandleAsync(default);
            saved.Value.Should().Be(new ReadingSettingsDto(3.125, 8.625));
            store.Current.ReadingAndPace.DefaultPagePace.Should().Be(72);
            store.Current.ReadingAndPace.BookMinutesPerPage.Should().Be(3.125);
        }

        using var restart = CreateStore(seed: false);
        await restart.Store.InitializeAsync(requireReadableFile: true);
        restart.Store.Current.ReadingAndPace.MangaMinutesPerChapter.Should().Be(8.625);
        restart.Store.Current.ReadingAndPace.DefaultPagePace.Should().Be(72);
    }

    [Fact]
    public async Task SourceAndProxyEdits_PreserveTogglesAndCiphertextAndClearEmptyProjections()
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();
        var proxy = harness.Provider.GetRequiredService<IProxySettingsService>();
        var save = new SaveProxySettingsHandler(store, proxy);
        var route = new ToggleSourceProxyHandler(store);
        var enabled = new ToggleSourceHandler(store);
        var priorities = harness.Provider.GetRequiredService<ISourcePriorityService>();
        var request = new SaveProxySettingsCommand(true, "http://localhost:9000", "test", "secret-for-fixture", []);
        (await save.HandleAsync(request, default)).IsSuccess.Should().BeTrue();
        using var db = new AppDbContext(harness.ConnectionString);
        var cipher = (await ProxySettingsStorage.ReadAsync(db, default)).PasswordEncrypted;
        cipher.Should().NotBeNullOrEmpty();
        (await save.HandleAsync(request with { Password = null }, default)).IsSuccess.Should().BeTrue();
        (await priorities.GetDisabledSourcesAsync(default)).Should().BeEmpty();

        var changes = await Task.WhenAll(
            route.HandleAsync(new("tmdb", true), default),
            route.HandleAsync(new("anilist", true), default));
        changes.Should().OnlyContain(change => change.IsSuccess);
        var toggles = await Task.WhenAll(
            enabled.HandleAsync(new("tmdb", false), default),
            enabled.HandleAsync(new("offline:anilist.db", false), default));
        toggles.Should().OnlyContain(change => change.IsSuccess);

        (await new SaveNavigationCategoriesHandler(store).HandleAsync(new([]), default)).IsSuccess.Should().BeTrue();
        (await new SaveCategoryOrderHandler(store).HandleAsync(new(["anime", "book"]), default)).IsSuccess.Should().BeTrue();
        (await new SaveSourcePriorityHandler(store).HandleAsync(new(new() { ["anime"] = ["anilist"] }), default))
            .IsSuccess.Should().BeTrue();

        proxy.Current.ProxiedSources.Should().BeEquivalentTo(new[] { "tmdb", "anilist" });
        (await ProxySettingsStorage.ReadAsync(db, default)).PasswordEncrypted.Should().Be(cipher);
        store.ReadRawText().Should().NotContain(request.Password!).And.NotContain(cipher!);
        (await db.GetSettingAsync("App_NavigationCategories")).Should().Be("[]");
        (await priorities.GetDisabledSourcesAsync(default)).Should().BeEquivalentTo(new[] { "tmdb", "offline:anilist.db" });
        store.Current.SourcesAndSearch.CategoryOrder.Should().Equal("anime", "book");
        store.Current.SourcesAndSearch.SourcePriorities["anime"].Should().Equal("anilist");

        (await save.HandleAsync(request with { Password = "" }, default)).IsSuccess.Should().BeTrue();
        (await ProxySettingsStorage.ReadAsync(db, default)).PasswordEncrypted.Should().BeNull();
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task LibraryReset_SharesTheCommitBoundaryAndPreservesJsonOnlyFields(bool keepKeys)
    {
        using var harness = CreateStore();
        var store = harness.Store;
        await store.InitializeAsync();
        var paths = harness.Provider.GetRequiredService<AppPaths>();
        var options = Options.Create(new ExternalApiOptions { SteamApiKey = "fixture" });
        using var db = new AppDbContext(harness.ConnectionString);
        using var cache = new MemoryCache(new MemoryCacheOptions());
        using var search = new SearchCacheService(paths);
        using var http = new HttpClient();
        var reset = new ResetDataHandler(db, paths, options, cache, search,
            new ImageStorageService(http, paths, NullLogger<ImageStorageService>.Instance), settings: store);
        await db.CreateCustomListAsync(new CustomList { Name = "fixture library" });
        var encrypted = harness.Provider.GetRequiredService<IEncryptionService>().Encrypt("fixture");
        await AppSettingStore.SetAsync(db, "ApiKey_steam", encrypted);
        var config = store.Current.Clone();
        config.Window.Width = 1360;
        config.Network.AuthRequirementMode = "always";
        config.SourcesAndSearch.EnabledSources["tmdb"] = false;
        config.ImportPresets["anilist"] = new ProviderImportPreset { SkipDuplicates = false };
        (await store.SaveAsync(config)).IsSuccess.Should().BeTrue();
        var proxy = new SaveProxySettingsHandler(store, harness.Provider.GetRequiredService<IProxySettingsService>());
        (await proxy.HandleAsync(new(true, "http://localhost:9000", null, "fixture", []), default)).IsSuccess.Should().BeTrue();

        var publish = store.Publish;
        store.Publish = (_, _, _) => throw new IOException("injected replacement failure");
        (await reset.HandleAsync(new(keepKeys), default)).IsFailure.Should().BeTrue();
        (await db.GetCustomListsAsync()).Should().ContainSingle();
        (await db.GetSettingAsync("ApiKey_steam")).Should().Be(encrypted);
        options.Value.SteamApiKey.Should().Be("fixture");
        store.Current.SourcesAndSearch.EnabledSources["tmdb"].Should().BeFalse();

        store.Publish = publish;
        (await reset.HandleAsync(new(keepKeys), default)).IsSuccess.Should().BeTrue();
        (await db.GetCustomListsAsync()).Should().BeEmpty();
        (await db.GetSettingAsync("ApiKey_steam")).Should().Be(keepKeys ? encrypted : null);
        options.Value.SteamApiKey.Should().Be(keepKeys ? "fixture" : "");
        ((await ProxySettingsStorage.ReadAsync(db, default)).PasswordEncrypted is not null).Should().Be(keepKeys);
        store.Current.Network.AuthRequirementMode.Should().Be("always");
        store.Current.ImportPresets["anilist"].SkipDuplicates.Should().BeFalse();
        store.Current.Window.Width.Should().Be(1360);
        store.Current.SourcesAndSearch.EnabledSources.Should().BeEmpty();
        (await db.GetSettingAsync("DisabledSources")).Should().Be("[]");
    }

    [Fact]
    public async Task OfflineToggles_UseTheCommittedPriorityGenerationWithoutASecondCache()
    {
        using var harness = CreateStore();
        await harness.Store.InitializeAsync();
        var priority = harness.Provider.GetRequiredService<ISourcePriorityService>();
        var manager = harness.Provider.GetRequiredService<OfflineDatabaseManager>();
        var toggle = new ToggleSourceHandler(harness.Store);
        const string id = "offline:anilist.db";
        var before = await manager.GetDisabledSourcesAsync(default);
        before.Should().NotContain(id);
        (await toggle.HandleAsync(new(id, false), default)).IsSuccess.Should().BeTrue();
        var after = await manager.GetDisabledSourcesAsync(default);
        after.Should().BeSameAs(await priority.GetDisabledSourcesAsync(default));
        after.Should().Contain(id);
        before.Should().NotContain(id);
        (await toggle.HandleAsync(new(id, true), default)).IsSuccess.Should().BeTrue();
        (await manager.GetDisabledSourcesAsync(default)).Should().NotContain(id);
    }

    private TestHarness CreateStore(
        string appDirectoryMode = "default",
        string? legacyCloseAction = null,
        string? existingRoot = null, bool seed = true)
    {
        var root = existingRoot ?? _root;
        var appDir = Path.Combine(root, "app");
        var dataDir = Path.Combine(root, "data");
        Directory.CreateDirectory(appDir);
        Directory.CreateDirectory(dataDir);
        var connectionString = new SqliteConnectionStringBuilder
        {
            DataSource = Path.Combine(dataDir, "tracker.db"),
            Pooling = false,
        }.ToString();

        // Legacy-ключи, из которых мигрирует settings.jsonc при первом старте.
        using (var db = MediaFixtures.CreateDatabase(connectionString))
        {
            if (seed)
            {
                AppSettingStore.SetAsync(
                    db, "SearchCategoryOrder", JsonSerializer.Serialize(new[] { "book", "manga" })).GetAwaiter().GetResult();
                if (legacyCloseAction is not null)
                {
                    AppSettingStore.SetAsync(db, "App_CloseAction", legacyCloseAction).GetAwaiter().GetResult();
                }

                AppSettingStore.SetAsync(db, "Reading_BookPageMinutes", "2.5").GetAwaiter().GetResult();
                AppSettingStore.SetAsync(db, "App_NavigationCategories", JsonSettings.Serialize(new[]
                {
                    new PromotedSubcategory("comics", "Комиксы", "book", "Book", "format", "comics"),
                })).GetAwaiter().GetResult();
            }
        }

        var appPaths = new AppPaths(dataDir, isDevelopment: false, hasExplicitDataDir: true, mode: appDirectoryMode);
        var services = new ServiceCollection();
        services.AddSingleton(appPaths);
        services.AddLogging();
        services.AddMemoryCache();
        services.AddScoped<AppDbContext>(_ => new AppDbContext(connectionString));
        services.AddSingleton<IEncryptionService, EncryptionService>();
        services.AddSingleton<IProxySettingsService, ProxySettingsService>();
        services.AddSingleton<INavigationCategoriesService, NavigationCategoriesService>();
        services.AddSingleton<OfflineDatabaseManager>();
        services.AddSingleton<ISourcePriorityService, SourcePriorityService>();
        services.AddSingleton(sp => new SettingsJsoncStore(
            sp.GetRequiredService<AppPaths>(),
            sp.GetRequiredService<IServiceScopeFactory>(),
            sp.GetRequiredService<IEncryptionService>(),
            sp.GetRequiredService<IProxySettingsService>(),
            sp.GetRequiredService<INavigationCategoriesService>(),
            sp.GetRequiredService<ISourcePriorityService>(),
            sp.GetRequiredService<IMemoryCache>(),
            appDirectoryOverride: appDir));
        services.AddSingleton<IUnifiedSettingsService>(sp => sp.GetRequiredService<SettingsJsoncStore>());
        var provider = services.BuildServiceProvider();

        return new TestHarness(
            provider.GetRequiredService<SettingsJsoncStore>(),
            provider,
            appDir,
            connectionString,
            root);
    }

    private sealed record TestHarness(
        SettingsJsoncStore Store,
        ServiceProvider Provider,
        string AppDir,
        string ConnectionString,
        string Root) : IDisposable
    {
        public void Dispose()
        {
            Store.Dispose();
            Provider.Dispose();
        }
    }

    public void Dispose()
    {
        if (Directory.Exists(_root))
        {
            Directory.Delete(_root, recursive: true);
        }
    }
}
