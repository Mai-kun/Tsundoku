using System.Text.Json;
using System.Text.Json.Nodes;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.ExternalApis.Abstractions;

namespace MediaTracker.Server.Features.Media.MediaContract;

public static class RelatedMediaCache
{
    public const string Collection = "COLLECTION";
    public const string GameSeries = "GAME_SERIES";

    public static string Serialize(IReadOnlyList<ExternalRelationDto> rows) =>
        MediaJsonCache.Serialize(rows);

    public static IReadOnlyList<ExternalRelationDto> Deserialize(string? json, string? fallbackSource = null) =>
        TryDeserialize(json, fallbackSource, out var rows) ? rows : [];

    public static bool TryDeserialize(
        string? json,
        string? fallbackSource,
        out IReadOnlyList<ExternalRelationDto> rows)
    {
        rows = [];
        if (string.IsNullOrWhiteSpace(json))
        {
            return false;
        }

        JsonArray? array;
        try
        {
            array = JsonNode.Parse(json, new JsonNodeOptions { PropertyNameCaseInsensitive = true }) as JsonArray;
        }
        catch (JsonException)
        {
            return false;
        }

        if (array is null)
        {
            return false;
        }

        var parsed = new List<ExternalRelationDto>(array.Count);
        foreach (var node in array)
        {
            if (node is not JsonObject row)
            {
                continue;
            }

            var rawType = ReadString(row["rawRelationType"]) ?? ReadString(row["relationType"]) ?? "OTHER";
            var media = row["media"] as JsonObject ?? NormalizeFlatMedia(row);
            if (ReadString(media["title"]) is not { Length: > 0 })
            {
                continue;
            }

            media["externalId"] = ReadString(media["externalId"]) ?? string.Empty;
            media["type"] = ReadString(media["type"]) ?? string.Empty;
            media["externalSource"] = ReadString(media["externalSource"]) ?? fallbackSource;
            try
            {
                var target = media.Deserialize(AppJsonSerializerContext.Default.ExternalMediaDto);
                if (target is not null)
                {
                    parsed.Add(new ExternalRelationDto(rawType.Trim().ToUpperInvariant(), target));
                }
            }
            catch (JsonException)
            {
                // Skip an unreadable entry while keeping usable results from the same cache.
            }
        }

        rows = parsed;
        return array.Count == 0 || parsed.Count > 0;
    }

    private static JsonObject NormalizeFlatMedia(JsonObject row)
    {
        CopyLegacyField(row, "externalId", "id");
        CopyLegacyField(row, "rating", "score");
        CopyLegacyField(row, "releaseYear", "year");
        CopyLegacyField(row, "runtimeMinutes", "duration");
        CopyLegacyField(row, "totalCount", "episodes");
        if (row["ratings"] is JsonArray ratings)
        {
            foreach (var rating in ratings.OfType<JsonObject>())
            {
                CopyLegacyField(rating, "rating", "score");
            }
        }
        return row;
    }

    private static void CopyLegacyField(JsonObject row, string target, string legacy)
    {
        if (row[target] is null)
        {
            row[target] = row[legacy]?.DeepClone();
        }
    }

    private static string? ReadString(JsonNode? node) =>
        node is JsonValue value && value.TryGetValue<string>(out var text) ? text : null;
}
