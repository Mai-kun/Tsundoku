using System.Collections.Immutable;
using System.Data.Common;
using FluentAssertions;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Settings.GenreQuarantine;
using MediaTracker.Server.Infrastructure.Persistence;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Заглушка-приёмник карантина: собирает «промахи» резолвинга в память, чтобы тесты
/// проверяли факт карантина без БД.
/// </summary>
public sealed class RecordingQuarantineSink : IGenreQuarantineSink
{
    public List<(string? Provider, string NormalizedTag, string RawSample)> Records { get; } = [];

    public void Record(string? provider, string normalizedTag, string rawSample) =>
        Records.Add((provider, normalizedTag, rawSample));
}

/// <summary>
/// Zero-allocation GenreResolver: 4-ступенчатый пайплайн, маппинг «один ко многим»,
/// приоритет providers, фильтрация ignored и форматов, карантин неизвестных тегов,
/// идемпотентность и нормализация (ё → е, дефисы/подчёркивания/слэши).
/// </summary>
public class GenreResolverTests
{
    private static ImmutableArray<string> Resolve(string tag, string? providerId = null) =>
        GenreResolver.Resolve(tag, providerId);

    private static string[] Slugs(params string[] tags) =>
        tags.SelectMany(t => Resolve(t)).ToArray();

    // ---- Шаг 3: глобальные алиасы, маппинг «один ко многим» ----

    [Fact]
    public void Resolve_OneToManyAlias_ProducesBothSlugs()
    {
        Resolve("приключенческий боевик").Should().BeEquivalentTo(["action", "adventure"]);
        Resolve("action adventure").Should().BeEquivalentTo(["action", "adventure"]);
        Resolve("sci fi fantasy").Should().BeEquivalentTo(["sci_fi", "fantasy"]);
        // TMDB TV: единый жанр "Action & Adventure" раскладывается на два канонических слага.
        Resolve("10759", "tmdb").Should().BeEquivalentTo(["action", "adventure"]);
    }

    [Fact]
    public void Resolve_SubgenreStaysItself_ParentsOnlyForAggregation()
    {
        // Поджанр попадает в Genres своим слагом...
        Resolve("киберпанк").Should().BeEquivalentTo(["cyberpunk"]);
        Resolve("махо-сёдзё").Should().BeEquivalentTo(["mahou_shoujo"]);
        // ...а родители подключаются только при агрегации широкой статистики.
        GenreResolver.WithParents(["cyberpunk"]).Should().BeEquivalentTo(["cyberpunk", "sci_fi"]);
        GenreResolver.WithParents(["mahou_shoujo"]).Should().BeEquivalentTo(["mahou_shoujo", "fantasy"]);
    }

    // ---- Шаг 1: приоритетные маппинги источников ----

    [Fact]
    public void Resolve_ProviderNumericId_TakesPriority()
    {
        Resolve("28", "tmdb").Should().BeEquivalentTo(["action"]);
        Resolve("878", "tmdb").Should().BeEquivalentTo(["sci_fi"]);
        Resolve("10765", "tmdb").Should().BeEquivalentTo(["sci_fi", "fantasy"]);
        Resolve("sci-fi", "tmdb").Should().BeEquivalentTo(["sci_fi"]);

        // Без контекста источника числовой ID — нераспознанный тег (и карантин).
        var sink = UseSink();
        try
        {
            Resolve("28").Should().BeEmpty();
            sink.Records.Should().Contain(r => r.NormalizedTag == "28");
        }
        finally
        {
            ResetSink();
        }
    }

    // ---- Шаг 2: чёрный список ----

    [Fact]
    public void Resolve_IgnoredJunk_IsDropped_WithoutQuarantine()
    {
        var sink = UseSink();
        try
        {
            Resolve("hd").Should().BeEmpty();
            Resolve("новинки").Should().BeEmpty();
            Resolve("в цвете").Should().BeEmpty();
            Resolve("приключенческие игры").Should().BeEmpty();
            Resolve("  HD  ").Should().BeEmpty();
            // Тег мусора известен — в карантин не пишется.
            sink.Records.Should().BeEmpty();
        }
        finally
        {
            ResetSink();
        }
    }

    // ---- Фильтрация по kind: форматы не попадают в Genres ----

    [Fact]
    public void Resolve_FormatTags_NeverEnterGenres()
    {
        Resolve("Аниме").Should().BeEmpty();
        Resolve("Книга").Should().BeEmpty();
        Resolve("Манга").Should().BeEmpty();
        Resolve("Комиксы").Should().BeEmpty();
        Resolve("ранобэ").Should().BeEmpty();
    }

    [Fact]
    public void ResolveForFilter_IncludesFormats_ForSidebarCategories()
    {
        ResolveForFilterList("Комиксы").Should().BeEquivalentTo(["comics"]);
        ResolveForFilterList("ранобэ").Should().BeEquivalentTo(["light_novel"]);
        ResolveForFilterList("Фэнтези").Should().BeEquivalentTo(["fantasy"]);
        // Фильтрация по имени тайтла и по слагу ведёт к одному и тому же канону.
        ResolveForFilterList("sci fi").Should().BeEquivalentTo(["sci_fi"]);
    }

    // ---- Шаг 4: карантин ----

    [Fact]
    public void Resolve_UnknownTag_GoesToQuarantine_AndNeverToGenres()
    {
        var sink = UseSink();
        try
        {
            Resolve("космическая корзина").Should().BeEmpty();
            sink.Records.Should().Contain(r =>
                r.NormalizedTag == "космическая корзина" && r.RawSample == "космическая корзина" && r.Provider == null);
        }
        finally
        {
            ResetSink();
        }
    }

    [Fact]
    public void Resolve_UnknownTagWithProvider_RecordsProvider()
    {
        var sink = UseSink();
        try
        {
            Resolve("Junk Tag", "Steam").Should().BeEmpty();
            sink.Records.Should().Contain(r => r.NormalizedTag == "junk tag" && r.Provider == "steam");
        }
        finally
        {
            ResetSink();
        }
    }

    // ---- Идемпотентность и нормализация ----

    [Fact]
    public void Resolve_IsIdempotent_OnAlreadyCanonicalSlugs()
    {
        Resolve("action").Should().BeEquivalentTo(["action"]);
        Resolve("sci_fi").Should().BeEquivalentTo(["sci_fi"]);
        Resolve("sci fi").Should().BeEquivalentTo(["sci_fi"]);
        Resolve("slice_of_life").Should().BeEquivalentTo(["slice_of_life"]);
        Resolve("slice of life").Should().BeEquivalentTo(["slice_of_life"]);
        Resolve("board_and_card").Should().BeEquivalentTo(["board_and_card"]);

        // Повторный прогон сохранённого comma-списка не меняет его.
        var stored = "action, sci_fi, slice_of_life";
        var once = GenreNormalizer.NormalizeToCommaString(GenreNormalizer.ExtractGenres(stored));
        var twice = GenreNormalizer.NormalizeToCommaString(GenreNormalizer.ExtractGenres(once!));
        twice.Should().Be(stored);
    }

    [Fact]
    public void Resolve_NormalizesYoHyphensUnderscoresSlashesAndCase()
    {
        // ё → е: "Сёдзё" матчится по нормализованному алиасу "седзё".
        Resolve("Сёдзё").Should().BeEquivalentTo(["shoujo"]);
        Resolve("сёнен-ай").Should().BeEquivalentTo(["boys_love"]);
        // Дефисы/подчёркивания/слэши — один пробел.
        Slugs("sci-fi", "sci_fi", "sci/fi", "Sci  Fi", "НАУЧНАЯ ФАНТАСТИКА").Should()
            .OnlyContain(slug => slug == "sci_fi");
        // Схлопывание повторных разделителей и обрезка краёв.
        Resolve("  ---Боевик---  ").Should().BeEquivalentTo(["action"]);
    }

    [Fact]
    public void NormalizeInto_CollapsesSeparators_Trims_AndMapsYo()
    {
        Span<char> buffer = stackalloc char[64];
        var written = GenreResolver.NormalizeInto("  При--Ключ__Ения/Ёлки  ".AsSpan(), buffer);
        new string(buffer[..written]).Should().Be("при ключ ения елки");
    }

    [Fact]
    public void NormalizeInto_ReturnsMinusOne_WhenBufferTooSmall()
    {
        Span<char> small = stackalloc char[3];
        GenreResolver.NormalizeInto("боевик".AsSpan(), small).Should().Be(-1);
    }

    [Fact]
    public void Resolve_LongTag_FallsBackToHeapBuffer_AndStillResolves()
    {
        // Тег длиннее стекового буфера (128): фолбэк на new char[len] сохраняет корректность.
        var longTag = "action" + new string(' ', 160);
        Resolve(longTag).Should().BeEquivalentTo(["action"]);
        GenreResolver.IsIgnored(longTag).Should().BeFalse();

        var longUnknown = "мусорный" + new string(' ', 160) + "тег";
        var sink = UseSink();
        try
        {
            Resolve(longUnknown).Should().BeEmpty();
            sink.Records.Should().Contain(r => r.NormalizedTag == "мусорный тег");
        }
        finally
        {
            ResetSink();
        }
    }

    [Fact]
    public void GenreNormalizer_Api_CoversPipeline()
    {
        GenreNormalizer.Normalize("Экшен").Should().Be("action");
        GenreNormalizer.Normalize("hd").Should().BeEmpty();
        GenreNormalizer.Normalize("Аниме").Should().BeEmpty();
        GenreNormalizer.Normalize("совершенно неизвестный жанр").Should().BeEmpty();

        // Мульти-маппинг разворачивается полностью, порядок стабилен.
        GenreNormalizer.NormalizeList(["Action", "Экшен", "Sci-Fi", "Научная фантастика", "приключенческий боевик"])
            .Should().BeEquivalentTo(["action", "sci_fi", "adventure"], o => o.WithStrictOrdering());

        GenreNormalizer.IsKnownGenre("фэнтези").Should().BeTrue();
        GenreNormalizer.IsKnownGenre("хд").Should().BeFalse();
        GenreNormalizer.IsMediaType("аниме").Should().BeTrue();
        GenreNormalizer.IsMediaType("сериал").Should().BeTrue();
        GenreNormalizer.IsMediaType("боевик").Should().BeFalse();
    }

    [Fact]
    public void GenreNormalizer_ExtractGenres_ParsesJsonArraysAndDelimiters()
    {
        GenreNormalizer.ExtractGenres("""["Action", "RPG"]""").Should().BeEquivalentTo(["Action", "RPG"]);
        GenreNormalizer.ExtractGenres("Боевик; Приключения").Should().BeEquivalentTo(["Боевик", "Приключения"]);
    }

    private static ImmutableArray<string> ResolveForFilterList(string tag) => GenreResolver.ResolveForFilter(tag);

    /// <summary>Подменяет статический sink и гарантированно возвращает нейтральное состояние.</summary>
    private static RecordingQuarantineSink UseSink()
    {
        var sink = new RecordingQuarantineSink();
        GenreResolver.SetQuarantineSink(sink);
        return sink;
    }

    private static void ResetSink() => GenreResolver.SetQuarantineSink(null);
}

/// <summary>
/// Миграция v1 → v2: legacy русские/английские жанры в MediaItems.Genres переводятся
/// на канонические слаги; UnknownGenreTags создаётся; схема штампуется версией 2.
/// </summary>
public class GenreMigrationTests
{
    [Fact]
    public async Task InitializeAsync_MigratesLegacyGenresToCanonicalSlugs()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"tsundoku_migration_{Guid.NewGuid():N}.db");
        var connectionString = $"Data Source={dbPath}";
        try
        {
            // Legacy-база версии 1: MediaItems с русскими названиями жанров и JSON-массивами;
            // без UnknownGenreTags. Колонки покрывают все DDL-индексы схемы и миграции статусов.
            await using (var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString))
            {
                await connection.OpenAsync();
                using var create = connection.CreateCommand();
                create.CommandText = """
                    CREATE TABLE MediaItems (
                        Id TEXT NOT NULL PRIMARY KEY,
                        Title TEXT NOT NULL,
                        Status INTEGER NOT NULL,
                        CreatedAt TEXT NOT NULL,
                        UpdatedAt TEXT NOT NULL,
                        SyncStatus INTEGER NOT NULL,
                        MediaType TEXT NOT NULL COLLATE NOCASE,
                        IsCustomEdited INTEGER NOT NULL,
                        AutoRefreshIntervalDays INTEGER NOT NULL,
                        Genres TEXT,
                        ReleaseStatus TEXT,
                        NextAutoRefreshAt TEXT,
                        FranchiseId TEXT,
                        ImportSource TEXT,
                        Movie_IsAnime INTEGER,
                        TvShow_IsAnime INTEGER
                    );
                    INSERT INTO MediaItems (Id, Title, Status, CreatedAt, UpdatedAt, SyncStatus, MediaType, IsCustomEdited, AutoRefreshIntervalDays, Genres) VALUES
                        ('1', 'Легаси рус', 0, '2025-01-01', '2025-01-01', 0, 'Book', 0, 14, 'Боевик, Приключения'),
                        ('2', 'Легаси json', 0, '2025-01-01', '2025-01-01', 0, 'Book', 0, 14, '["Sci-Fi", "Меха"]'),
                        ('3', 'Уже слаги', 0, '2025-01-01', '2025-01-01', 0, 'Book', 0, 14, 'action, fantasy'),
                        ('4', 'Только мусор', 0, '2025-01-01', '2025-01-01', 0, 'Book', 0, 14, 'HD, новинки, в цвете'),
                        ('5', 'Неизвестные тропы', 0, '2025-01-01', '2025-01-01', 0, 'Book', 0, 14, 'aim for the top, bdsm');
                    """;
                await create.ExecuteNonQueryAsync();
            }

            await using (var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString))
            {
                await connection.OpenAsync();
                await SqliteSchemaInitializer.InitializeAsync(connection);

                using (var version = connection.CreateCommand())
                {
                    version.CommandText = "PRAGMA user_version;";
                    Convert.ToInt32(await version.ExecuteScalarAsync()).Should().Be(SqliteSchemaInitializer.CurrentSchemaVersion);
                }

                using (var quarantine = connection.CreateCommand())
                {
                    quarantine.CommandText = "SELECT COUNT(*) FROM sqlite_master WHERE name = 'UnknownGenreTags';";
                    Convert.ToInt32(await quarantine.ExecuteScalarAsync()).Should().Be(1);
                }

                using (var rows = connection.CreateCommand())
                {
                    rows.CommandText = "SELECT Id, Genres FROM MediaItems ORDER BY Id;";
                    var expected = new Dictionary<string, string?>
                    {
                        ["1"] = "action, adventure",
                        ["2"] = "sci_fi, mecha",
                        ["3"] = "action, fantasy",
                        ["4"] = null,
                        ["5"] = "[\"aim for the top\",\"bdsm\"]",
                    };

                    await using var reader = await rows.ExecuteReaderAsync();
                    while (await reader.ReadAsync())
                    {
                        var id = reader.GetString(0);
                        var actual = reader.IsDBNull(1) ? null : reader.GetString(1);
                        actual.Should().Be(expected[id], $"row {id} must preserve custom genres and normalize known ones");
                    }
                }
            }

            File.Exists(dbPath + ".before-genre-migration").Should().BeTrue();
            MediaTracker.Server.Features.Media.MediaContract.MediaResponseMapper
                .ParseGenres("""["action","Пользовательский жанр"]""")
                .Should().Equal("action", "Пользовательский жанр");

            // Повторное открытие соединения (штамп версии 2) не трогает уже мигрированные данные.
            await using (var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString))
            {
                await connection.OpenAsync();
                await SqliteSchemaInitializer.InitializeAsync(connection);
                using var check = connection.CreateCommand();
                check.CommandText = "SELECT Genres FROM MediaItems WHERE Id = '1';";
                (await check.ExecuteScalarAsync()).Should().Be("action, adventure");
            }
        }
        finally
        {
            TryDelete(dbPath);
            TryDelete(dbPath + "-wal");
            TryDelete(dbPath + "-shm");
            TryDelete(dbPath + ".before-genre-migration");
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
        catch
        {
            // Best-effort cleanup
        }
    }
}

/// <summary>Карантинное хранилище: UPSERT счётчиков, сортировка по частоте.</summary>
public class UnknownGenreTagStoreTests
{
    [Fact]
    public async Task Record_UpsertsCounters_AndGetTopSortsByHitCount()
    {
        var dbPath = Path.Combine(Path.GetTempPath(), $"tsundoku_quarantine_{Guid.NewGuid():N}.db");
        try
        {
            await using (var connection = new Microsoft.Data.Sqlite.SqliteConnection($"Data Source={dbPath}"))
            {
                await connection.OpenAsync();
                await SqliteSchemaInitializer.InitializeAsync(connection);
            }

            var store = new UnknownGenreTagStore($"Data Source={dbPath}");
            store.Record(null, "космическая корзина", "Космическая корзина");
            store.Record(null, "космическая корзина", "Космическая корзина");
            store.Record("tmdb", "junk id", "Junk ID");
            store.Record("steam", "junk id", "Junk ID");

            var top = await store.GetTopAsync(UnknownGenreTagStore.DefaultTopLimit);

            top.Should().HaveCount(3);
            top[0].NormalizedTag.Should().Be("космическая корзина");
            top[0].HitCount.Should().Be(2);
            top[0].Provider.Should().BeEmpty();
            top.Should().Contain(t => t.Provider == "tmdb" && t.NormalizedTag == "junk id" && t.HitCount == 1);
            top.Should().Contain(t => t.Provider == "steam" && t.NormalizedTag == "junk id" && t.HitCount == 1);
            top.Select(t => t.LastSeenUtc).Should().OnlyContain(v => v != default);

            await store.ClearAsync();
            (await store.GetTopAsync(UnknownGenreTagStore.DefaultTopLimit)).Should().BeEmpty();
        }
        finally
        {
            TryDelete(dbPath);
            TryDelete(dbPath + "-wal");
            TryDelete(dbPath + "-shm");
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
        catch
        {
            // Best-effort cleanup
        }
    }
}
