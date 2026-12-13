using System.Collections;
using System.Collections.Concurrent;
using System.Data.Common;
using System.Linq.Expressions;
using Dapper;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.Media.UpdateMedia;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using Microsoft.Data.Sqlite;
using System.Reflection;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed class AppDbContext : IDisposable, IAsyncDisposable
{
    // Group cards use the member's UpdatedAt to sort live progress activity.
    internal const string ProgressActivityColumns =
        "LastActivityAt = @now, UpdatedAt = CASE WHEN FranchiseId IS NOT NULL THEN @now ELSE UpdatedAt END";

    static AppDbContext()
    {
        // Ensure Dapper type handlers (Guid as TEXT, DateTime as ISO 8601) are registered
        // before any Dapper call executes. Required because Dapper.AOT generates its own
        // deserializers that bypass the default SqlMapper type resolution.
        DapperConfiguration.EnsureInitialized();
    }

    public AppDbContext(string connectionString)
    {
        _connection = new SqliteConnection(connectionString);

        // SQLite's built-in LIKE and LOWER() are ASCII-only, so a Cyrillic query
        // ("норагами") never matched "Норагами". contains_ci does a Unicode-aware
        // case-insensitive substring check and backs all media-list search filters.
        _connection.CreateFunction(
            "contains_ci",
            (string? source, string? query) =>
                !string.IsNullOrEmpty(source)
                && !string.IsNullOrEmpty(query)
                && source.Contains(query, StringComparison.OrdinalIgnoreCase));
        _connection.CreateFunction(
            "matches_media_alt_title",
            (string? titles, string search) => titles is not null
                && (titles.Contains(search, StringComparison.OrdinalIgnoreCase) || titles.Contains('\\'))
                && MediaMetadataApplier.DeserializeAltTitles(titles).Any(
                    title => title.Contains(search, StringComparison.OrdinalIgnoreCase)),
            isDeterministic: true);
        _connection.CreateFunction(
            "matches_media_source",
            (string? externalSource, string? linkedSourcesJson, string source) =>
                (externalSource is not null && MediaMerger.NormalizeSourceIdentity(externalSource) == source)
                || LinkedSourceCatalog.Parse(linkedSourcesJson).Any(
                    link => link?.Source is { } linked && MediaMerger.NormalizeSourceIdentity(linked) == source),
            isDeterministic: true);
    }

    private readonly SqliteConnection _connection;

    public SqliteConnection Connection => _connection;

    public void Dispose()
    {
        _connection.Dispose();
    }

    public ValueTask DisposeAsync()
    {
        return _connection.DisposeAsync();
    }

    // ------------------------------------------------------------------
    // EF Core compatibility shim for tests
    // ------------------------------------------------------------------

    private readonly List<object> _pendingAdds = new();
    private readonly List<object> _pendingRemoves = new();
    private readonly List<MediaItem> _trackedMediaItems = new();
    private bool _foreignKeysSuspended;

    /// <summary>Adds an entity to the pending insert queue.</summary>
    public void Add(object entity) => _pendingAdds.Add(entity);

    /// <summary>Adds multiple entities to the pending insert queue.</summary>
    public void AddRange(params object[] entities)
    {
        foreach (var e in entities) _pendingAdds.Add(e);
    }

    /// <summary>Adds multiple entities to the pending insert queue.</summary>
    public void AddRange(IEnumerable<object> entities)
    {
        foreach (var e in entities) _pendingAdds.Add(e);
    }

    /// <summary>Database facade for EF Core compatibility in tests.</summary>
    public DatabaseFacadeShim Database => new(this);

    /// <summary>Flushes all pending adds and removes to the database via Dapper.</summary>
    public async Task<int> SaveChangesAsync(CancellationToken ct = default)
    {
        // EF Core / Microsoft.Data.Sqlite never enforced foreign keys on this code path, so test
        // seeds may insert children before their parents. Suspend FK checks for this context from
        // the first SaveChanges on; cascade deletes are handled explicitly in DeleteMediaItemAsync.
        _foreignKeysSuspended = true;

        // EF infers foreign keys from navigation properties at DetectChanges time; the shim must
        // do the same so seeds can set item.Franchise / season.TvShow / volume.Manga without ids.
        var franchisesToEnsure = new List<Franchise>();
        foreach (var entity in _pendingAdds)
        {
            switch (entity)
            {
                case MediaItem mi when mi.Franchise is { } franchise:
                    mi.FranchiseId = franchise.Id;
                    if (!_pendingAdds.Any(e => ReferenceEquals(e, franchise)) && !franchisesToEnsure.Contains(franchise))
                    {
                        franchisesToEnsure.Add(franchise);
                    }
                    break;
                case TvSeason season when season.TvShow is { } show:
                    season.TvShowId = show.Id;
                    break;
                case MangaVolume volume when volume.Manga is { } manga:
                    volume.MangaId = manga.Id;
                    break;
                case MediaEvent evt when evt.Media is { } media:
                    evt.MediaId = media.Id;
                    break;
                case CustomListItem cli when cli.List is { } list:
                    cli.ListId = list.Id;
                    break;
            }
        }

        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        // Nested franchise graphs (item.Franchise = new Franchise {...}) are inserted by EF automatically.
        foreach (var franchise in franchisesToEnsure)
        {
            await CreateFranchiseAsync(franchise, ct);
        }

        // EF change tracking persists mutations to previously saved entities on the next SaveChanges;
        // the shim replays tracked media items as full updates.
        foreach (var tracked in _trackedMediaItems)
        {
            await UpdateMediaItemAsync(tracked, ct, writeRelationCache: true);
        }

        int count = 0;
        foreach (var entity in _pendingAdds)
        {
            await InsertEntityAsync(entity, ct);
            count++;
        }
        foreach (var entity in _pendingRemoves)
        {
            await RemoveEntityAsync(entity, ct);
            count++;
        }

        _pendingAdds.Clear();
        _pendingRemoves.Clear();
        return count;
    }

    private async Task InsertEntityAsync(object entity, CancellationToken ct)
    {
        switch (entity)
        {
            case MediaItem mi:
                await InsertMediaItemAsync(mi, ct);
                if (!_trackedMediaItems.Any(t => ReferenceEquals(t, mi)))
                {
                    _trackedMediaItems.Add(mi);
                }
                // EF cascade-inserts seasons/volumes attached to the parent's navigation collection.
                if (mi is TvShow show)
                {
                    foreach (var season in show.Seasons)
                    {
                        season.TvShowId = show.Id;
                        await InsertTvSeasonAsync(season, ct);
                    }
                }
                if (mi is Manga manga)
                {
                    foreach (var volume in manga.Volumes)
                    {
                        volume.MangaId = manga.Id;
                        await InsertMangaVolumeAsync(volume, ct);
                    }
                }
                return;
            case MangaVolume mv: await InsertMangaVolumeAsync(mv, ct); return;
            case TvSeason ts: await InsertTvSeasonAsync(ts, ct); return;
            case Franchise f: await CreateFranchiseAsync(f, ct); return;
            case CustomList cl:
                await CreateCustomListAsync(cl, ct);
                foreach (var cli in cl.Items) await InsertCustomListItemAsync(cli, ct);
                return;
            case CustomListItem cli: await AddCustomListItemAsync(cli.ListId, cli.MediaItemId, ct); return;
            case MediaEvent me: await InsertMediaEventAsync(me, ct); return;
            case AppSetting s: await SetSettingAsync(s.Key, s.Value, ct); return;
            case ApiToken at: await CreateApiTokenAsync(at, ct); return;
        }
    }

    private async Task RemoveEntityAsync(object entity, CancellationToken ct)
    {
        switch (entity)
        {
            case MediaItem mi:
                _trackedMediaItems.RemoveAll(t => ReferenceEquals(t, mi));
                await DeleteMediaItemAsync(mi.Id, ct);
                return;
            case MangaVolume mv: /* no delete method yet; skip */ return;
            case TvSeason ts: /* no delete method yet; skip */ return;
            case Franchise f: /* no delete method yet; skip */ return;
            case CustomList cl: await DeleteCustomListAsync(cl.Id, ct); return;
            case CustomListItem cli: await RemoveCustomListItemAsync(cli.ListId, cli.MediaItemId, ct); return;
            case MediaEvent me: await DeleteMediaEventAsync(me.Id, ct); return;
            case AppSetting s: await DeleteSettingAsync(s.Key, ct); return;
            case ApiToken at: await DeleteApiTokenAsync(at.Id, ct); return;
        }
    }

    // ------------------------------------------------------------------
    // DbSet shims for EF Core compatibility in tests
    // ------------------------------------------------------------------

    public DbSetShim<MediaItem> MediaItems => new(this, async (ct) =>
        (await LoadMediaItemsAsync(null, null, null, null, null, null, ct)).ToList());
    public DbSetShim<VideoGame> Games => new(this, async (ct) =>
        (await LoadMediaItemsAsync("Game", null, null, null, null, null, ct)).OfType<VideoGame>().ToList());
    public DbSetShim<Book> Books => new(this, async (ct) =>
        (await LoadMediaItemsAsync("Book", null, null, null, null, null, ct)).OfType<Book>().ToList());
    public DbSetShim<Manga> Manga => new(this, async (ct) =>
        (await LoadMediaItemsAsync("Manga", null, null, null, null, null, ct)).OfType<Manga>().ToList());
    public DbSetShim<Movie> Movies => new(this, async (ct) =>
        (await LoadMediaItemsAsync("Movie", null, null, null, null, null, ct)).OfType<Movie>().ToList());
    public DbSetShim<TvShow> TvShows => new(this, async (ct) =>
        (await LoadMediaItemsAsync("TvShow", null, null, null, null, null, ct)).OfType<TvShow>().ToList());
    public DbSetShim<TvSeason> TvSeasons => new(this, async (ct) =>
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM TvSeasons;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<TvSeason>();
        while (await reader.ReadAsync(ct))
            list.Add(new TvSeason
            {
                Id = Guid.Parse(reader.GetString(reader.GetOrdinal("Id"))),
                SeasonNumber = reader.GetInt32(reader.GetOrdinal("SeasonNumber")),
                Title = reader.GetString(reader.GetOrdinal("Title")),
                CoverUrl = reader.IsDBNull(reader.GetOrdinal("CoverUrl")) ? null : reader.GetString(reader.GetOrdinal("CoverUrl")),
                CurrentEpisode = reader.GetInt32(reader.GetOrdinal("CurrentEpisode")),
                TotalEpisodes = reader.GetInt32(reader.GetOrdinal("TotalEpisodes")),
                Status = (MediaStatus)reader.GetInt32(reader.GetOrdinal("Status")),
                Score = reader.IsDBNull(reader.GetOrdinal("Score")) ? null : reader.GetInt32(reader.GetOrdinal("Score")),
                Notes = reader.IsDBNull(reader.GetOrdinal("Notes")) ? null : reader.GetString(reader.GetOrdinal("Notes")),
                AirDate = reader.IsDBNull(reader.GetOrdinal("AirDate")) ? null : reader.GetDateTime(reader.GetOrdinal("AirDate")),
                EpisodesData = reader.IsDBNull(reader.GetOrdinal("EpisodesData")) ? null : reader.GetString(reader.GetOrdinal("EpisodesData")),
                TvShowId = Guid.Parse(reader.GetString(reader.GetOrdinal("TvShowId"))),
            });
        return list;
    });
    public DbSetShim<MangaVolume> MangaVolumes => new(this, async (ct) =>
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM MangaVolumes;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<MangaVolume>();
        while (await reader.ReadAsync(ct))
            list.Add(new MangaVolume
            {
                Id = Guid.Parse(reader.GetString(reader.GetOrdinal("Id"))),
                VolumeNumber = reader.GetInt32(reader.GetOrdinal("VolumeNumber")),
                Title = reader.GetString(reader.GetOrdinal("Title")),
                CoverUrl = reader.IsDBNull(reader.GetOrdinal("CoverUrl")) ? null : reader.GetString(reader.GetOrdinal("CoverUrl")),
                CurrentPage = reader.GetInt32(reader.GetOrdinal("CurrentPage")),
                TotalPages = reader.GetInt32(reader.GetOrdinal("TotalPages")),
                CurrentChapter = reader.GetInt32(reader.GetOrdinal("CurrentChapter")),
                TotalChapters = reader.GetInt32(reader.GetOrdinal("TotalChapters")),
                Status = (MediaStatus)reader.GetInt32(reader.GetOrdinal("Status")),
                Score = reader.IsDBNull(reader.GetOrdinal("Score")) ? null : reader.GetInt32(reader.GetOrdinal("Score")),
                Notes = reader.IsDBNull(reader.GetOrdinal("Notes")) ? null : reader.GetString(reader.GetOrdinal("Notes")),
                ReleaseDate = reader.IsDBNull(reader.GetOrdinal("ReleaseDate")) ? null : reader.GetDateTime(reader.GetOrdinal("ReleaseDate")),
                MangaId = Guid.Parse(reader.GetString(reader.GetOrdinal("MangaId"))),
            });
        return list;
    });
    public DbSetShim<Franchise> Franchises => new(this, async (ct) => await GetAllFranchisesAsync(ct));
    public DbSetShim<CustomList> CustomLists => new(this, async (ct) => await GetCustomListsAsync(ct));
    public DbSetShim<CustomListItem> CustomListItems => new(this, async (ct) =>
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM CustomListItems;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<CustomListItem>();
        while (await reader.ReadAsync(ct))
            list.Add(new CustomListItem
            {
                Id = Guid.Parse(reader.GetString(reader.GetOrdinal("Id"))),
                ListId = Guid.Parse(reader.GetString(reader.GetOrdinal("ListId"))),
                MediaItemId = Guid.Parse(reader.GetString(reader.GetOrdinal("MediaItemId"))),
                Order = reader.GetInt32(reader.GetOrdinal("Order")),
                AddedAt = reader.GetDateTime(reader.GetOrdinal("AddedAt")),
            });
        return list;
    });
    public DbSetShim<MediaEvent> Events => new(this, async (ct) => await GetMediaEventsAsync(null, null, null, 1000, ct));
    public DbSetShim<MediaEvent> MediaEvents => Events;
    public DbSetShim<AppSetting> Settings => new(this, async (ct) =>
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM Settings;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<AppSetting>();
        while (await reader.ReadAsync(ct))
            list.Add(new AppSetting
            {
                Key = reader.GetString(reader.GetOrdinal("Key")),
                Value = reader.GetString(reader.GetOrdinal("Value")),
                UpdatedAt = reader.GetDateTime(reader.GetOrdinal("UpdatedAt")),
            });
        return list;
    });
    public DbSetShim<ApiToken> ApiTokens => new(this, async (ct) => await GetAllApiTokensAsync(ct));

    // ------------------------------------------------------------------
    // Dapper.AOT data access (media items)
    // ------------------------------------------------------------------

    /// <summary>Loads a single media item row plus its franchise, seasons and volumes.</summary>
    public async Task<MediaItem?> LoadMediaItemAsync(
        Guid id, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        var idStr = id.ToString().ToUpperInvariant();
        using var cmd = conn.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = "SELECT * FROM MediaItems WHERE Id = @id;";
        cmd.Parameters.Add(new SqliteParameter("@id", idStr));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        if (!await reader.ReadAsync(ct))
        {
            return null;
        }

        var row = ReadMediaItemRow(reader);

        Franchise? franchise = null;
        if (row.FranchiseId != null)
        {
            using var fcmd = conn.CreateCommand();
            fcmd.Transaction = transaction;
            fcmd.CommandText = "SELECT * FROM Franchises WHERE Id = @id AND IsUserConfirmed = 1;";
            fcmd.Parameters.Add(new SqliteParameter("@id", row.FranchiseId!));
            using var freader = await fcmd.ExecuteReaderAsync(ct);
            if (await freader.ReadAsync(ct))
            {
                franchise = ReadFranchise(freader);
            }
        }

        List<TvSeason>? seasons = null;
        if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow)
        {
            seasons = await LoadTvSeasons(conn, idStr, ct, transaction);
        }

        List<MangaVolume>? volumes = null;
        if (row.MediaType == SqliteSchemaInitializer.MediaTypes.Manga)
        {
            volumes = await LoadMangaVolumes(conn, idStr, ct, transaction);
        }

        return ToLibraryEntity(row, franchise, seasons, volumes);
    }

    private static MediaItem ToLibraryEntity(MediaItemRow row, Franchise? franchise,
        List<TvSeason>? seasons, List<MangaVolume>? volumes = null)
    {
        var item = row.ToEntity(franchise, seasons, volumes);
        if (franchise is null)
        {
            item.FranchiseId = null;
            item.FranchiseOrder = null;
        }
        return item;
    }

    private const string ListMediaItemColumns = """
        m.Id, m.Title, m.Status, m.Score, m.StartedAt, m.FinishedAt, m.LastActivityAt,
        m.DropReason, m.DropNotes, m.CoverUrl, m.IsCoverBlurred, m.SyncStatus, m.CreatedAt, m.UpdatedAt,
        m.FranchiseId, m.FranchiseOrder, m.ExternalId, m.ExternalSource, m.ImportSource,
        m.ExternalRating, m.ExternalRatingVotes, m.NextAutoRefreshAt, m.AutoRefreshIntervalDays, m.AutoRefreshOverrideDays, m.LastAutoRefreshedAt,
        m.ReleaseDate, m.ReleaseYear, m.EndDate, m.WatchedOn, m.ReleaseStatus, m.OriginalLanguage,
        m.CountryOfOrigin, m.OriginalTitle, m.Book_Format, m.TranslationLanguage, m.Genres, m.Tags,
        m.UserPlatform, m.PendingMatchesJson, m.RelatedSource, m.RecommendationsUpdatedAt, m.IsCustomEdited,
        m.RelationsCheckedAt,
        m.MediaType, m.Manga_Author, m.Manga_RomajiTitle, m.Manga_Format, m.CurrentVolume, m.Manga_TotalVolumes,
        m.Author, m.CurrentPage, m.TotalPages, m.CurrentChapter, m.TotalChapters, m.DurationMinutes, m.Director,
        m.Movie_IsAnime, m.Movie_Studio, m.Movie_RomajiTitle, m.Network, m.TvShow_IsAnime, m.TvShow_Studio,
        m.TvShow_RomajiTitle, m.TvShow_EpisodeDurationMinutes, m.Platform, m.HoursPlayed, m.SteamLastPlayedAt, m.Studio
        """;

    private static int OptionalOrdinal(DbDataReader reader, string name, bool include) =>
        include ? reader.GetOrdinal(name) : -1;

    /// <summary>Pre-cached column ordinals for MediaItems rows.</summary>
    internal readonly struct MediaItemOrdinals(DbDataReader reader, bool includeDetailBlobs = true,
        bool includeSearchTitles = false, bool includeSearchFields = false)
    {
        public readonly int Id = reader.GetOrdinal("Id");
        public readonly int Title = reader.GetOrdinal("Title");
        public readonly int Status = reader.GetOrdinal("Status");
        public readonly int Score = reader.GetOrdinal("Score");
        public readonly int DetailedScoreJson = OptionalOrdinal(reader, "DetailedScoreJson", includeDetailBlobs);
        public readonly int StartedAt = reader.GetOrdinal("StartedAt");
        public readonly int FinishedAt = reader.GetOrdinal("FinishedAt");
        public readonly int LastActivityAt = reader.GetOrdinal("LastActivityAt");
        public readonly int Notes = OptionalOrdinal(reader, "Notes", includeDetailBlobs);
        public readonly int DropReason = reader.GetOrdinal("DropReason");
        public readonly int DropNotes = reader.GetOrdinal("DropNotes");
        public readonly int QuotesJson = OptionalOrdinal(reader, "QuotesJson", includeDetailBlobs);
        public readonly int Description = OptionalOrdinal(reader, "Description", includeDetailBlobs || includeSearchFields);
        public readonly int TrailerVideoId = OptionalOrdinal(reader, "TrailerVideoId", includeDetailBlobs);
        public readonly int CoverUrl = reader.GetOrdinal("CoverUrl");
        public readonly int IsCoverBlurred = reader.GetOrdinal("IsCoverBlurred");
        public readonly int CoversJson = OptionalOrdinal(reader, "CoversJson", includeDetailBlobs);
        public readonly int AttachmentsJson = OptionalOrdinal(reader, "AttachmentsJson", includeDetailBlobs);
        public readonly int GalleryJson = OptionalOrdinal(reader, "GalleryJson", includeDetailBlobs);
        public readonly int CreatorImageUrl = OptionalOrdinal(reader, "CreatorImageUrl", includeDetailBlobs);
        public readonly int SyncStatus = reader.GetOrdinal("SyncStatus");
        public readonly int CreatedAt = reader.GetOrdinal("CreatedAt");
        public readonly int UpdatedAt = reader.GetOrdinal("UpdatedAt");
        public readonly int FranchiseId = reader.GetOrdinal("FranchiseId");
        public readonly int FranchiseOrder = reader.GetOrdinal("FranchiseOrder");
        public readonly int ExternalId = reader.GetOrdinal("ExternalId");
        public readonly int ExternalSource = reader.GetOrdinal("ExternalSource");
        public readonly int ImportSource = reader.GetOrdinal("ImportSource");
        public readonly int ExternalRating = reader.GetOrdinal("ExternalRating");
        public readonly int ExternalRatingVotes = reader.GetOrdinal("ExternalRatingVotes");
        public readonly int ExternalRatingsJson = OptionalOrdinal(reader, "ExternalRatingsJson", includeDetailBlobs);
        public readonly int NextAutoRefreshAt = reader.GetOrdinal("NextAutoRefreshAt");
        public readonly int AutoRefreshIntervalDays = reader.GetOrdinal("AutoRefreshIntervalDays");
        public readonly int AutoRefreshOverrideDays = reader.GetOrdinal("AutoRefreshOverrideDays");
        public readonly int LastAutoRefreshedAt = reader.GetOrdinal("LastAutoRefreshedAt");
        public readonly int ReleaseDate = reader.GetOrdinal("ReleaseDate");
        public readonly int ReleaseYear = reader.GetOrdinal("ReleaseYear");
        public readonly int EndDate = reader.GetOrdinal("EndDate");
        public readonly int WatchedOn = reader.GetOrdinal("WatchedOn");
        public readonly int ReleaseStatus = reader.GetOrdinal("ReleaseStatus");
        public readonly int OriginalLanguage = reader.GetOrdinal("OriginalLanguage");
        public readonly int CountryOfOrigin = reader.GetOrdinal("CountryOfOrigin");
        public readonly int OriginalTitle = reader.GetOrdinal("OriginalTitle");
        public readonly int AltTitles = OptionalOrdinal(reader, "AltTitles", includeDetailBlobs || includeSearchTitles);
        public readonly int Book_Format = reader.GetOrdinal("Book_Format");
        public readonly int Book_SeriesTitle = OptionalOrdinal(reader, "Book_SeriesTitle", includeDetailBlobs);
        public readonly int Isbn = OptionalOrdinal(reader, "Isbn", includeDetailBlobs);
        public readonly int CastJson = OptionalOrdinal(reader, "CastJson", includeDetailBlobs);
        public readonly int StaffJson = OptionalOrdinal(reader, "StaffJson", includeDetailBlobs);
        public readonly int TranslatedSynopsis = OptionalOrdinal(reader, "TranslatedSynopsis", includeDetailBlobs);
        public readonly int TranslationLanguage = reader.GetOrdinal("TranslationLanguage");
        public readonly int Genres = reader.GetOrdinal("Genres");
        public readonly int Tags = reader.GetOrdinal("Tags");
        public readonly int UnlockedAchievements = OptionalOrdinal(reader, "UnlockedAchievements", includeDetailBlobs);
        public readonly int UserPlatform = reader.GetOrdinal("UserPlatform");
        public readonly int RelatedMediaJson = OptionalOrdinal(reader, "RelatedMediaJson", includeDetailBlobs);
        public readonly int LinkedSourcesJson = OptionalOrdinal(reader, "LinkedSourcesJson", includeDetailBlobs || includeSearchFields);
        public readonly int PendingMatchesJson = reader.GetOrdinal("PendingMatchesJson");
        public readonly int RelatedSource = reader.GetOrdinal("RelatedSource");
        public readonly int RelationsCheckedAt = reader.GetOrdinal("RelationsCheckedAt");
        public readonly int AchievementsJson = OptionalOrdinal(reader, "AchievementsJson", includeDetailBlobs);
        public readonly int RecommendationsJson = OptionalOrdinal(reader, "RecommendationsJson", includeDetailBlobs);
        public readonly int RecommendationsUpdatedAt = reader.GetOrdinal("RecommendationsUpdatedAt");
        public readonly int IsCustomEdited = reader.GetOrdinal("IsCustomEdited");
        public readonly int MediaType = reader.GetOrdinal("MediaType");
        public readonly int Manga_Author = reader.GetOrdinal("Manga_Author");
        public readonly int Manga_RomajiTitle = reader.GetOrdinal("Manga_RomajiTitle");
        public readonly int Manga_Format = reader.GetOrdinal("Manga_Format");
        public readonly int CurrentVolume = reader.GetOrdinal("CurrentVolume");
        public readonly int Manga_TotalVolumes = reader.GetOrdinal("Manga_TotalVolumes");
        public readonly int Author = reader.GetOrdinal("Author");
        public readonly int CurrentPage = reader.GetOrdinal("CurrentPage");
        public readonly int TotalPages = reader.GetOrdinal("TotalPages");
        public readonly int CurrentChapter = reader.GetOrdinal("CurrentChapter");
        public readonly int TotalChapters = reader.GetOrdinal("TotalChapters");
        public readonly int DurationMinutes = reader.GetOrdinal("DurationMinutes");
        public readonly int Director = reader.GetOrdinal("Director");
        public readonly int Movie_IsAnime = reader.GetOrdinal("Movie_IsAnime");
        public readonly int Movie_Studio = reader.GetOrdinal("Movie_Studio");
        public readonly int Movie_RomajiTitle = reader.GetOrdinal("Movie_RomajiTitle");
        public readonly int Network = reader.GetOrdinal("Network");
        public readonly int TvShow_IsAnime = reader.GetOrdinal("TvShow_IsAnime");
        public readonly int TvShow_Studio = reader.GetOrdinal("TvShow_Studio");
        public readonly int TvShow_RomajiTitle = reader.GetOrdinal("TvShow_RomajiTitle");
        public readonly int TvShow_EpisodeDurationMinutes = reader.GetOrdinal("TvShow_EpisodeDurationMinutes");
        public readonly int Platform = reader.GetOrdinal("Platform");
        public readonly int HoursPlayed = reader.GetOrdinal("HoursPlayed");
        public readonly int SteamLastPlayedAt = reader.GetOrdinal("SteamLastPlayedAt");
        public readonly int Studio = reader.GetOrdinal("Studio");
    }

    private static string? ReadOptionalString(DbDataReader reader, int ordinal) =>
        ordinal < 0 || reader.IsDBNull(ordinal) ? null : reader.GetString(ordinal);

    internal static MediaItemRow ReadMediaItemRow(DbDataReader reader)
    {
        return ReadMediaItemRow(reader, new MediaItemOrdinals(reader));
    }

    internal static MediaItemRow ReadMediaItemRow(DbDataReader reader, in MediaItemOrdinals ordinals)
    {
        var mediaType = NormalizeMediaType(reader.GetString(ordinals.MediaType));
        var author = reader.IsDBNull(ordinals.Author) ? null : reader.GetString(ordinals.Author);
        var mangaAuthor = reader.IsDBNull(ordinals.Manga_Author) ? null : reader.GetString(ordinals.Manga_Author);

        return new MediaItemRow
        {
            Id = reader.GetString(ordinals.Id),
            Title = reader.GetString(ordinals.Title),
            Status = reader.GetInt32(ordinals.Status),
            Score = reader.IsDBNull(ordinals.Score) ? null : reader.GetInt32(ordinals.Score),
            DetailedScoreJson = ReadOptionalString(reader, ordinals.DetailedScoreJson),
            StartedAt = ReadNullableDateTime(reader, ordinals.StartedAt),
            FinishedAt = ReadNullableDateTime(reader, ordinals.FinishedAt),
            LastActivityAt = ReadNullableDateTime(reader, ordinals.LastActivityAt),
            Notes = ReadOptionalString(reader, ordinals.Notes),
            DropReason = reader.IsDBNull(ordinals.DropReason) ? null : reader.GetString(ordinals.DropReason),
            DropNotes = reader.IsDBNull(ordinals.DropNotes) ? null : reader.GetString(ordinals.DropNotes),
            QuotesJson = ReadOptionalString(reader, ordinals.QuotesJson),
            Description = ReadOptionalString(reader, ordinals.Description),
            TrailerVideoId = ReadOptionalString(reader, ordinals.TrailerVideoId),
            CoverUrl = reader.IsDBNull(ordinals.CoverUrl) ? null : reader.GetString(ordinals.CoverUrl),
            IsCoverBlurred = reader.IsDBNull(ordinals.IsCoverBlurred) ? null : reader.GetBoolean(ordinals.IsCoverBlurred),
            CoversJson = ReadOptionalString(reader, ordinals.CoversJson),
            AttachmentsJson = ReadOptionalString(reader, ordinals.AttachmentsJson),
            GalleryJson = ReadOptionalString(reader, ordinals.GalleryJson),
            CreatorImageUrl = ReadOptionalString(reader, ordinals.CreatorImageUrl),
            SyncStatus = (SyncStatus)reader.GetInt32(ordinals.SyncStatus),
            CreatedAt = reader.GetDateTime(ordinals.CreatedAt),
            UpdatedAt = reader.GetDateTime(ordinals.UpdatedAt),
            FranchiseId = reader.IsDBNull(ordinals.FranchiseId) ? null : reader.GetString(ordinals.FranchiseId),
            FranchiseOrder = reader.IsDBNull(ordinals.FranchiseOrder) ? null : reader.GetInt32(ordinals.FranchiseOrder),
            ExternalId = reader.IsDBNull(ordinals.ExternalId) ? null : reader.GetString(ordinals.ExternalId),
            ExternalSource = reader.IsDBNull(ordinals.ExternalSource) ? null : reader.GetString(ordinals.ExternalSource),
            ImportSource = reader.IsDBNull(ordinals.ImportSource) ? null : reader.GetString(ordinals.ImportSource),
            ExternalRating = reader.IsDBNull(ordinals.ExternalRating) ? null : reader.GetDouble(ordinals.ExternalRating),
            ExternalRatingVotes = reader.IsDBNull(ordinals.ExternalRatingVotes) ? null : reader.GetInt32(ordinals.ExternalRatingVotes),
            ExternalRatingsJson = ReadOptionalString(reader, ordinals.ExternalRatingsJson),
            NextAutoRefreshAt = ReadNullableDateTime(reader, ordinals.NextAutoRefreshAt),
            AutoRefreshIntervalDays = reader.GetInt32(ordinals.AutoRefreshIntervalDays),
            AutoRefreshOverrideDays = reader.IsDBNull(ordinals.AutoRefreshOverrideDays) ? null : reader.GetInt32(ordinals.AutoRefreshOverrideDays),
            LastAutoRefreshedAt = ReadNullableDateTime(reader, ordinals.LastAutoRefreshedAt),
            ReleaseDate = ReadNullableDateTime(reader, ordinals.ReleaseDate),
            ReleaseYear = reader.IsDBNull(ordinals.ReleaseYear) ? null : reader.GetInt32(ordinals.ReleaseYear),
            EndDate = ReadNullableDateTime(reader, ordinals.EndDate),
            WatchedOn = reader.IsDBNull(ordinals.WatchedOn) ? null : reader.GetString(ordinals.WatchedOn),
            ReleaseStatus = reader.IsDBNull(ordinals.ReleaseStatus) ? null : reader.GetString(ordinals.ReleaseStatus),
            OriginalLanguage = reader.IsDBNull(ordinals.OriginalLanguage) ? null : reader.GetString(ordinals.OriginalLanguage),
            CountryOfOrigin = reader.IsDBNull(ordinals.CountryOfOrigin) ? null : reader.GetString(ordinals.CountryOfOrigin),
            OriginalTitle = reader.IsDBNull(ordinals.OriginalTitle) ? null : reader.GetString(ordinals.OriginalTitle),
            AltTitles = ReadOptionalString(reader, ordinals.AltTitles),
            Book_Format = reader.IsDBNull(ordinals.Book_Format) ? null : reader.GetString(ordinals.Book_Format),
            Book_SeriesTitle = ReadOptionalString(reader, ordinals.Book_SeriesTitle),
            Isbn = ReadOptionalString(reader, ordinals.Isbn),
            CastJson = ReadOptionalString(reader, ordinals.CastJson),
            StaffJson = ReadOptionalString(reader, ordinals.StaffJson),
            TranslatedSynopsis = ReadOptionalString(reader, ordinals.TranslatedSynopsis),
            TranslationLanguage = reader.IsDBNull(ordinals.TranslationLanguage) ? null : reader.GetString(ordinals.TranslationLanguage),
            Genres = reader.IsDBNull(ordinals.Genres) ? null : reader.GetString(ordinals.Genres),
            Tags = reader.IsDBNull(ordinals.Tags) ? null : reader.GetString(ordinals.Tags),
            UnlockedAchievements = ReadOptionalString(reader, ordinals.UnlockedAchievements),
            UserPlatform = reader.IsDBNull(ordinals.UserPlatform) ? null : reader.GetString(ordinals.UserPlatform),
            RelatedMediaJson = ReadOptionalString(reader, ordinals.RelatedMediaJson),
            LinkedSourcesJson = ReadOptionalString(reader, ordinals.LinkedSourcesJson),
            PendingMatchesJson = reader.IsDBNull(ordinals.PendingMatchesJson) ? null : reader.GetString(ordinals.PendingMatchesJson),
            RelatedSource = reader.IsDBNull(ordinals.RelatedSource) ? null : reader.GetString(ordinals.RelatedSource),
            RelationsCheckedAt = reader.IsDBNull(ordinals.RelationsCheckedAt) ? null : reader.GetString(ordinals.RelationsCheckedAt),
            AchievementsJson = ReadOptionalString(reader, ordinals.AchievementsJson),
            RecommendationsJson = ReadOptionalString(reader, ordinals.RecommendationsJson),
            RecommendationsUpdatedAt = ReadNullableDateTime(reader, ordinals.RecommendationsUpdatedAt),
            IsCustomEdited = reader.GetBoolean(ordinals.IsCustomEdited),
            MediaType = mediaType,
            Author = mediaType == SqliteSchemaInitializer.MediaTypes.Manga ? (mangaAuthor ?? author) : author,
            CurrentPage = reader.IsDBNull(ordinals.CurrentPage) ? null : reader.GetInt32(ordinals.CurrentPage),
            TotalPages = reader.IsDBNull(ordinals.TotalPages) ? null : reader.GetInt32(ordinals.TotalPages),
            CurrentChapter = reader.IsDBNull(ordinals.CurrentChapter) ? null : reader.GetInt32(ordinals.CurrentChapter),
            TotalChapters = reader.IsDBNull(ordinals.TotalChapters) ? null : reader.GetInt32(ordinals.TotalChapters),
            Manga_Author = mangaAuthor,
            Manga_RomajiTitle = reader.IsDBNull(ordinals.Manga_RomajiTitle) ? null : reader.GetString(ordinals.Manga_RomajiTitle),
            Manga_Format = reader.IsDBNull(ordinals.Manga_Format) ? null : reader.GetString(ordinals.Manga_Format),
            CurrentVolume = reader.IsDBNull(ordinals.CurrentVolume) ? null : reader.GetInt32(ordinals.CurrentVolume),
            Manga_TotalVolumes = reader.IsDBNull(ordinals.Manga_TotalVolumes) ? null : reader.GetInt32(ordinals.Manga_TotalVolumes),
            DurationMinutes = reader.IsDBNull(ordinals.DurationMinutes) ? null : reader.GetInt32(ordinals.DurationMinutes),
            Director = reader.IsDBNull(ordinals.Director) ? null : reader.GetString(ordinals.Director),
            Movie_IsAnime = reader.IsDBNull(ordinals.Movie_IsAnime) ? null : reader.GetBoolean(ordinals.Movie_IsAnime),
            Movie_Studio = reader.IsDBNull(ordinals.Movie_Studio) ? null : reader.GetString(ordinals.Movie_Studio),
            Movie_RomajiTitle = reader.IsDBNull(ordinals.Movie_RomajiTitle) ? null : reader.GetString(ordinals.Movie_RomajiTitle),
            Network = reader.IsDBNull(ordinals.Network) ? null : reader.GetString(ordinals.Network),
            TvShow_IsAnime = reader.IsDBNull(ordinals.TvShow_IsAnime) ? null : reader.GetBoolean(ordinals.TvShow_IsAnime),
            TvShow_Studio = reader.IsDBNull(ordinals.TvShow_Studio) ? null : reader.GetString(ordinals.TvShow_Studio),
            TvShow_RomajiTitle = reader.IsDBNull(ordinals.TvShow_RomajiTitle) ? null : reader.GetString(ordinals.TvShow_RomajiTitle),
            TvShow_EpisodeDurationMinutes = reader.IsDBNull(ordinals.TvShow_EpisodeDurationMinutes) ? null : reader.GetInt32(ordinals.TvShow_EpisodeDurationMinutes),
            Platform = reader.IsDBNull(ordinals.Platform) ? null : reader.GetString(ordinals.Platform),
            HoursPlayed = reader.IsDBNull(ordinals.HoursPlayed) ? null : reader.GetInt32(ordinals.HoursPlayed),
            SteamLastPlayedAt = ReadNullableDateTime(reader, ordinals.SteamLastPlayedAt) is { } lastPlayed
                ? DateTime.SpecifyKind(lastPlayed, DateTimeKind.Utc) : null,
            Studio = reader.IsDBNull(ordinals.Studio) ? null : reader.GetString(ordinals.Studio),
        };
    }

    private static DateTime? ReadNullableDateTime(DbDataReader reader, string columnName)
    {
        return ReadNullableDateTime(reader, reader.GetOrdinal(columnName));
    }

    private static DateTime? ReadNullableDateTime(DbDataReader reader, int ordinal)
    {
        return reader.IsDBNull(ordinal) ? null : reader.GetDateTime(ordinal);
    }

    // Older rows / imports can carry "manga", "MOVIE", etc. The rest of the code switches on the
    // canonical spelling, so normalise once at the read boundary without allocating substrings.
    private static string NormalizeMediaType(string value)
    {
        var span = value.AsSpan().Trim();
        if (span.Equals("game", StringComparison.OrdinalIgnoreCase)) return SqliteSchemaInitializer.MediaTypes.Game;
        if (span.Equals("book", StringComparison.OrdinalIgnoreCase)) return SqliteSchemaInitializer.MediaTypes.Book;
        if (span.Equals("manga", StringComparison.OrdinalIgnoreCase)) return SqliteSchemaInitializer.MediaTypes.Manga;
        if (span.Equals("movie", StringComparison.OrdinalIgnoreCase)) return SqliteSchemaInitializer.MediaTypes.Movie;
        if (span.Equals("tvshow", StringComparison.OrdinalIgnoreCase)) return SqliteSchemaInitializer.MediaTypes.TvShow;
        return value;
    }

    internal static async Task<List<TvSeason>> LoadTvSeasons(
        DbConnection conn, string tvShowId, CancellationToken ct, DbTransaction? transaction = null)
    {
        using var cmd = conn.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = "SELECT * FROM TvSeasons WHERE TvShowId = @id ORDER BY SeasonNumber;";
        cmd.Parameters.Add(new SqliteParameter("@id", tvShowId));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var seasonNumberOrd = reader.GetOrdinal("SeasonNumber");
        var titleOrd = reader.GetOrdinal("Title");
        var coverOrd = reader.GetOrdinal("CoverUrl");
        var currentEpOrd = reader.GetOrdinal("CurrentEpisode");
        var totalEpOrd = reader.GetOrdinal("TotalEpisodes");
        var statusOrd = reader.GetOrdinal("Status");
        var scoreOrd = reader.GetOrdinal("Score");
        var notesOrd = reader.GetOrdinal("Notes");
        var airDateOrd = reader.GetOrdinal("AirDate");
        var episodesDataOrd = reader.GetOrdinal("EpisodesData");
        var tvShowIdOrd = reader.GetOrdinal("TvShowId");

        var list = new List<TvSeason>();
        while (await reader.ReadAsync(ct))
        {
            list.Add(new TvSeason
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                SeasonNumber = reader.GetInt32(seasonNumberOrd),
                Title = reader.GetString(titleOrd),
                CoverUrl = reader.IsDBNull(coverOrd) ? null : reader.GetString(coverOrd),
                CurrentEpisode = reader.GetInt32(currentEpOrd),
                TotalEpisodes = reader.GetInt32(totalEpOrd),
                Status = (MediaStatus)reader.GetInt32(statusOrd),
                Score = reader.IsDBNull(scoreOrd) ? null : reader.GetInt32(scoreOrd),
                Notes = reader.IsDBNull(notesOrd) ? null : reader.GetString(notesOrd),
                AirDate = ReadNullableDateTime(reader, airDateOrd),
                EpisodesData = reader.IsDBNull(episodesDataOrd) ? null : reader.GetString(episodesDataOrd),
                TvShowId = Guid.Parse(reader.GetString(tvShowIdOrd)),
            });
        }
        return list;
    }

    internal static async Task<List<MangaVolume>> LoadMangaVolumes(
        DbConnection conn, string mangaId, CancellationToken ct, DbTransaction? transaction = null)
    {
        using var cmd = conn.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = "SELECT * FROM MangaVolumes WHERE MangaId = @id ORDER BY VolumeNumber;";
        cmd.Parameters.Add(new SqliteParameter("@id", mangaId));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var volumeNumberOrd = reader.GetOrdinal("VolumeNumber");
        var titleOrd = reader.GetOrdinal("Title");
        var coverOrd = reader.GetOrdinal("CoverUrl");
        var currentPageOrd = reader.GetOrdinal("CurrentPage");
        var totalPagesOrd = reader.GetOrdinal("TotalPages");
        var currentChapterOrd = reader.GetOrdinal("CurrentChapter");
        var totalChaptersOrd = reader.GetOrdinal("TotalChapters");
        var statusOrd = reader.GetOrdinal("Status");
        var scoreOrd = reader.GetOrdinal("Score");
        var notesOrd = reader.GetOrdinal("Notes");
        var releaseDateOrd = reader.GetOrdinal("ReleaseDate");
        var mangaIdOrd = reader.GetOrdinal("MangaId");

        var list = new List<MangaVolume>();
        while (await reader.ReadAsync(ct))
        {
            list.Add(new MangaVolume
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                VolumeNumber = reader.GetInt32(volumeNumberOrd),
                Title = reader.GetString(titleOrd),
                CoverUrl = reader.IsDBNull(coverOrd) ? null : reader.GetString(coverOrd),
                CurrentPage = reader.GetInt32(currentPageOrd),
                TotalPages = reader.GetInt32(totalPagesOrd),
                CurrentChapter = reader.GetInt32(currentChapterOrd),
                TotalChapters = reader.GetInt32(totalChaptersOrd),
                Status = (MediaStatus)reader.GetInt32(statusOrd),
                Score = reader.IsDBNull(scoreOrd) ? null : reader.GetInt32(scoreOrd),
                Notes = reader.IsDBNull(notesOrd) ? null : reader.GetString(notesOrd),
                ReleaseDate = ReadNullableDateTime(reader, releaseDateOrd),
                MangaId = Guid.Parse(reader.GetString(mangaIdOrd)),
            });
        }
        return list;
    }

    /// <summary>Loads media items with filtering, sorting and franchise included.</summary>
    /// <summary>Loads every row from MediaItems in a single pass without page truncation or OFFSET re-scans.</summary>
    public Task<List<MediaItem>> LoadAllMediaItemsAsync(CancellationToken ct = default, bool includeDetailBlobs = true)
        => LoadMediaItemsAsync(null, null, null, null, null, null, ct, limit: null, offset: null, includeDetailBlobs: includeDetailBlobs, unbounded: true);

    public async Task<List<MediaItem>> LoadMediaItemsAsync(
        string? mediaType,
        MediaStatus? status,
        bool? isAnime,
        string? search,
        string? sortBy,
        string? sortOrder,
        CancellationToken ct = default,
        int? limit = null,
        int? offset = null,
        PromotedSubcategory? includeSubcategory = null,
        IReadOnlyList<PromotedSubcategory>? excludeSubcategories = null,
        bool includeDetailBlobs = true,
        bool unbounded = false,
        string? source = null,
        bool includeSearchFields = false)
    {
        // Server-side safety default: cap payloads so a missing client limit can never
        // serialize a multi-hundred-megabyte JSON string that blows past V8's string limit.
        var effectiveLimit = limit is > 0 ? Math.Min(limit.Value, 2000) : 500;
        var effectiveOffset = offset ?? 0;

        // "anime" is not a stored MediaType: rows are TvShow/Movie carrying an IsAnime flag, so
        // the alias must translate into the flag filter — matching MediaType = 'anime' would
        // silently return 0 rows.
        if (string.Equals(mediaType, "anime", StringComparison.OrdinalIgnoreCase))
        {
            mediaType = null;
            isAnime = true;
        }

        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var cmd = conn.CreateCommand();
        var includeSearchTitles = includeSearchFields || !string.IsNullOrWhiteSpace(search);
        var selectCols = includeDetailBlobs ? "m.*" : ListMediaItemColumns
            + (includeSearchTitles ? ", m.AltTitles" : "")
            + (includeSearchFields ? ", m.LinkedSourcesJson" : "")
            + (includeSearchFields && !includeDetailBlobs ? ", substr(m.Description, 1, 420) AS Description" : "");
        var sb = new System.Text.StringBuilder($"""
            SELECT {selectCols}, COALESCE(f.CustomTitle, f.Name) as FranchiseName, f.Description as FranchiseDescription, COALESCE(f.CustomCoverUrl, f.CoverUrl) as FranchiseCoverUrl
            FROM MediaItems m
            LEFT JOIN Franchises f ON m.FranchiseId = f.Id AND f.IsUserConfirmed = 1
            WHERE 1=1
            """);
        var paramIndex = 0;

        if (!string.IsNullOrEmpty(mediaType))
        {
            var canonicalType = mediaType.Trim().ToLowerInvariant() switch
            {
                "movie" => SqliteSchemaInitializer.MediaTypes.Movie,
                "tvshow" => SqliteSchemaInitializer.MediaTypes.TvShow,
                "game" => SqliteSchemaInitializer.MediaTypes.Game,
                "book" => SqliteSchemaInitializer.MediaTypes.Book,
                "manga" => SqliteSchemaInitializer.MediaTypes.Manga,
                _ => null,
            };
            if (canonicalType is not null)
            {
                // Exact equality lets SQLite use IX_MediaItems_MediaType / composite indexes.
                sb.Append(" AND m.MediaType = @p").Append(paramIndex);
                cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", canonicalType));
            }
            else
            {
                sb.Append(" AND LOWER(m.MediaType) = LOWER(@p").Append(paramIndex).Append(')');
                cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", mediaType));
            }
            paramIndex++;
        }

        if (status is { } s)
        {
            sb.Append(" AND m.Status = @p").Append(paramIndex);
            cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", (int)s));
            paramIndex++;
        }

        if (isAnime is { } anime)
        {
            // The flag columns are nullable and each belongs to its own media type, so the filter
            // is scoped per type with NULL read as "not anime". The parameter is bound strictly as
            // 0/1 integer: SQLite stores the flags as integers, and a bool bind would never match.
            sb.Append(
                " AND ((m.MediaType = 'TvShow' AND COALESCE(m.TvShow_IsAnime, 0) = @isAnime)"
                + " OR (m.MediaType = 'Movie' AND COALESCE(m.Movie_IsAnime, 0) = @isAnime))");
            cmd.Parameters.Add(new SqliteParameter("@isAnime", anime ? 1 : 0));
        }

        // Вынесенная подкатегория: строка должна удовлетворять её условию (формат/жанр/тег).
        if (includeSubcategory is { } include)
        {
            sb.Append(" AND ").Append(PromotedSubcategorySql.MatchCondition(include, "m."));
            PromotedSubcategorySql.BindParameters(cmd, [include]);
        }

        // Родительская категория: элементы, попавшие в любую активную вынесенную подкатегорию
        // этого типа, из выборки исключаются (взаимное исключение, как у «Аниме»).
        if (excludeSubcategories is { Count: > 0 })
        {
            PromotedSubcategorySql.AppendExclusions(sb, excludeSubcategories, "m.");
            PromotedSubcategorySql.BindParameters(cmd, excludeSubcategories);
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            // contains_ci instead of LIKE: Unicode-aware, so Cyrillic and other
            // non-ASCII queries match regardless of letter casing. The romaji
            // columns are per-type (schema splits them), and the franchise name
            // stays searchable so grouping a title never hides it.
            sb.Append(" AND (contains_ci(m.Title, @search) = 1");
            sb.Append(" OR contains_ci(m.OriginalTitle, @search) = 1");
            sb.Append(" OR matches_media_alt_title(m.AltTitles, @search) = 1");
            sb.Append(" OR contains_ci(m.Movie_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(m.TvShow_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(m.Manga_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(COALESCE(f.CustomTitle, f.Name), @search) = 1)");
            cmd.Parameters.Add(new SqliteParameter("@search", search));
        }

        AppendMediaSourceFilter(sb, cmd, source);

        // A duplicate-conflict row is a phantom awaiting its review verdict (merge into the existing
        // title or keep as separate), not a library card: it sits in NeedsReview carrying an
        // object-shaped marker. Import rows keep the candidate array shape there, so the first
        // character is what tells the two kinds apart.
        sb.Append(" AND NOT (m.SyncStatus = @needsReview"
            + " AND substr(COALESCE(m.PendingMatchesJson, ''), 1, 1) = '{')");
        cmd.Parameters.Add(new SqliteParameter("@needsReview", (int)SyncStatus.NeedsReview));

        var orderDir = string.Equals(sortOrder, "asc", StringComparison.OrdinalIgnoreCase) ? "ASC" : "DESC";
        const string completionDate = "COALESCE(m.FinishedAt, m.SteamLastPlayedAt)";
        var orderClause = sortBy?.Trim()?.ToLowerInvariant() switch
        {
            "completedat" or "finishedat" =>
                $"{completionDate} IS NULL ASC, {completionDate} {orderDir}, m.Title ASC",
            "sortactivitydate" or "updatedat" =>
                $"COALESCE(m.LastActivityAt, m.FinishedAt, m.UpdatedAt) {orderDir}, m.Title ASC",
            "searchrelevance" when !string.IsNullOrEmpty(search) =>
                """
                CASE WHEN contains_ci(m.Title, @search) = 1 AND length(m.Title) = length(@search) THEN 0
                     WHEN contains_ci(m.Title, @search) = 1 THEN 1 ELSE 2 END ASC, m.CreatedAt DESC
                """,
            "score" or "userrating" =>
                $"CASE WHEN m.Score IS NULL THEN 1 ELSE 0 END ASC, m.Score {orderDir}, m.Title ASC",
            "releaseyear" =>
                $"CASE WHEN m.ReleaseYear IS NULL OR m.ReleaseYear <= 0 THEN 1 ELSE 0 END ASC, m.ReleaseYear {orderDir}, m.Title ASC",
            "progress" =>
                $"COALESCE(m.CurrentChapter, m.CurrentPage, m.HoursPlayed, 0) {orderDir}, m.Title ASC",
            "title" => $"m.Title {orderDir}",
            _ => $"m.CreatedAt {orderDir}"
        };
        sb.Append(" ORDER BY ").Append(orderClause).Append(", m.Id ASC");
        if (!unbounded)
        {
            sb.Append(" LIMIT @limit OFFSET @offset");
            cmd.Parameters.Add(new SqliteParameter("@limit", effectiveLimit));
            cmd.Parameters.Add(new SqliteParameter("@offset", effectiveOffset));
        }
        sb.Append(';');

        cmd.CommandText = sb.ToString();
        using var reader = await cmd.ExecuteReaderAsync(ct);

        var rows = new List<MediaItemRow>();
        var franchises = new Dictionary<string, Franchise>(StringComparer.OrdinalIgnoreCase);
        var ordinals = new MediaItemOrdinals(reader, includeDetailBlobs, includeSearchTitles, includeSearchFields);
        var franNameOrd = reader.GetOrdinal("FranchiseName");
        var franDescOrd = reader.GetOrdinal("FranchiseDescription");
        var franCoverOrd = reader.GetOrdinal("FranchiseCoverUrl");

        while (await reader.ReadAsync(ct))
        {
            var row = ReadMediaItemRow(reader, in ordinals);
            rows.Add(row);

            if (row.FranchiseId is { } franIdStr
                && !reader.IsDBNull(franNameOrd)
                && !franchises.ContainsKey(franIdStr)
                && Guid.TryParse(franIdStr, out var franGuid))
            {
                franchises[franIdStr] = new Franchise
                {
                    Id = franGuid,
                    IsUserConfirmed = true,
                    Name = reader.GetString(franNameOrd),
                    Description = reader.IsDBNull(franDescOrd) ? null : reader.GetString(franDescOrd),
                    CoverUrl = reader.IsDBNull(franCoverOrd) ? null : reader.GetString(franCoverOrd),
                };
            }
        }

        // Manga keeps scalar chapter/volume columns directly on the MediaItems row, so its
        // volumes are intentionally NOT loaded here (that caused N round-trips and freezes for
        // large manga categories). TvShow.TotalEpisodesCount / TotalEpisodesWatched / Seasons.Count
        // are COMPUTED from the Seasons list, not stored flat, so load all TV-show seasons in ONE
        // batched query instead of per-show round-trips.
        var seasonMap = new Dictionary<string, List<TvSeason>>(StringComparer.OrdinalIgnoreCase);
        List<string>? showIds = null;
        foreach (var row in rows)
        {
            if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow)
            {
                showIds ??= [];
                showIds.Add(row.Id.ToUpperInvariant());
            }
        }
        if (showIds is { Count: > 0 })
        {
            seasonMap = await LoadTvSeasonsBatch(conn, showIds, ct);
        }

        var items = new List<MediaItem>(rows.Count);
        foreach (var row in rows)
        {
            Franchise? franchise = row.FranchiseId != null && franchises.TryGetValue(row.FranchiseId, out var f) ? f : null;
            List<TvSeason>? seasons = null;
            if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow &&
                seasonMap.TryGetValue(row.Id, out var found))
            {
                seasons = found;
            }
            items.Add(ToLibraryEntity(row, franchise, seasons));
        }

        return items;
    }

    /// <summary>Loads media items by explicit ids (projected for lists) without scanning the table.</summary>
    public async Task<Dictionary<Guid, MediaItem>> LoadMediaItemsByIdsAsync(
        IReadOnlyCollection<Guid> ids,
        CancellationToken ct = default)
    {
        var map = new Dictionary<Guid, MediaItem>(ids.Count);
        if (ids.Count == 0) return map;

        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var rows = new List<MediaItemRow>(ids.Count);
        var franchises = new Dictionary<string, Franchise>(StringComparer.OrdinalIgnoreCase);
        var idStrings = new HashSet<string>(ids.Count, StringComparer.OrdinalIgnoreCase);
        foreach (var id in ids) idStrings.Add(id.ToString().ToUpperInvariant());

        foreach (var chunk in idStrings.Chunk(500))
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $"""
                SELECT {ListMediaItemColumns}, COALESCE(f.CustomTitle, f.Name) as FranchiseName, f.Description as FranchiseDescription, COALESCE(f.CustomCoverUrl, f.CoverUrl) as FranchiseCoverUrl
                FROM MediaItems m
                LEFT JOIN Franchises f ON m.FranchiseId = f.Id AND f.IsUserConfirmed = 1
                WHERE m.Id IN ({string.Join(",", chunk.Select((_, i) => $"@id{i}"))})
                """;
            for (var i = 0; i < chunk.Length; i++)
            {
                cmd.Parameters.Add(new SqliteParameter($"@id{i}", chunk[i]));
            }

            using var reader = await cmd.ExecuteReaderAsync(ct);
            var ordinals = new MediaItemOrdinals(reader, includeDetailBlobs: false);
            var franNameOrd = reader.GetOrdinal("FranchiseName");
            var franDescOrd = reader.GetOrdinal("FranchiseDescription");
            var franCoverOrd = reader.GetOrdinal("FranchiseCoverUrl");

            while (await reader.ReadAsync(ct))
            {
                var row = ReadMediaItemRow(reader, in ordinals);
                rows.Add(row);

                if (row.FranchiseId is { } franIdStr
                    && !reader.IsDBNull(franNameOrd)
                    && !franchises.ContainsKey(franIdStr)
                    && Guid.TryParse(franIdStr, out var franGuid))
                {
                    franchises[franIdStr] = new Franchise
                    {
                        Id = franGuid,
                        IsUserConfirmed = true,
                        Name = reader.GetString(franNameOrd),
                        Description = reader.IsDBNull(franDescOrd) ? null : reader.GetString(franDescOrd),
                        CoverUrl = reader.IsDBNull(franCoverOrd) ? null : reader.GetString(franCoverOrd),
                    };
                }
            }
        }

        List<string>? showIds = null;
        foreach (var row in rows)
        {
            if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow)
            {
                showIds ??= [];
                showIds.Add(row.Id.ToUpperInvariant());
            }
        }
        var seasonMap = showIds is { Count: > 0 }
            ? await LoadTvSeasonsBatch(conn, showIds, ct)
            : new Dictionary<string, List<TvSeason>>(StringComparer.OrdinalIgnoreCase);

        foreach (var row in rows)
        {
            Franchise? franchise = row.FranchiseId != null && franchises.TryGetValue(row.FranchiseId, out var f) ? f : null;
            List<TvSeason>? seasons = null;
            if (row.MediaType == SqliteSchemaInitializer.MediaTypes.TvShow &&
                seasonMap.TryGetValue(row.Id, out var found))
            {
                seasons = found;
            }
            var entity = ToLibraryEntity(row, franchise, seasons);
            map[entity.Id] = entity;
        }

        return map;
    }

    /// <summary>
    /// True number of rows matching the media-list filters, ignoring limit/offset.
    /// Applies exactly the same WHERE conditions as <see cref="LoadMediaItemsAsync"/>
    /// (including the "anime" alias and the Unicode-aware search) so the
    /// <c>X-Total-Count</c> header can never disagree with what a limitless
    /// query would have returned.
    /// </summary>
    public async Task<int> GetMediaTotalCountAsync(
        string? mediaType,
        MediaStatus? status,
        bool? isAnime,
        string? search,
        CancellationToken ct = default,
        PromotedSubcategory? includeSubcategory = null,
        IReadOnlyList<PromotedSubcategory>? excludeSubcategories = null,
        string? source = null)
    {
        if (string.Equals(mediaType, "anime", StringComparison.OrdinalIgnoreCase))
        {
            mediaType = null;
            isAnime = true;
        }

        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var cmd = conn.CreateCommand();
        var sb = new System.Text.StringBuilder(@"
            SELECT COUNT(*)
            FROM MediaItems m
            LEFT JOIN Franchises f ON m.FranchiseId = f.Id AND f.IsUserConfirmed = 1
            WHERE 1=1");

        if (!string.IsNullOrEmpty(mediaType))
        {
            sb.Append(" AND LOWER(m.MediaType) = LOWER(@type)");
            cmd.Parameters.Add(new SqliteParameter("@type", mediaType));
        }

        if (status is { } s)
        {
            sb.Append(" AND m.Status = @status");
            cmd.Parameters.Add(new SqliteParameter("@status", (int)s));
        }

        if (isAnime is { } anime)
        {
            sb.Append(
                " AND ((m.MediaType = 'TvShow' AND COALESCE(m.TvShow_IsAnime, 0) = @isAnime)"
                + " OR (m.MediaType = 'Movie' AND COALESCE(m.Movie_IsAnime, 0) = @isAnime))");
            cmd.Parameters.Add(new SqliteParameter("@isAnime", anime ? 1 : 0));
        }

        // Вынесенная подкатегория: тот же match-фрагмент, что и в списке, чтобы счётчик
        // X-Total-Count никогда не расходился с выборкой.
        if (includeSubcategory is { } include)
        {
            sb.Append(" AND ").Append(PromotedSubcategorySql.MatchCondition(include, "m."));
            PromotedSubcategorySql.BindParameters(cmd, [include]);
        }

        if (excludeSubcategories is { Count: > 0 })
        {
            PromotedSubcategorySql.AppendExclusions(sb, excludeSubcategories, "m.");
            PromotedSubcategorySql.BindParameters(cmd, excludeSubcategories);
        }

        if (!string.IsNullOrWhiteSpace(search))
        {
            sb.Append(" AND (contains_ci(m.Title, @search) = 1");
            sb.Append(" OR contains_ci(m.OriginalTitle, @search) = 1");
            sb.Append(" OR matches_media_alt_title(m.AltTitles, @search) = 1");
            sb.Append(" OR contains_ci(m.Movie_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(m.TvShow_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(m.Manga_RomajiTitle, @search) = 1");
            sb.Append(" OR contains_ci(COALESCE(f.CustomTitle, f.Name), @search) = 1)");
            cmd.Parameters.Add(new SqliteParameter("@search", search));
        }

        AppendMediaSourceFilter(sb, cmd, source);

        // A duplicate-conflict row is a phantom awaiting its review verdict (merge into the existing
        // title or keep as separate), not a library card: it sits in NeedsReview carrying an
        // object-shaped marker. Import rows keep the candidate array shape there, so the first
        // character is what tells the two kinds apart.
        sb.Append(" AND NOT (m.SyncStatus = @needsReview"
            + " AND substr(COALESCE(m.PendingMatchesJson, ''), 1, 1) = '{')");
        cmd.Parameters.Add(new SqliteParameter("@needsReview", (int)SyncStatus.NeedsReview));

        cmd.CommandText = sb.ToString();
        var result = await cmd.ExecuteScalarAsync(ct);
        return Convert.ToInt32(result);
    }

    private static void AppendMediaSourceFilter(System.Text.StringBuilder sql, SqliteCommand command, string? source)
    {
        if (string.IsNullOrWhiteSpace(source)) return;
        sql.Append(" AND matches_media_source(m.ExternalSource, m.LinkedSourcesJson, @mediaSource) = 1");
        command.Parameters.Add(new SqliteParameter("@mediaSource", MediaMerger.NormalizeSourceIdentity(source)));
    }

    /// <summary>Loads seasons for many TV shows in one batched query, chunked to stay inside
    /// SQLite's parameter limit.</summary>
    private static async Task<Dictionary<string, List<TvSeason>>> LoadTvSeasonsBatch(
        DbConnection conn, IReadOnlyList<string> tvShowIds, CancellationToken ct)
    {
        var result = new Dictionary<string, List<TvSeason>>(StringComparer.OrdinalIgnoreCase);
        foreach (var chunk in tvShowIds.Chunk(500))
        {
            using var cmd = conn.CreateCommand();
            cmd.CommandText = $"SELECT * FROM TvSeasons WHERE TvShowId IN ({string.Join(",", chunk.Select((_, i) => $"@sid{i}"))}) ORDER BY TvShowId, SeasonNumber;";
            for (var i = 0; i < chunk.Length; i++)
                cmd.Parameters.Add(new SqliteParameter($"@sid{i}", chunk[i]));
            using var reader = await cmd.ExecuteReaderAsync(ct);
            var idOrd = reader.GetOrdinal("Id");
            var seasonNumberOrd = reader.GetOrdinal("SeasonNumber");
            var titleOrd = reader.GetOrdinal("Title");
            var coverOrd = reader.GetOrdinal("CoverUrl");
            var currentEpOrd = reader.GetOrdinal("CurrentEpisode");
            var totalEpOrd = reader.GetOrdinal("TotalEpisodes");
            var statusOrd = reader.GetOrdinal("Status");
            var scoreOrd = reader.GetOrdinal("Score");
            var notesOrd = reader.GetOrdinal("Notes");
            var airDateOrd = reader.GetOrdinal("AirDate");
            var episodesDataOrd = reader.GetOrdinal("EpisodesData");
            var tvShowIdOrd = reader.GetOrdinal("TvShowId");

            while (await reader.ReadAsync(ct))
            {
                var season = new TvSeason
                {
                    Id = Guid.Parse(reader.GetString(idOrd)),
                    SeasonNumber = reader.GetInt32(seasonNumberOrd),
                    Title = reader.GetString(titleOrd),
                    CoverUrl = reader.IsDBNull(coverOrd) ? null : reader.GetString(coverOrd),
                    CurrentEpisode = reader.GetInt32(currentEpOrd),
                    TotalEpisodes = reader.GetInt32(totalEpOrd),
                    Status = (MediaStatus)reader.GetInt32(statusOrd),
                    Score = reader.IsDBNull(scoreOrd) ? null : reader.GetInt32(scoreOrd),
                    Notes = reader.IsDBNull(notesOrd) ? null : reader.GetString(notesOrd),
                    AirDate = ReadNullableDateTime(reader, airDateOrd),
                    EpisodesData = reader.IsDBNull(episodesDataOrd) ? null : reader.GetString(episodesDataOrd),
                    TvShowId = Guid.Parse(reader.GetString(tvShowIdOrd)),
                };
                var key = season.TvShowId.ToString().ToUpperInvariant();
                if (!result.TryGetValue(key, out var list))
                {
                    list = [];
                    result[key] = list;
                }
                list.Add(season);
            }
        }
        return result;
    }

    /// <summary>Inserts a media item row (entity must already have Id set).</summary>
    public async Task InsertMediaItemAsync(
        MediaItem item, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        var row = MediaItemRow.FromEntity(item);
        var result = await conn.ExecuteAsync(
            """
            INSERT INTO MediaItems (
                Id, Title, Status, Score, DetailedScoreJson, StartedAt, FinishedAt, LastActivityAt,
                Notes, DropReason, DropNotes, QuotesJson, Description, TrailerVideoId, CoverUrl, IsCoverBlurred,
                CoversJson, AttachmentsJson, GalleryJson, CreatorImageUrl, SyncStatus, CreatedAt, UpdatedAt, FranchiseId, FranchiseOrder,
                ExternalId, ExternalSource, ImportSource, ExternalRating, ExternalRatingVotes,
                ExternalRatingsJson, NextAutoRefreshAt, AutoRefreshIntervalDays, AutoRefreshOverrideDays, LastAutoRefreshedAt,
                ReleaseDate, ReleaseYear, EndDate, WatchedOn, ReleaseStatus, OriginalLanguage,
                CountryOfOrigin, OriginalTitle, CastJson, StaffJson, TranslatedSynopsis,
                TranslationLanguage, Genres, Tags, UnlockedAchievements, UserPlatform,
                RelatedMediaJson, LinkedSourcesJson, PendingMatchesJson, RelatedSource, RelationsCheckedAt, AchievementsJson,
                RecommendationsJson, RecommendationsUpdatedAt, IsCustomEdited, MediaType,
                AltTitles,
                Book_Format, Book_SeriesTitle,
                Isbn,
                Author, CurrentPage, TotalPages, CurrentChapter, TotalChapters,
                Manga_Author, Manga_RomajiTitle, Manga_Format, CurrentVolume, Manga_TotalVolumes,
                DurationMinutes, Director, Movie_IsAnime, Movie_Studio, Movie_RomajiTitle,
                Network, TvShow_IsAnime, TvShow_Studio, TvShow_RomajiTitle, TvShow_EpisodeDurationMinutes,
                Platform, HoursPlayed, SteamLastPlayedAt, Studio
            ) VALUES (
                @Id, @Title, @Status, @Score, @DetailedScoreJson, @StartedAt, @FinishedAt, @LastActivityAt,
                @Notes, @DropReason, @DropNotes, @QuotesJson, @Description, @TrailerVideoId, @CoverUrl, @IsCoverBlurred,
                @CoversJson, @AttachmentsJson, @GalleryJson, @CreatorImageUrl, @SyncStatus, @CreatedAt, @UpdatedAt, @FranchiseId, @FranchiseOrder,
                @ExternalId, @ExternalSource, @ImportSource, @ExternalRating, @ExternalRatingVotes,
                @ExternalRatingsJson, @NextAutoRefreshAt, @AutoRefreshIntervalDays, @AutoRefreshOverrideDays, @LastAutoRefreshedAt,
                @ReleaseDate, @ReleaseYear, @EndDate, @WatchedOn, @ReleaseStatus, @OriginalLanguage,
                @CountryOfOrigin, @OriginalTitle, @CastJson, @StaffJson, @TranslatedSynopsis,
                @TranslationLanguage, @Genres, @Tags, @UnlockedAchievements, @UserPlatform,
                @RelatedMediaJson, @LinkedSourcesJson, @PendingMatchesJson, @RelatedSource, @RelationsCheckedAt, @AchievementsJson,
                @RecommendationsJson, @RecommendationsUpdatedAt, @IsCustomEdited, @MediaType,
                @AltTitles,
                @Book_Format, @Book_SeriesTitle,
                @Isbn,
                @Author, @CurrentPage, @TotalPages, @CurrentChapter, @TotalChapters,
                @Manga_Author, @Manga_RomajiTitle, @Manga_Format, @CurrentVolume, @Manga_TotalVolumes,
                @DurationMinutes, @Director, @Movie_IsAnime, @Movie_Studio, @Movie_RomajiTitle,
                @Network, @TvShow_IsAnime, @TvShow_Studio, @TvShow_RomajiTitle, @TvShow_EpisodeDurationMinutes,
                @Platform, @HoursPlayed, @SteamLastPlayedAt, @Studio
            );
            """,
            row, transaction);
    }

    /// <summary>Updates a media item while preserving concurrent relation checks unless the cache was explicitly edited.</summary>
    public async Task<int> UpdateMediaItemAsync(
        MediaItem item, CancellationToken ct = default, bool writeRelationCache = false, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        var row = MediaItemRow.FromEntity(item);
        row.WriteRelationCache = writeRelationCache;
        var result = await conn.ExecuteAsync(
            """
            UPDATE MediaItems SET
                Title = @Title, Status = @Status, Score = @Score, DetailedScoreJson = @DetailedScoreJson,
                StartedAt = @StartedAt, FinishedAt = @FinishedAt, LastActivityAt = @LastActivityAt,
                Notes = @Notes, DropReason = @DropReason, DropNotes = @DropNotes, QuotesJson = @QuotesJson,
                Description = @Description, TrailerVideoId = @TrailerVideoId, CoverUrl = @CoverUrl,
                CoversJson = @CoversJson, AttachmentsJson = @AttachmentsJson, GalleryJson = @GalleryJson,
                CreatorImageUrl = @CreatorImageUrl, SyncStatus = @SyncStatus, UpdatedAt = @UpdatedAt,
                ExternalId = @ExternalId,
                ExternalSource = @ExternalSource, ImportSource = @ImportSource, ExternalRating = @ExternalRating,
                ExternalRatingVotes = @ExternalRatingVotes, ExternalRatingsJson = @ExternalRatingsJson,
                NextAutoRefreshAt = CASE
                    WHEN AutoRefreshOverrideDays = 0 THEN NULL
                    WHEN AutoRefreshOverrideDays IS @AutoRefreshOverrideDays THEN @NextAutoRefreshAt
                    ELSE NextAutoRefreshAt END,
                AutoRefreshIntervalDays = CASE WHEN AutoRefreshOverrideDays IS @AutoRefreshOverrideDays
                    THEN @AutoRefreshIntervalDays ELSE AutoRefreshIntervalDays END,
                LastAutoRefreshedAt = CASE WHEN AutoRefreshOverrideDays IS @AutoRefreshOverrideDays
                    THEN @LastAutoRefreshedAt ELSE LastAutoRefreshedAt END,
                ReleaseDate = @ReleaseDate, ReleaseYear = @ReleaseYear,
                EndDate = @EndDate, WatchedOn = @WatchedOn, ReleaseStatus = @ReleaseStatus,
                OriginalLanguage = @OriginalLanguage, CountryOfOrigin = @CountryOfOrigin,
                OriginalTitle = @OriginalTitle, CastJson = @CastJson, StaffJson = @StaffJson,
                TranslatedSynopsis = @TranslatedSynopsis, TranslationLanguage = @TranslationLanguage,
                Genres = @Genres, Tags = @Tags, UnlockedAchievements = @UnlockedAchievements,
                UserPlatform = @UserPlatform,
                RelatedMediaJson = CASE WHEN @WriteRelationCache THEN @RelatedMediaJson
                    WHEN ExternalSource IS NOT @ExternalSource OR ExternalId IS NOT @ExternalId THEN NULL
                    ELSE RelatedMediaJson END,
                LinkedSourcesJson = @LinkedSourcesJson,
                PendingMatchesJson = @PendingMatchesJson,
                RelatedSource = CASE WHEN @WriteRelationCache THEN @RelatedSource
                    WHEN ExternalSource IS NOT @ExternalSource OR ExternalId IS NOT @ExternalId THEN NULL
                    ELSE RelatedSource END,
                RelationsCheckedAt = CASE WHEN @WriteRelationCache THEN @RelationsCheckedAt
                    WHEN ExternalSource IS NOT @ExternalSource OR ExternalId IS NOT @ExternalId THEN NULL
                    ELSE RelationsCheckedAt END,
                AchievementsJson = @AchievementsJson, RecommendationsJson = @RecommendationsJson,
                RecommendationsUpdatedAt = @RecommendationsUpdatedAt, IsCustomEdited = @IsCustomEdited,
                MediaType = CASE WHEN FranchiseId IS NULL THEN @MediaType ELSE MediaType END,
                Author = @Author, CurrentPage = @CurrentPage,
                TotalPages = @TotalPages, CurrentChapter = @CurrentChapter, TotalChapters = @TotalChapters,
                Manga_Author = @Manga_Author, Manga_RomajiTitle = @Manga_RomajiTitle,
                Manga_Format = @Manga_Format, CurrentVolume = @CurrentVolume,
                Manga_TotalVolumes = @Manga_TotalVolumes, DurationMinutes = @DurationMinutes,
                Director = @Director, Movie_IsAnime = CASE WHEN FranchiseId IS NULL THEN @Movie_IsAnime ELSE Movie_IsAnime END,
                Movie_Studio = @Movie_Studio,
                Movie_RomajiTitle = @Movie_RomajiTitle, Network = @Network,
                TvShow_IsAnime = CASE WHEN FranchiseId IS NULL THEN @TvShow_IsAnime ELSE TvShow_IsAnime END,
                TvShow_Studio = @TvShow_Studio,
                TvShow_RomajiTitle = @TvShow_RomajiTitle,
                TvShow_EpisodeDurationMinutes = @TvShow_EpisodeDurationMinutes,
                Platform = @Platform, HoursPlayed = @HoursPlayed, Studio = @Studio,
                SteamLastPlayedAt = CASE
                    WHEN SteamLastPlayedAt IS NULL OR @SteamLastPlayedAt > SteamLastPlayedAt THEN @SteamLastPlayedAt
                    ELSE SteamLastPlayedAt END,
                AltTitles = @AltTitles, Book_Format = @Book_Format, Book_SeriesTitle = @Book_SeriesTitle, Isbn = @Isbn
            WHERE Id = @Id;
            """,
            row, transaction);
        return result;
    }

    public async Task<(bool Updated, string? ExternalSource)> SetMediaCoverBlurAsync(
        Guid id, bool? isCoverBlurred, CancellationToken ct = default)
    {
        await EnsureSchemaAsync(ct);
        using var cmd = Connection.CreateCommand();
        // Metadata and progress writers can hold older item snapshots. Only this preference write
        // updates the stored override, so those writes cannot inadvertently revert it.
        cmd.CommandText = "UPDATE MediaItems SET IsCoverBlurred = @isCoverBlurred WHERE Id = @id RETURNING ExternalSource;";
        cmd.Parameters.AddWithValue("@id", id.ToString().ToUpperInvariant());
        cmd.Parameters.AddWithValue("@isCoverBlurred", (object?)isCoverBlurred ?? DBNull.Value);
        await using var reader = await cmd.ExecuteReaderAsync(ct);
        if (!await reader.ReadAsync(ct)) return (false, null);
        return (true, reader.IsDBNull(0) ? null : reader.GetString(0));
    }

    public async Task SetMediaAutoRefreshAsync(MediaItem item, CancellationToken ct = default)
    {
        await EnsureSchemaAsync(ct);
        using var cmd = Connection.CreateCommand();
        cmd.CommandText = """
            UPDATE MediaItems
            SET AutoRefreshOverrideDays = @overrideDays, AutoRefreshIntervalDays = @intervalDays,
                NextAutoRefreshAt = @nextCheck
            WHERE Id = @id AND (AutoRefreshOverrideDays IS NOT @overrideDays
                OR (@overrideDays = 0 AND NextAutoRefreshAt IS NOT NULL));
            """;
        cmd.Parameters.AddWithValue("@id", item.Id.ToString().ToUpperInvariant());
        cmd.Parameters.AddWithValue("@overrideDays", (object?)item.AutoRefreshOverrideDays ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@intervalDays", item.AutoRefreshIntervalDays);
        cmd.Parameters.AddWithValue("@nextCheck", (object?)item.NextAutoRefreshAt ?? DBNull.Value);
        await cmd.ExecuteNonQueryAsync(ct);
    }

    /// <summary>Deletes a media item row and its dependent rows (seasons, volumes, events, list items).</summary>
    public async Task<int> DeleteMediaItemAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var idStr = id.ToString().ToUpperInvariant();
        await conn.ExecuteAsync("DELETE FROM Events WHERE MediaId = @id;", new { id = idStr });
        await conn.ExecuteAsync("DELETE FROM TvSeasons WHERE TvShowId = @id;", new { id = idStr });
        await conn.ExecuteAsync("DELETE FROM MangaVolumes WHERE MangaId = @id;", new { id = idStr });
        await conn.ExecuteAsync("DELETE FROM CustomListItems WHERE MediaItemId = @id;", new { id = idStr });
        return await conn.ExecuteAsync("DELETE FROM MediaItems WHERE Id = @id;", new { id = idStr });
    }

    /// <summary>Inserts or updates a TV season.</summary>
    public async Task InsertTvSeasonAsync(
        TvSeason season, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        await conn.ExecuteAsync(
            """
            INSERT INTO TvSeasons (Id, SeasonNumber, Title, CoverUrl, CurrentEpisode, TotalEpisodes,
                Status, Score, Notes, AirDate, EpisodesData, TvShowId)
            VALUES (@Id, @SeasonNumber, @Title, @CoverUrl, @CurrentEpisode, @TotalEpisodes,
                @Status, @Score, @Notes, @AirDate, @EpisodesData, @TvShowId)
            ON CONFLICT(Id) DO UPDATE SET
                SeasonNumber = excluded.SeasonNumber, Title = excluded.Title,
                CoverUrl = excluded.CoverUrl, CurrentEpisode = excluded.CurrentEpisode,
                TotalEpisodes = excluded.TotalEpisodes, Status = excluded.Status,
                Score = excluded.Score, Notes = excluded.Notes, AirDate = excluded.AirDate,
                EpisodesData = excluded.EpisodesData;
            """,
            new
            {
                Id = season.Id.ToString().ToUpperInvariant(),
                season.SeasonNumber,
                season.Title,
                season.CoverUrl,
                season.CurrentEpisode,
                season.TotalEpisodes,
                season.Status,
                season.Score,
                season.Notes,
                season.AirDate,
                season.EpisodesData,
                TvShowId = season.TvShowId.ToString().ToUpperInvariant(),
            }, transaction);
    }

    /// <summary>Inserts or updates a manga volume.</summary>
    public async Task InsertMangaVolumeAsync(
        MangaVolume volume, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        await conn.ExecuteAsync(
            """
            INSERT INTO MangaVolumes (Id, VolumeNumber, Title, CoverUrl, CurrentPage, TotalPages,
                CurrentChapter, TotalChapters, Status, Score, Notes, ReleaseDate, MangaId)
            VALUES (@Id, @VolumeNumber, @Title, @CoverUrl, @CurrentPage, @TotalPages,
                @CurrentChapter, @TotalChapters, @Status, @Score, @Notes, @ReleaseDate, @MangaId)
            ON CONFLICT(Id) DO UPDATE SET
                VolumeNumber = excluded.VolumeNumber, Title = excluded.Title,
                CoverUrl = excluded.CoverUrl, CurrentPage = excluded.CurrentPage,
                TotalPages = excluded.TotalPages, CurrentChapter = excluded.CurrentChapter,
                TotalChapters = excluded.TotalChapters, Status = excluded.Status,
                Score = excluded.Score, Notes = excluded.Notes, ReleaseDate = excluded.ReleaseDate;
            """,
            new
            {
                Id = volume.Id.ToString().ToUpperInvariant(),
                volume.VolumeNumber,
                volume.Title,
                CoverUrl = volume.CoverUrl,
                volume.CurrentPage,
                volume.TotalPages,
                volume.CurrentChapter,
                volume.TotalChapters,
                volume.Status,
                volume.Score,
                volume.Notes,
                volume.ReleaseDate,
                MangaId = volume.MangaId.ToString().ToUpperInvariant(),
            }, transaction);
    }

    /// <summary>Inserts a media event.</summary>
    public async Task InsertMediaEventAsync(
        MediaEvent evt, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        if (transaction is null) await EnsureSchemaAsync(ct);
        var conn = Connection;

        await InsertMediaEventCoreAsync(conn, evt, transaction);
    }

    private static Task InsertMediaEventCoreAsync(SqliteConnection conn, MediaEvent evt, SqliteTransaction? tx) =>
        conn.ExecuteAsync(
            """
            INSERT INTO Events (Id, MediaId, Type, OldValue, NewValue, CreatedAt)
            VALUES (@Id, @MediaId, @Type, @OldValue, @NewValue, @CreatedAt);
            """,
            new
            {
                Id = evt.Id.ToString().ToUpperInvariant(),
                MediaId = evt.MediaId.ToString().ToUpperInvariant(),
                evt.Type,
                evt.OldValue,
                evt.NewValue,
                CreatedAt = evt.CreatedAt.ToString("o"),
            }, transaction: tx);

    /// <summary>Persists achievement fields and events, optionally requiring the supplied source binding to still match.</summary>
    public async Task<bool> StoreGameAchievementsAsync(
        VideoGame game, string? schema, IReadOnlyList<string> unlocked, CancellationToken ct,
        bool requireUnchangedLinks = false)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);
        using var tx = conn.BeginTransaction(deferred: false);
        using var cmd = conn.CreateCommand();
        cmd.Transaction = tx;
        cmd.Parameters.AddWithValue("@id", game.Id.ToString().ToUpperInvariant());
        cmd.CommandText = "SELECT UnlockedAchievements FROM MediaItems WHERE Id = @id AND MediaType = 'Game'";
        if (requireUnchangedLinks)
        {
            cmd.CommandText += " AND ExternalSource IS @source AND ExternalId IS @externalId AND LinkedSourcesJson IS @linkedSources";
            cmd.Parameters.AddWithValue("@source", (object?)game.ExternalSource ?? DBNull.Value);
            cmd.Parameters.AddWithValue("@externalId", (object?)game.ExternalId ?? DBNull.Value);
            cmd.Parameters.AddWithValue("@linkedSources", (object?)game.LinkedSourcesJson ?? DBNull.Value);
        }
        var previous = await cmd.ExecuteScalarAsync(ct);
        if (previous is null) return false;

        var storedUnlocked = previous as string;
        var merged = MediaAchievements.MergeUnlocked(storedUnlocked, unlocked);
        if (schema is null && merged == storedUnlocked) return true;

        cmd.CommandText = """
            UPDATE MediaItems
            SET AchievementsJson = COALESCE(@schema, AchievementsJson), UnlockedAchievements = @unlocked, UpdatedAt = @updatedAt
            WHERE Id = @id;
            """;
        cmd.Parameters.AddWithValue("@schema", (object?)schema ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@unlocked", (object?)merged ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@updatedAt", DateTime.UtcNow.ToString("o"));
        await cmd.ExecuteNonQueryAsync(ct);
        foreach (var name in MediaAchievements.NewlyUnlocked(storedUnlocked, merged))
        {
            await InsertMediaEventCoreAsync(conn, MediaEventRecorder.AchievementUnlocked(game, name), tx);
        }
        tx.Commit();

        game.AchievementsJson = schema ?? game.AchievementsJson;
        game.UnlockedAchievements = merged;
        return true;
    }

    // ------------------------------------------------------------------
    // Settings (AppSetting)
    // ------------------------------------------------------------------

    /// <summary>Reads a single setting value by key.</summary>
    public async Task<string?> GetSettingAsync(string key, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT Value FROM Settings WHERE Key = @key;";
        cmd.Parameters.Add(new SqliteParameter("@key", key));
        var result = await cmd.ExecuteScalarAsync(ct);
        return result is string s ? s : null;
    }

    /// <summary>Upserts a single setting.</summary>
    public async Task SetSettingAsync(
        string key, string value, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO Settings (Key, Value, UpdatedAt) VALUES (@key, @value, @updatedAt)
            ON CONFLICT(Key) DO UPDATE SET Value = @value, UpdatedAt = @updatedAt;
            """,
            new { key, value, updatedAt = DateTime.UtcNow }, transaction);
    }

    /// <summary>Deletes a single setting by key.</summary>
    public async Task<int> DeleteSettingAsync(string key, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync("DELETE FROM Settings WHERE Key = @key;", new { key });
    }

    // ------------------------------------------------------------------
    // ApiTokens
    // ------------------------------------------------------------------

    /// <summary>Finds an API token by its hash.</summary>
    public async Task<ApiToken?> GetApiTokenByHashAsync(string tokenHash, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM ApiTokens WHERE TokenHash = @hash;";
        cmd.Parameters.Add(new SqliteParameter("@hash", tokenHash));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? ReadApiToken(reader) : null;
    }

    /// <summary>Finds an API token by its id.</summary>
    public async Task<ApiToken?> GetApiTokenByIdAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM ApiTokens WHERE Id = @id;";
        cmd.Parameters.Add(new SqliteParameter("@id", id.ToString().ToUpperInvariant()));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? ReadApiToken(reader) : null;
    }

    /// <summary>Returns all API tokens.</summary>
    public async Task<List<ApiToken>> GetAllApiTokensAsync(CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM ApiTokens ORDER BY CreatedAt DESC;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<ApiToken>();
        while (await reader.ReadAsync(ct))
        {
            list.Add(ReadApiToken(reader));
        }
        return list;
    }

    private static ApiToken ReadApiToken(System.Data.Common.DbDataReader reader)
    {
        var canReadOrd = reader.GetOrdinal("CanRead");
        var canWriteOrd = reader.GetOrdinal("CanWrite");
        var canDeleteOrd = reader.GetOrdinal("CanDelete");
        var modeOrd = reader.GetOrdinal("EndpointRuleMode");
        var scopesOrd = reader.GetOrdinal("EndpointScopesJson");

        return new ApiToken
        {
            Id = Guid.Parse(reader.GetString(reader.GetOrdinal("Id"))),
            Name = reader.GetString(reader.GetOrdinal("Name")),
            TokenHash = reader.GetString(reader.GetOrdinal("TokenHash")),
            TokenPrefix = reader.GetString(reader.GetOrdinal("TokenPrefix")),
            CreatedAt = reader.GetDateTime(reader.GetOrdinal("CreatedAt")),
            LastUsedAt = reader.IsDBNull(reader.GetOrdinal("LastUsedAt")) ? null : reader.GetDateTime(reader.GetOrdinal("LastUsedAt")),
            ExpiresAt = reader.IsDBNull(reader.GetOrdinal("ExpiresAt")) ? null : reader.GetDateTime(reader.GetOrdinal("ExpiresAt")),
            CanRead = reader.IsDBNull(canReadOrd) || reader.GetInt64(canReadOrd) != 0,
            CanWrite = reader.IsDBNull(canWriteOrd) || reader.GetInt64(canWriteOrd) != 0,
            CanDelete = reader.IsDBNull(canDeleteOrd) || reader.GetInt64(canDeleteOrd) != 0,
            EndpointRuleMode = reader.IsDBNull(modeOrd) ? "all" : reader.GetString(modeOrd),
            EndpointScopesJson = reader.IsDBNull(scopesOrd) ? "[]" : reader.GetString(scopesOrd),
        };
    }

    /// <summary>Updates the LastUsedAt of an API token.</summary>
    public async Task UpdateApiTokenLastUsedAsync(Guid id, DateTime? lastUsed, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            "UPDATE ApiTokens SET LastUsedAt = @lastUsed WHERE Id = @id;",
            new { id = id.ToString().ToUpperInvariant(), lastUsed });
    }

    /// <summary>Creates a new API token.</summary>
    public async Task CreateApiTokenAsync(ApiToken token, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO ApiTokens (Id, Name, TokenHash, TokenPrefix, CreatedAt, LastUsedAt, ExpiresAt, CanRead, CanWrite, CanDelete, EndpointRuleMode, EndpointScopesJson)
            VALUES (@Id, @Name, @TokenHash, @TokenPrefix, @CreatedAt, @LastUsedAt, @ExpiresAt, @CanRead, @CanWrite, @CanDelete, @EndpointRuleMode, @EndpointScopesJson);
            """,
            new
            {
                Id = token.Id.ToString().ToUpperInvariant(),
                token.Name,
                token.TokenHash,
                token.TokenPrefix,
                CreatedAt = token.CreatedAt.ToString("o"),
                LastUsedAt = token.LastUsedAt?.ToString("o"),
                ExpiresAt = token.ExpiresAt?.ToString("o"),
                CanRead = token.CanRead ? 1 : 0,
                CanWrite = token.CanWrite ? 1 : 0,
                CanDelete = token.CanDelete ? 1 : 0,
                token.EndpointRuleMode,
                token.EndpointScopesJson,
            });
    }

    /// <summary>Updates an existing API token's name and permissions without changing its secret hash.</summary>
    public async Task<ApiToken?> UpdateApiTokenAsync(
        Guid id, string name, bool canRead, bool canWrite, bool canDelete,
        string ruleMode, string scopesJson, CancellationToken ct = default)
    {
        await EnsureSchemaAsync(ct);
        using var command = Connection.CreateCommand();
        command.CommandText = """
            UPDATE ApiTokens
            SET Name = @name, CanRead = @read, CanWrite = @write, CanDelete = @delete,
                EndpointRuleMode = @mode, EndpointScopesJson = @scopes
            WHERE Id = @id
            RETURNING *;
            """;
        command.Parameters.AddWithValue("@id", id.ToString().ToUpperInvariant());
        command.Parameters.AddWithValue("@name", name);
        command.Parameters.AddWithValue("@read", canRead);
        command.Parameters.AddWithValue("@write", canWrite);
        command.Parameters.AddWithValue("@delete", canDelete);
        command.Parameters.AddWithValue("@mode", ruleMode);
        command.Parameters.AddWithValue("@scopes", scopesJson);
        using var reader = await command.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? ReadApiToken(reader) : null;
    }

    /// <summary>Deletes an API token by id.</summary>
    public async Task<int> DeleteApiTokenAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync("DELETE FROM ApiTokens WHERE Id = @id;", new { id = id.ToString().ToUpperInvariant() });
    }

    // ------------------------------------------------------------------
    // Franchises
    // ------------------------------------------------------------------

    /// <summary>Finds a franchise by name (case-insensitive).</summary>
    public async Task<Franchise?> GetFranchiseByNameAsync(string name, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM Franchises WHERE LOWER(Name) = LOWER(@name);";
        cmd.Parameters.Add(new SqliteParameter("@name", name));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        if (!await reader.ReadAsync(ct)) return null;

        return ReadFranchise(reader);
    }

    /// <summary>Returns all franchises.</summary>
    public async Task<List<Franchise>> GetAllFranchisesAsync(CancellationToken ct = default, bool confirmedOnly = false)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = confirmedOnly
            ? "SELECT * FROM Franchises WHERE IsUserConfirmed = 1 ORDER BY Name;"
            : "SELECT * FROM Franchises ORDER BY Name;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var list = new List<Franchise>();
        while (await reader.ReadAsync(ct))
        {
            list.Add(ReadFranchise(reader));
        }
        return list;
    }

    /// <summary>Creates a new franchise.</summary>
    public async Task CreateFranchiseAsync(Franchise franchise, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO Franchises (Id, Name, Description, CoverUrl, MediaType, CustomTitle,
                PrimaryCoverMediaId, CustomCoverUrl, UserRatingOverride, UpdatedAt, IsUserConfirmed)
            VALUES (@Id, @Name, @Description, @CoverUrl, @MediaType, @CustomTitle,
                @PrimaryCoverMediaId, @CustomCoverUrl, @UserRatingOverride, @UpdatedAt, @IsUserConfirmed);
            """,
            new
            {
                Id = franchise.Id.ToString().ToUpperInvariant(),
                franchise.Name,
                Description = (object?)franchise.Description ?? DBNull.Value,
                CoverUrl = (object?)franchise.CoverUrl ?? DBNull.Value,
                franchise.MediaType,
                franchise.CustomTitle,
                PrimaryCoverMediaId = franchise.PrimaryCoverMediaId?.ToString().ToUpperInvariant(),
                franchise.CustomCoverUrl,
                franchise.UserRatingOverride,
                franchise.IsUserConfirmed,
                UpdatedAt = franchise.UpdatedAt?.ToString("O"),
            });
    }

    internal static Franchise ReadFranchise(DbDataReader reader)
    {
        string? Read(string column)
        {
            var ordinal = reader.GetOrdinal(column);
            return reader.IsDBNull(ordinal) ? null : reader.GetString(ordinal);
        }

        return new Franchise
        {
            Id = Guid.Parse(Read("Id")!),
            Name = Read("Name")!,
            Description = Read("Description"),
            CoverUrl = Read("CoverUrl"),
            MediaType = Read("MediaType")!,
            IsUserConfirmed = reader.GetBoolean(reader.GetOrdinal("IsUserConfirmed")),
            CustomTitle = Read("CustomTitle"),
            PrimaryCoverMediaId = Guid.TryParse(Read("PrimaryCoverMediaId"), out var cover) ? cover : null,
            CustomCoverUrl = Read("CustomCoverUrl"),
            UserRatingOverride = reader.IsDBNull(reader.GetOrdinal("UserRatingOverride"))
                ? null : reader.GetDouble(reader.GetOrdinal("UserRatingOverride")),
            UpdatedAt = DateTime.TryParse(Read("UpdatedAt"), null, System.Globalization.DateTimeStyles.RoundtripKind, out var updated)
                ? updated : null,
        };
    }

    // ------------------------------------------------------------------
    // CustomLists / CustomListItems
    // ------------------------------------------------------------------

    /// <summary>Returns all custom lists with their items.</summary>
    public async Task<List<CustomList>> GetCustomListsAsync(CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = "SELECT * FROM CustomLists ORDER BY UpdatedAt DESC;";
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var nameOrd = reader.GetOrdinal("Name");
        var descOrd = reader.GetOrdinal("Description");
        var iconOrd = reader.GetOrdinal("Icon");
        var colorOrd = reader.GetOrdinal("Color");
        var createdOrd = reader.GetOrdinal("CreatedAt");
        var updatedOrd = reader.GetOrdinal("UpdatedAt");
        var smartOrd = reader.GetOrdinal("SmartQueryJson");

        var lists = new List<CustomList>();
        while (await reader.ReadAsync(ct))
        {
            lists.Add(new CustomList
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                Name = reader.GetString(nameOrd),
                Description = reader.IsDBNull(descOrd) ? null : reader.GetString(descOrd),
                Icon = reader.IsDBNull(iconOrd) ? "list" : reader.GetString(iconOrd),
                Color = reader.IsDBNull(colorOrd) ? null : reader.GetString(colorOrd),
                CreatedAt = reader.GetDateTime(createdOrd),
                UpdatedAt = reader.GetDateTime(updatedOrd),
                SmartQueryJson = reader.IsDBNull(smartOrd) ? null : reader.GetString(smartOrd),
                Items = [],
            });
        }
        return lists;
    }

    /// <summary>Returns a single custom list by id.</summary>
    public async Task<CustomList?> GetCustomListAsync(Guid id, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.Transaction = transaction;
        cmd.CommandText = "SELECT * FROM CustomLists WHERE Id = @id;";
        cmd.Parameters.Add(new SqliteParameter("@id", id.ToString().ToUpperInvariant()));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        if (!await reader.ReadAsync(ct)) return null;

        return new CustomList
        {
            Id = Guid.Parse(reader.GetString(reader.GetOrdinal("Id"))),
            Name = reader.GetString(reader.GetOrdinal("Name")),
            Description = reader.IsDBNull(reader.GetOrdinal("Description")) ? null : reader.GetString(reader.GetOrdinal("Description")),
            Icon = reader.IsDBNull(reader.GetOrdinal("Icon")) ? "list" : reader.GetString(reader.GetOrdinal("Icon")),
            Color = reader.IsDBNull(reader.GetOrdinal("Color")) ? null : reader.GetString(reader.GetOrdinal("Color")),
            CreatedAt = reader.GetDateTime(reader.GetOrdinal("CreatedAt")),
            UpdatedAt = reader.GetDateTime(reader.GetOrdinal("UpdatedAt")),
            SmartQueryJson = reader.IsDBNull(reader.GetOrdinal("SmartQueryJson")) ? null : reader.GetString(reader.GetOrdinal("SmartQueryJson")),
            Items = [],
        };
    }

    /// <summary>Returns all items of a custom list ordered by Order.</summary>
    public async Task<List<CustomListItem>> GetCustomListItemsAsync(Guid listId, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT * FROM CustomListItems WHERE ListId = @listId ORDER BY [Order], AddedAt;";
        cmd.Parameters.Add(new SqliteParameter("@listId", listId.ToString().ToUpperInvariant()));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var listIdOrd = reader.GetOrdinal("ListId");
        var mediaItemIdOrd = reader.GetOrdinal("MediaItemId");
        var orderOrd = reader.GetOrdinal("Order");
        var addedAtOrd = reader.GetOrdinal("AddedAt");

        var list = new List<CustomListItem>();
        while (await reader.ReadAsync(ct))
        {
            list.Add(new CustomListItem
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                ListId = Guid.Parse(reader.GetString(listIdOrd)),
                MediaItemId = Guid.Parse(reader.GetString(mediaItemIdOrd)),
                Order = reader.GetInt32(orderOrd),
                AddedAt = reader.GetDateTime(addedAtOrd),
            });
        }
        return list;
    }

    /// <summary>Creates a new custom list.</summary>
    public async Task CreateCustomListAsync(CustomList list, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO CustomLists (Id, Name, Description, Icon, Color, CreatedAt, UpdatedAt, SmartQueryJson)
            VALUES (@Id, @Name, @Description, @Icon, @Color, @CreatedAt, @UpdatedAt, @SmartQueryJson);
            """,
            new
            {
                Id = list.Id.ToString().ToUpperInvariant(),
                list.Name,
                Description = (object?)list.Description ?? DBNull.Value,
                Icon = (object?)list.Icon ?? "list",
                Color = (object?)list.Color ?? DBNull.Value,
                CreatedAt = list.CreatedAt.ToString("o"),
                UpdatedAt = list.UpdatedAt.ToString("o"),
                SmartQueryJson = (object?)list.SmartQueryJson ?? DBNull.Value,
            }, transaction);
    }

    /// <summary>Updates a custom list. Returns false if not found.</summary>
    public async Task<bool> UpdateCustomListAsync(CustomList list, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        var result = await conn.ExecuteAsync(
            """
            UPDATE CustomLists SET Name = @Name, Description = @Description, Icon = @Icon, Color = @Color,
                UpdatedAt = @UpdatedAt, SmartQueryJson = @SmartQueryJson
            WHERE Id = @Id;
            """,
            new
            {
                Id = list.Id.ToString().ToUpperInvariant(),
                list.Name,
                Description = (object?)list.Description ?? DBNull.Value,
                Icon = (object?)list.Icon ?? "list",
                Color = (object?)list.Color ?? DBNull.Value,
                UpdatedAt = DateTime.UtcNow.ToString("o"),
                SmartQueryJson = (object?)list.SmartQueryJson ?? DBNull.Value,
            }, transaction);
        return result > 0;
    }

    /// <summary>Deletes a custom list. Returns false if not found.</summary>
    public async Task<bool> DeleteCustomListAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var result = await conn.ExecuteAsync("DELETE FROM CustomLists WHERE Id = @id;", new { id = id.ToString().ToUpperInvariant() });
        return result > 0;
    }

    /// <summary>Inserts a custom list item with the entity's own Id, Order and AddedAt (no side effects).</summary>
    public async Task InsertCustomListItemAsync(CustomListItem item, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO CustomListItems (Id, ListId, MediaItemId, [Order], AddedAt)
            VALUES (@Id, @ListId, @MediaItemId, @Order, @AddedAt);
            """,
            new
            {
                Id = item.Id.ToString().ToUpperInvariant(),
                ListId = item.ListId.ToString().ToUpperInvariant(),
                MediaItemId = item.MediaItemId.ToString().ToUpperInvariant(),
                item.Order,
                AddedAt = item.AddedAt.ToString("o"),
            });
    }

    /// <summary>Adds a media item to a custom list. Returns false if already present or list/media missing.</summary>
    public async Task<bool> AddCustomListItemAsync(Guid listId, Guid mediaId, CancellationToken ct = default, SqliteTransaction? transaction = null)
    {
        var conn = Connection;
        if (transaction is null) await EnsureSchemaAsync(ct);

        var listIdStr = listId.ToString().ToUpperInvariant();
        var mediaIdStr = mediaId.ToString().ToUpperInvariant();

        using var checkCmd = conn.CreateCommand();
        checkCmd.Transaction = transaction;
        checkCmd.CommandText = """
            SELECT
                EXISTS(SELECT 1 FROM CustomLists WHERE Id = @listId),
                EXISTS(SELECT 1 FROM MediaItems WHERE Id = @mediaId),
                EXISTS(SELECT 1 FROM CustomListItems WHERE ListId = @listId AND MediaItemId = @mediaId),
                (SELECT COALESCE(MAX([Order]), -1) FROM CustomListItems WHERE ListId = @listId);
            """;
        checkCmd.Parameters.Add(new SqliteParameter("@listId", listIdStr));
        checkCmd.Parameters.Add(new SqliteParameter("@mediaId", mediaIdStr));
        using var reader = await checkCmd.ExecuteReaderAsync(ct);
        if (!await reader.ReadAsync(ct)) return false;

        var listExists = reader.GetInt32(0) > 0;
        if (!listExists) return false;

        var mediaExists = reader.GetInt32(1) > 0;
        if (!mediaExists) return false;

        var alreadyPresent = reader.GetInt32(2) > 0;
        if (alreadyPresent) return true;

        var order = (reader.IsDBNull(3) ? -1 : reader.GetInt32(3)) + 1;
        var nowStr = DateTime.UtcNow.ToString("o");

        await conn.ExecuteAsync(
            """
            INSERT INTO CustomListItems (Id, ListId, MediaItemId, [Order], AddedAt)
            VALUES (@Id, @ListId, @MediaItemId, @Order, @AddedAt);
            UPDATE CustomLists SET UpdatedAt = @AddedAt WHERE Id = @ListId;
            """,
            new
            {
                Id = Guid.NewGuid().ToString().ToUpperInvariant(),
                ListId = listIdStr,
                MediaItemId = mediaIdStr,
                Order = order,
                AddedAt = nowStr,
            }, transaction);

        return true;
    }

    /// <summary>Removes a media item from a custom list. Returns false if not present.</summary>
    public async Task<bool> RemoveCustomListItemAsync(Guid listId, Guid mediaId, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        var result = await conn.ExecuteAsync(
            "DELETE FROM CustomListItems WHERE ListId = @listId AND MediaItemId = @mediaId;",
            new { listId = listId.ToString().ToUpperInvariant(), mediaId = mediaId.ToString().ToUpperInvariant() });
        if (result > 0)
        {
            await conn.ExecuteAsync(
                "UPDATE CustomLists SET UpdatedAt = @updatedAt WHERE Id = @listId;",
                new { updatedAt = DateTime.UtcNow.ToString("o"), listId = listId.ToString().ToUpperInvariant() });
        }
        return result > 0;
    }

    /// <summary>Returns non-smart list ids containing the given media item.</summary>
    public async Task<List<Guid>> GetCustomListIdsForMediaAsync(Guid mediaId, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT DISTINCT cli.ListId
            FROM CustomListItems cli
            JOIN CustomLists cl ON cl.Id = cli.ListId
            WHERE cli.MediaItemId = @mediaId AND cl.SmartQueryJson IS NULL;
            """;
        cmd.Parameters.Add(new SqliteParameter("@mediaId", mediaId.ToString().ToUpperInvariant()));
        using var reader = await cmd.ExecuteReaderAsync(ct);
        var ids = new List<Guid>();
        while (await reader.ReadAsync(ct))
        {
            ids.Add(Guid.Parse(reader.GetString(0)));
        }
        return ids;
    }

    // ------------------------------------------------------------------
    // Events
    // ------------------------------------------------------------------

    /// <summary>Returns media events, optionally filtered by media id and/or date.</summary>
    public async Task<List<MediaEvent>> GetMediaEventsAsync(
        Guid? mediaId = null, DateTime? start = null, DateTime? end = null, int limit = 500,
        CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        var sb = new System.Text.StringBuilder("SELECT * FROM Events WHERE 1=1");
        var paramIndex = 0;

        if (mediaId is { } mid)
        {
            sb.Append(" AND MediaId = @p").Append(paramIndex);
            cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", mid.ToString().ToUpperInvariant()));
            paramIndex++;
        }

        if (start is { } s)
        {
            sb.Append(" AND CreatedAt >= @p").Append(paramIndex);
            cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", s.ToString("o")));
            paramIndex++;
        }

        if (end is { } e)
        {
            sb.Append(" AND CreatedAt <= @p").Append(paramIndex);
            cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", e.ToString("o")));
            paramIndex++;
        }

        sb.Append(" ORDER BY CreatedAt DESC LIMIT @p").Append(paramIndex);
        cmd.Parameters.Add(new SqliteParameter($"@p{paramIndex}", limit));
        cmd.CommandText = sb.ToString();

        using var reader = await cmd.ExecuteReaderAsync(ct);
        var idOrd = reader.GetOrdinal("Id");
        var mediaIdOrd = reader.GetOrdinal("MediaId");
        var typeOrd = reader.GetOrdinal("Type");
        var oldOrd = reader.GetOrdinal("OldValue");
        var newOrd = reader.GetOrdinal("NewValue");
        var createdOrd = reader.GetOrdinal("CreatedAt");

        var events = new List<MediaEvent>();
        while (await reader.ReadAsync(ct))
        {
            events.Add(new MediaEvent
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                MediaId = Guid.Parse(reader.GetString(mediaIdOrd)),
                Type = (MediaEventType)reader.GetInt32(typeOrd),
                OldValue = reader.IsDBNull(oldOrd) ? null : reader.GetString(oldOrd),
                NewValue = reader.IsDBNull(newOrd) ? null : reader.GetString(newOrd),
                CreatedAt = reader.GetDateTime(createdOrd),
            });
        }
        return events;
    }

    /// <summary>Deletes a single event by id. Returns rows affected.</summary>
    public async Task<int> DeleteMediaEventAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync("DELETE FROM Events WHERE Id = @id;", new { id = id.ToString().ToUpperInvariant() });
    }

    /// <summary>Deletes all events. Returns rows affected.</summary>
    public async Task<int> DeleteAllMediaEventsAsync(CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync("DELETE FROM Events;");
    }

    /// <summary>Resets StartedAt and FinishedAt on all media items. Returns rows affected.</summary>
    public async Task<int> ResetMediaTimestampsAsync(CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync(
            "UPDATE MediaItems SET StartedAt = NULL, FinishedAt = NULL;");
    }

    // ------------------------------------------------------------------
    // Goals (yearly / thematic challenges)
    // ------------------------------------------------------------------

    public async Task<List<Goal>> GetGoalsByYearAsync(int year, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT Id, Title, Description, Icon, Year, TargetCount, Category, SmartQueryJson, CreatedAt FROM Goals WHERE Year = @year ORDER BY CreatedAt;";
        cmd.Parameters.Add(new SqliteParameter("@year", year));

        using var reader = await cmd.ExecuteReaderAsync(ct);
        var goals = new List<Goal>();
        var idOrd = reader.GetOrdinal("Id");
        var titleOrd = reader.GetOrdinal("Title");
        var descOrd = reader.GetOrdinal("Description");
        var iconOrd = reader.GetOrdinal("Icon");
        var yearOrd = reader.GetOrdinal("Year");
        var targetOrd = reader.GetOrdinal("TargetCount");
        var catOrd = reader.GetOrdinal("Category");
        var smartOrd = reader.GetOrdinal("SmartQueryJson");
        var createdOrd = reader.GetOrdinal("CreatedAt");

        while (await reader.ReadAsync(ct))
        {
            goals.Add(new Goal
            {
                Id = Guid.Parse(reader.GetString(idOrd)),
                Title = reader.GetString(titleOrd),
                Description = reader.IsDBNull(descOrd) ? null : reader.GetString(descOrd),
                Icon = reader.IsDBNull(iconOrd) ? null : reader.GetString(iconOrd),
                Year = reader.GetInt32(yearOrd),
                TargetCount = reader.GetInt32(targetOrd),
                Category = reader.IsDBNull(catOrd) ? null : reader.GetString(catOrd),
                SmartQueryJson = reader.IsDBNull(smartOrd) ? null : reader.GetString(smartOrd),
                CreatedAt = DateTime.Parse(reader.GetString(createdOrd)).ToUniversalTime(),
            });
        }
        return goals;
    }

    public async Task CreateGoalAsync(Goal goal, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        await conn.ExecuteAsync(
            """
            INSERT INTO Goals (Id, Title, Description, Icon, Year, TargetCount, Category, SmartQueryJson, CreatedAt)
            VALUES (@Id, @Title, @Description, @Icon, @Year, @TargetCount, @Category, @SmartQueryJson, @CreatedAt);
            """,
            new
            {
                Id = goal.Id.ToString().ToUpperInvariant(),
                goal.Title,
                goal.Description,
                goal.Icon,
                goal.Year,
                goal.TargetCount,
                goal.Category,
                goal.SmartQueryJson,
                CreatedAt = goal.CreatedAt.ToString("o"),
            });
    }

    public async Task<int> DeleteGoalAsync(Guid id, CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await EnsureSchemaAsync(ct);

        return await conn.ExecuteAsync(
            "DELETE FROM Goals WHERE Id = @id;",
            new { id = id.ToString().ToUpperInvariant() });
    }

    /// <summary>
    /// Seeds the three starter challenges when the year has no goals yet, so a fresh library
    /// opens the Goals screen with something meaningful. Deliberately re-seeds an emptied year:
    /// the presets are cheap to delete and a year without goals reads as "not configured".
    /// </summary>
    public async Task EnsureDefaultGoalsAsync(int year, CancellationToken ct = default)
    {
        if ((await GetGoalsByYearAsync(year, ct)).Count > 0) return;

        await CreateGoalAsync(new Goal
        {
            Title = $"Книжный вызов {year}",
            Description = "Прочитать заданное количество книг за год.",
            Icon = "📚",
            Year = year,
            TargetCount = 12,
            Category = "book",
        }, ct);
        await CreateGoalAsync(new Goal
        {
            Title = $"Киномарафон {year}",
            Description = "Посмотреть заданное количество фильмов за год.",
            Icon = "🎬",
            Year = year,
            TargetCount = 30,
            Category = "movie",
        }, ct);
        await CreateGoalAsync(new Goal
        {
            Title = $"Игровой сезон {year}",
            Description = "Пройти заданное количество игр за год.",
            Icon = "🎮",
            Year = year,
            TargetCount = 10,
            Category = "game",
        }, ct);
    }


    // ------------------------------------------------------------------
    // Schema
    // ------------------------------------------------------------------

    internal async Task<SqliteTransaction> BeginWriteTransactionAsync(CancellationToken ct)
    {
        await EnsureSchemaAsync(ct);
        ct.ThrowIfCancellationRequested();
        // Take the write lock before reading any state the mutation is based on.
        return Connection.BeginTransaction(deferred: false);
    }

    internal async Task EnsureSchemaAsync(CancellationToken ct = default)
    {
        var conn = Connection;
        if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
        await SqliteSchemaInitializer.InitializeAsync(Connection, ct, foreignKeys: !_foreignKeysSuspended);
    }

    // ------------------------------------------------------------------
    // DbSet shim for EF Core compatibility in tests
    // ------------------------------------------------------------------

    /// <summary>Read-only DbSet shim backed by Dapper. All mutations go through the pending queue.</summary>
    public sealed class DbSetShim<T> : IEnumerable<T> where T : class
    {
        private readonly AppDbContext _db;
        private readonly Func<CancellationToken, Task<List<T>>> _loader;

        public DbSetShim(AppDbContext db, Func<CancellationToken, Task<List<T>>> loader)
        {
            _db = db;
            _loader = loader;
        }

        public IEnumerator<T> GetEnumerator()
        {
            return _loader(CancellationToken.None).GetAwaiter().GetResult().GetEnumerator();
        }

        IEnumerator IEnumerable.GetEnumerator()
        {
            return GetEnumerator();
        }

        public void Add(T entity) => _db.Add(entity);
        public void AddRange(IEnumerable<T> entities)
        {
            foreach (var e in entities) _db.Add(e);
        }
        public void AddRange(params T[] entities)
        {
            foreach (var e in entities) _db.Add(e);
        }
        public void Remove(T entity) => _db._pendingRemoves.Add(entity);
        public void RemoveRange(IEnumerable<T> entities)
        {
            foreach (var e in entities) _db._pendingRemoves.Add(e);
        }

        public Task<List<T>> ToListAsync(CancellationToken ct = default) => _loader(ct);
        public List<T> ToList() => _loader(CancellationToken.None).GetAwaiter().GetResult();

        public async Task<T?> FirstOrDefaultAsync(Expression<Func<T, bool>>? predicate = null, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return predicate is null ? all.FirstOrDefault() : all.FirstOrDefault(predicate.Compile());
        }
        public T? FirstOrDefault(Expression<Func<T, bool>>? predicate = null)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return predicate is null ? all.FirstOrDefault() : all.FirstOrDefault(predicate.Compile());
        }

        public async Task<T?> SingleOrDefaultAsync(Expression<Func<T, bool>>? predicate = null, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return predicate is null ? all.SingleOrDefault() : all.SingleOrDefault(predicate.Compile());
        }
        public T? SingleOrDefault(Expression<Func<T, bool>>? predicate = null)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return predicate is null ? all.SingleOrDefault() : all.SingleOrDefault(predicate.Compile());
        }

        public async Task<T> SingleAsync(Expression<Func<T, bool>>? predicate = null, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return predicate is null ? all.Single() : all.Single(predicate.Compile());
        }
        public T Single(Expression<Func<T, bool>>? predicate = null)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return predicate is null ? all.Single() : all.Single(predicate.Compile());
        }

        [global::System.Diagnostics.CodeAnalysis.UnconditionalSuppressMessage(
            "Trimming", "IL2090", Justification = "Test-only EF shim; id property lookup never runs under AOT.")]
        public async Task<T?> FindAsync(object id, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            var idStr = id?.ToString();
            return all.FirstOrDefault(e =>
            {
                var prop = typeof(T).GetProperty("Id") ?? typeof(T).GetProperty("Key");
                if (prop == null) return false;
                var val = prop.GetValue(e);
                return val?.ToString() == idStr;
            });
        }
        public T? Find(Guid id)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return all.FirstOrDefault(e => GetId(e) == id);
        }

        public async Task<bool> AnyAsync(Expression<Func<T, bool>>? predicate = null, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return predicate is null ? all.Any() : all.Any(predicate.Compile());
        }
        public bool Any(Expression<Func<T, bool>>? predicate = null)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return predicate is null ? all.Any() : all.Any(predicate.Compile());
        }

        public async Task<bool> AllAsync(Expression<Func<T, bool>> predicate, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return all.All(predicate.Compile());
        }
        public bool All(Expression<Func<T, bool>> predicate)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return all.All(predicate.Compile());
        }

        public async Task<int> CountAsync(Expression<Func<T, bool>>? predicate = null, CancellationToken ct = default)
        {
            var all = await _loader(ct);
            return predicate is null ? all.Count : all.Count(predicate.Compile());
        }
        public int Count(Expression<Func<T, bool>>? predicate = null)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return predicate is null ? all.Count : all.Count(predicate.Compile());
        }

        public DbSetShim<T> Where(Expression<Func<T, bool>> predicate)
        {
            var all = _loader(CancellationToken.None).GetAwaiter().GetResult();
            return new DbSetShim<T>(_db, _ => Task.FromResult(all.Where(predicate.Compile()).ToList()));
        }

        public DbSetShim<T> AsNoTracking() => this;
        public DbSetShim<T> Include<TProperty>(Expression<Func<T, TProperty>>? navigationExpression = null) => this;

        [global::System.Diagnostics.CodeAnalysis.UnconditionalSuppressMessage(
            "Trimming", "IL2090", Justification = "Test-only EF shim; id property lookup never runs under AOT.")]
        private static Guid GetId(T entity)
        {
            var prop = typeof(T).GetProperty("Id") ?? typeof(T).GetProperty("Id")!;
            return (Guid)prop.GetValue(entity)!;
        }
    }

    /// <summary>Database facade shim for EF Core compatibility in tests.</summary>
    public sealed class DatabaseFacadeShim
    {
        private readonly AppDbContext _db;

        public DatabaseFacadeShim(AppDbContext db) => _db = db;

        private async Task InitializeAsync(CancellationToken ct)
        {
            var conn = _db.Connection;
            if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
            await _db.EnsureSchemaAsync(ct);
        }

        public void EnsureCreated() => InitializeAsync(CancellationToken.None).GetAwaiter().GetResult();
        public Task EnsureCreatedAsync(CancellationToken ct = default) => InitializeAsync(ct);
        public void Migrate() => InitializeAsync(CancellationToken.None).GetAwaiter().GetResult();
        public Task MigrateAsync(CancellationToken ct = default) => InitializeAsync(ct);

        public async Task<int> ExecuteSqlRawAsync(string sql, CancellationToken ct = default)
        {
            var conn = _db.Connection;
            if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
            using var cmd = conn.CreateCommand();
            cmd.CommandText = sql;
            return await cmd.ExecuteNonQueryAsync(ct);
        }

        public async Task<DbTransaction> BeginTransactionAsync(CancellationToken ct = default)
        {
            var conn = _db.Connection;
            if (conn.State != System.Data.ConnectionState.Open) await conn.OpenAsync(ct);
            return await conn.BeginTransactionAsync(ct);
        }
    }

    /// <summary>Change tracker stub for EF Core compatibility in tests.</summary>
    /// <summary>Change tracker stub for EF Core compatibility in tests.</summary>
    public sealed class ChangeTrackerShim
    {
        private readonly AppDbContext _db;
        public ChangeTrackerShim(AppDbContext db) => _db = db;

        public IEnumerable<object> Entries<T>() where T : class => Enumerable.Empty<object>();

        public void Clear() { }

        public enum EntityState
        {
            Unchanged,
            Added,
            Deleted,
            Modified,
            Detached
        }
    }

    public ChangeTrackerShim ChangeTracker => new(this);
}
