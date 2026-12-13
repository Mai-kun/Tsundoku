using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Infrastructure.Persistence;

/// <summary>Single-row and grouped operations on the SQLite Settings table.</summary>
public static class AppSettingStore
{
    public const string OfflineModeKey = "App_OfflineMode";

    public static Task SetAsync(AppDbContext db, string key, string value, CancellationToken ct = default) =>
        db.SetSettingAsync(key, value, ct);

    public static Task<string?> ReadAsync(AppDbContext db, string key, CancellationToken ct = default) =>
        db.GetSettingAsync(key, ct);

    internal static async Task SetManyAsync(
        AppDbContext db, Dictionary<string, string> values, CancellationToken ct)
    {
        await db.OpenConnectionAsync(ct);
        using var transaction = db.Connection.BeginTransaction();
        await WriteAsync(db, transaction, values, ct);
        transaction.Commit();
    }

    internal static async Task WriteAsync(
        AppDbContext db, SqliteTransaction transaction, Dictionary<string, string> values, CancellationToken ct)
    {
        foreach (var (key, value) in values)
        {
            ct.ThrowIfCancellationRequested();
            await db.SetSettingAsync(key, value, ct, transaction);
        }
    }

    // One SELECT gives the caller a consistent snapshot even during a grouped update.
    internal static async Task<Dictionary<string, string>> ReadManyAsync(
        AppDbContext db, CancellationToken ct, params string[] keys)
    {
        await db.OpenConnectionAsync(ct);
        using var command = db.Connection.CreateCommand();
        var parameters = new string[keys.Length];
        for (var i = 0; i < keys.Length; i++)
        {
            parameters[i] = $"@key{i}";
            command.Parameters.AddWithValue(parameters[i], keys[i]);
        }
        command.CommandText = $"SELECT Key, Value FROM Settings WHERE Key IN ({string.Join(", ", parameters)});";
        using var reader = await command.ExecuteReaderAsync(ct);
        var values = new Dictionary<string, string>();
        while (await reader.ReadAsync(ct)) values.Add(reader.GetString(0), reader.GetString(1));
        return values;
    }
}
