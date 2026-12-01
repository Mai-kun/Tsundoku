using System.Data.Common;

using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Settings.GenreQuarantine;

/// <summary>Одна запись карантина нераспознанных жанровых тегов.</summary>
public sealed record UnknownGenreTagDto(
    string Provider,
    string NormalizedTag,
    string RawSample,
    int HitCount,
    DateTime LastSeenUtc);

/// <summary>
/// Лёгкое хранилище карантина жанровых тегов (<c>UnknownGenreTags</c> в tracker.db).
/// Наполняется лениво — только в момент парсинга тега, который резолвер не распознал;
/// никаких фоновых таймеров, так что внешний Idle Sleep не нарушается. Каждая запись —
/// короткоживущее соединение: в простое таблица не держит ни файл, ни память.
/// </summary>
public sealed class UnknownGenreTagStore(string connectionString) : IGenreQuarantineSink
{
    /// <summary>Лимит выдачи эндпоинта карантина: топ-теги, а не весь дамп.</summary>
    public const int DefaultTopLimit = 100;

    /// <summary>UPSERT: первый промах создаёт строку, повторные наращивают счётчик.</summary>
    public void Record(string? provider, string normalizedTag, string rawSample)
    {
        if (string.IsNullOrWhiteSpace(normalizedTag))
        {
            return;
        }

        try
        {
            using var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString);
            connection.Open();

            using var command = connection.CreateCommand();
            command.CommandText = @"
INSERT INTO UnknownGenreTags (Provider, NormalizedTag, RawSample, HitCount, LastSeenUtc)
VALUES (@provider, @tag, @sample, 1, @seen)
ON CONFLICT (Provider, NormalizedTag) DO UPDATE SET
    HitCount = HitCount + 1,
    LastSeenUtc = excluded.LastSeenUtc,
    RawSample = excluded.RawSample;";

            // Provider NOT NULL: NULL в ключе конфликта UPSERT не матчится (NULL != NULL).
            AddParameter(command, "@provider", string.IsNullOrWhiteSpace(provider) ? string.Empty : provider.Trim().ToLowerInvariant());
            AddParameter(command, "@tag", normalizedTag);
            AddParameter(command, "@sample", rawSample is { Length: > 256 } ? rawSample[..256] : rawSample);
            AddParameter(command, "@seen", DateTime.UtcNow.ToString("o"));

            command.ExecuteNonQuery();
        }
        catch (Exception ex) when (ex is not OutOfMemoryException and not OperationCanceledException)
        {
            // Карантин — побочная ветка парсинга: недоступная БД не должна ломать импорт
            // (при старте схема создаётся до первого парсинга, здесь остаётся лишь гонка
            // на редких параллельных записях — потеря одного апдейта счётчика допустима).
        }
    }

    /// <summary>Топ нераспознанных тегов по частоте — для просмотра в настройках.</summary>
    public async Task<IReadOnlyList<UnknownGenreTagDto>> GetTopAsync(int limit, CancellationToken ct = default)
    {
        await using var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString);
        await connection.OpenAsync(ct);

        using var command = connection.CreateCommand();
        command.CommandText = $@"
SELECT Provider, NormalizedTag, RawSample, HitCount, LastSeenUtc
FROM UnknownGenreTags
ORDER BY HitCount DESC, NormalizedTag ASC
LIMIT {Math.Clamp(limit, 1, 500)};";

        var result = new List<UnknownGenreTagDto>();
        await using var reader = await command.ExecuteReaderAsync(ct);
        while (await reader.ReadAsync(ct))
        {
            var lastSeen = DateTime.TryParse(reader.GetString(4), null, global::System.Globalization.DateTimeStyles.RoundtripKind, out var parsed)
                ? parsed
                : DateTime.UtcNow;
            result.Add(new UnknownGenreTagDto(
                reader.IsDBNull(0) ? string.Empty : reader.GetString(0),
                reader.GetString(1),
                reader.IsDBNull(2) ? string.Empty : reader.GetString(2),
                Convert.ToInt32(reader.GetValue(3)),
                lastSeen));
        }

        return result;
    }

    /// <summary>Очистка карантина (кнопка в настройках после правки словаря).</summary>
    public async Task ClearAsync(CancellationToken ct = default)
    {
        await using var connection = new Microsoft.Data.Sqlite.SqliteConnection(connectionString);
        await connection.OpenAsync(ct);
        using var command = connection.CreateCommand();
        command.CommandText = "DELETE FROM UnknownGenreTags;";
        await command.ExecuteNonQueryAsync(ct);
    }

    private static void AddParameter(DbCommand command, string name, object? value)
    {
        var parameter = command.CreateParameter();
        parameter.ParameterName = name;
        parameter.Value = value ?? DBNull.Value;
        command.Parameters.Add(parameter);
    }
}
