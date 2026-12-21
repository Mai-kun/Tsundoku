using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Tests;

internal static class MediaFixtures
{
    internal static AppDbContext CreateDatabase(string connectionString)
    {
        var db = new AppDbContext(connectionString);
        try
        {
            db.EnsureSchemaAsync().GetAwaiter().GetResult();
            return db;
        }
        catch
        {
            db.Dispose();
            throw;
        }
    }

    // Deliberate SQL mutations for legacy rows and fault injection only.
    internal static async Task ExecuteFixtureSqlAsync(this AppDbContext db, string sql)
    {
        using var command = db.Connection.CreateCommand();
        command.CommandText = sql;
        await command.ExecuteNonQueryAsync();
    }

    internal static async Task<object?> FixtureScalarAsync(this AppDbContext db, string sql)
    {
        using var command = db.Connection.CreateCommand();
        command.CommandText = sql;
        return await command.ExecuteScalarAsync();
    }

    internal static async Task SeedMediaAsync(this AppDbContext db, params MediaItem[] items)
    {
        foreach (var item in items)
        {
            await db.InsertMediaItemAsync(item);
            if (item is TvShow show)
            {
                foreach (var season in show.Seasons)
                {
                    season.TvShowId = show.Id;
                    await db.InsertTvSeasonAsync(season);
                }
            }
            if (item is Manga manga)
            {
                foreach (var volume in manga.Volumes)
                {
                    volume.MangaId = manga.Id;
                    await db.InsertMangaVolumeAsync(volume);
                }
            }
        }
    }
}
