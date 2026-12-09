using System.Text.Json;
using Dapper;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Domain.Enums;
using MediaTracker.Server.Domain.Rules;
using MediaTracker.Server.Features.External.GetExternalRelations;
using MediaTracker.Server.Features.Media.GetMediaList;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Media.MediaContract;
using MediaTracker.Server.Features.Settings.ReadingSettings;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;
using MediaTracker.Server.Infrastructure.Persistence;
using Microsoft.Data.Sqlite;
using Microsoft.Extensions.Caching.Memory;

namespace MediaTracker.Server.Features.Franchises;

public sealed class FranchiseGroupingService(
    AppDbContext db,
    IGetExternalRelationsHandler? relations = null,
    IMemoryCache? cache = null,
    ILogger<FranchiseGroupingService>? logger = null)
{
    private SqliteConnection Connection => db.Connection;
    private static string Key(Guid id) => id.ToString().ToUpperInvariant();
    private static string? KeyOrNull(Guid? id) => id is { } value ? Key(value) : null;
    private static string? Trim(string? value) => string.IsNullOrWhiteSpace(value) ? null : value.Trim();
    private static string Now() => DateTime.UtcNow.ToString("O");

    public async Task<FranchiseScanResult> ScanAsync(CancellationToken ct)
    {
        var library = await db.LoadAllMediaItemsAsync(ct);
        var updated = 0;
        if (relations is not null)
        {
            foreach (var item in library)
            {
                if (await TryFillRelationsAsync(item, ct)) updated++;
            }
        }
        var suggestions = await PersistSuggestionsAsync(library, seeds: null, ct);
        return new FranchiseScanResult(library.Count, suggestions, updated);
    }

    public async Task SuggestForAsync(IReadOnlyCollection<Guid> ids, CancellationToken ct)
    {
        if (ids.Count == 0) return;
        try
        {
            var library = await db.LoadAllMediaItemsAsync(ct);
            await PersistSuggestionsAsync(library, ids.ToHashSet(), ct);
        }
        catch (SqliteException error)
        {
            // The import or add is already committed. A later scan can recover the suggestions.
            logger?.LogWarning(error, "Could not save franchise suggestions after library ingestion");
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
        }
    }

    private async Task<bool> TryFillRelationsAsync(MediaItem item, CancellationToken ct)
    {
        var type = FranchiseMatcher.Category(item);
        var oldPayload = item.RelatedMediaJson;
        var oldRelations = RelatedMediaCache.Deserialize(oldPayload, item.RelatedSource);
        var seriesSource = type switch
        {
            "movie" when !oldRelations.Any(relation => relation.RelationType == RelatedMediaCache.Collection) => "tmdb",
            "game" when !oldRelations.Any(relation => relation.RelationType == RelatedMediaCache.GameSeries &&
                relation.Media.ExternalSource is { } source && MediaMerger.NormalizeSourceKey(source) == "rawg") => "rawg",
            _ => null,
        };
        if (oldRelations.Count > 0 && seriesSource is null) return false;
        var sources = LinkedSourceCatalog.GetFor(item)
            .Select(source => MediaMerger.NormalizeSourceKey(source.Source))
            .Where(source => SupportsRelations(type, source))
            .Distinct(StringComparer.Ordinal).ToList();
        if (seriesSource is not null)
        {
            sources.Remove(seriesSource);
            sources.Insert(0, seriesSource);
        }

        foreach (var source in sources)
        {
            if (oldRelations.Count > 0 && source != seriesSource) continue;
            var kind = source == "tmdb" && oldRelations.Count > 0 ? "series" : "related";
            var result = await relations!.HandleAsync(
                new GetExternalRelationsQuery(type, null, item.Title, source, kind) { LibraryItem = item }, ct);
            if (!result.TryGetValue(out var related) || related.Count == 0) continue;

            var payload = RelatedMediaCache.Serialize([.. oldRelations, .. related]);
            var relatedSource = oldRelations.Count > 0 ? item.RelatedSource ?? source : source;
            // A detail load or enrichment can fill the same cache while the provider request is in flight.
            var affected = await Connection.ExecuteAsync(
                """
                UPDATE MediaItems SET RelatedMediaJson = @payload, RelatedSource = @relatedSource
                WHERE Id = @id AND RelatedMediaJson IS @oldPayload
                    AND ExternalSource IS @oldSource AND ExternalId IS @oldId
                    AND LinkedSourcesJson IS @oldLinks;
                """, new { id = Key(item.Id), payload, relatedSource, oldPayload, oldSource = item.ExternalSource,
                    oldId = item.ExternalId, oldLinks = item.LinkedSourcesJson });
            if (affected == 0) return false;
            item.RelatedMediaJson = payload;
            item.RelatedSource = relatedSource;
            return true;
        }
        return false;
    }

    private static bool SupportsRelations(string type, string source) => (type, source) switch
    {
        ("anime", "anilist" or "shikimori" or "kitsu") => true,
        ("manga", "anilist" or "shikimori" or "kitsu" or "mangadex" or "mangaupdates") => true,
        ("book", "anilist" or "shikimori" or "kitsu") => true,
        ("game", "rawg" or "steam") => true,
        ("movie" or "tvshow", "tmdb") => true,
        _ => false,
    };

    private async Task<int> PersistSuggestionsAsync(
        IReadOnlyList<MediaItem> library, IReadOnlySet<Guid>? seeds, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        var blacklist = await LoadBlacklistAsync();
        var candidates = new FranchiseMatcher(library, blacklist).Find(seeds).ToArray();
        if (candidates.Length == 0) return 0;

        await using var tx = Connection.BeginTransaction(deferred: false);
        var currentBlacklist = await LoadBlacklistAsync(tx);
        var created = 0;
        foreach (var candidate in candidates)
        {
            ct.ThrowIfCancellationRequested();
            var members = await LoadMembershipAsync(candidate.MemberIds, candidate.TargetFranchiseId, tx);
            if (ValidateProposal(candidate.MemberIds, candidate.TargetFranchiseId, candidate.MediaType, members,
                    currentBlacklist) is not null) continue;
            var memberJson = WriteIds(candidate.MemberIds);
            var inserted = await Connection.ExecuteAsync(
                """
                INSERT OR IGNORE INTO FranchisePendingSuggestions
                    (Id, TargetFranchiseId, MediaType, MemberItemIdsJson, MatchConfidence, EvidenceSummary, Status, CreatedAt)
                VALUES (@id, @target, @type, @memberJson, @confidence, @evidence, 'Pending', @createdAt);
                """, new
                {
                    id = Key(Guid.NewGuid()), target = KeyOrNull(candidate.TargetFranchiseId),
                    type = candidate.MediaType, memberJson, confidence = candidate.Confidence,
                    evidence = candidate.Evidence, createdAt = Now(),
                }, tx);
            if (inserted == 0) continue;
            created += inserted;
            await Connection.ExecuteAsync(
                """
                DELETE FROM FranchisePendingSuggestions
                WHERE Status = 'Pending' AND MediaType = @type AND TargetFranchiseId IS @target
                    AND MemberItemIdsJson <> @memberJson
                    AND NOT EXISTS (
                        SELECT 1 FROM json_each(MemberItemIdsJson) prior
                        WHERE prior.value NOT IN (SELECT value FROM json_each(@memberJson))
                    );
                """, new { type = candidate.MediaType, target = KeyOrNull(candidate.TargetFranchiseId), memberJson }, tx);
        }
        await tx.CommitAsync(ct);
        return created;
    }

    public async Task<FranchiseSuggestionsDto> GetSuggestionsAsync(CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        var suggestions = await LoadSuggestionsAsync("Pending");
        var reviewable = new List<FranchiseSuggestionDto>();
        if (suggestions.Count > 0)
        {
            var rows = await Connection.QueryAsync<MembershipRow>(
                MembershipQuery + " WHERE " + VisibleMembership, new { needsReview = (int)SyncStatus.NeedsReview });
            var byId = rows.ToDictionary(row => Guid.Parse(row.Id));
            var byGroup = rows.ToLookup(row => row.FranchiseId);
            var blacklist = await LoadBlacklistAsync();
            foreach (var suggestion in suggestions)
            {
                var members = suggestion.MemberItemIds.Select(id => byId.GetValueOrDefault(id)).OfType<MembershipRow>()
                    .Concat(suggestion.TargetFranchiseId is { } groupId ? byGroup[Key(groupId)] : [])
                    .DistinctBy(row => row.Id).ToArray();
                if (ValidateProposal(suggestion.MemberItemIds, suggestion.TargetFranchiseId, suggestion.MediaType,
                    members, blacklist) is not null) continue;
                reviewable.Add(suggestion with { MemberTitles = suggestion.MemberItemIds.Select(id => byId[id].Title).ToArray() });
            }
        }
        var clarificationCount = await Connection.ExecuteScalarAsync<int>(
            "SELECT COUNT(*) FROM MediaItems WHERE SyncStatus = @status;", new { status = (int)SyncStatus.NeedsReview });
        return new(reviewable, reviewable.Count, clarificationCount + reviewable.Count);
    }

    public async Task<Result<FranchiseDetailsDto>> DetailsAsync(Guid id, CancellationToken ct)
    {
        var franchise = await LoadFranchiseAsync(id, ct);
        if (franchise is null) return Result<FranchiseDetailsDto>.Failure(MissingGroup(id));
        var library = await db.LoadAllMediaItemsAsync(ct);
        var members = library.Where(item => item.FranchiseId == id).ToArray();
        if (members.Length == 0) return Result<FranchiseDetailsDto>.Failure(MissingGroup(id));
        var matcher = new FranchiseMatcher(library, await LoadBlacklistAsync());
        var recommendations = matcher.Recommend(id, members, await LoadSuggestionsAsync("Dismissed"));
        var settings = (await new GetReadingSettingsHandler(db).HandleAsync(ct)).Value;
        return FranchiseAggregation.Build(franchise, members, recommendations, settings).ToResult();
    }

    public async Task<Result<Guid>> CreateAsync(CreateFranchiseRequest request, CancellationToken ct)
    {
        if (request.MediaItemIds is not { Count: >= 2 } ids || ids.Distinct().Count() != ids.Count)
            return Result<Guid>.Failure(Error.Validation("Select at least two distinct items."));

        var library = await db.LoadAllMediaItemsAsync(ct);
        var items = library.Where(item => ids.Contains(item.Id)).ToArray();
        if (items.Length != ids.Count)
            return Result<Guid>.Failure(Error.NotFound("One or more selected library items no longer exist."));

        var order = FranchiseAggregation.OrderMembers(items);
        var category = FranchiseMatcher.Category(order[0]);
        await using var tx = Connection.BeginTransaction(deferred: false);
        var memberships = await LoadMembershipAsync(ids, null, tx);
        if (ValidateAvailability(ids, null, category, memberships) is { } error)
            return Result<Guid>.Failure(error);

        var groupId = Guid.NewGuid();
        await InsertGroupAsync(tx, groupId, category, FranchiseMatcher.GroupName(order[0]), Trim(request.Title));
        await WriteMembersAsync(tx, groupId, order.Select(item => item.Id));
        await RemoveResolvedSuggestionsAsync(tx, groupId, ids);
        await tx.CommitAsync(ct);
        Invalidate();
        return groupId.ToResult();
    }

    public async Task<Result> UpdateAsync(Guid id, UpdateFranchiseRequest request, CancellationToken ct)
    {
        if (request.UserRatingOverride is { } rating && (!double.IsFinite(rating) || rating is < 1 or > 10))
            return Result.Failure(Error.Validation("Rating must be between 1 and 10."));

        var franchise = await LoadFranchiseAsync(id, ct);
        if (franchise is null) return Result.Failure(MissingGroup(id));
        var library = await db.LoadAllMediaItemsAsync(ct);
        var current = library.Where(item => item.FranchiseId == id).ToArray();
        var added = request.AddMemberIds ?? [];
        var removed = (request.RemoveMemberIds ?? []).ToHashSet();
        var currentIds = current.Select(item => item.Id).ToHashSet();
        if (!removed.IsSubsetOf(currentIds) || added.Any(removed.Contains))
            return Result.Failure(Error.Validation("Removed items must be current members and cannot also be added."));

        var desired = currentIds.Except(removed).Concat(added).ToHashSet();
        if (request.MemberIds is { } requestedOrder &&
            (requestedOrder.Count != desired.Count || !desired.SetEquals(requestedOrder)))
            return Result.Failure(Error.Validation("MemberIds must contain each remaining and added member exactly once."));
        if (request.PrimaryCoverMediaId is { } cover && !desired.Contains(cover))
            return Result.Failure(Error.Validation("Primary cover must belong to a franchise member."));

        await using var tx = Connection.BeginTransaction(deferred: false);
        var memberships = await LoadMembershipAsync(desired, id, tx);
        if (!await GroupExistsAsync(tx, id)) return Result.Failure(MissingGroup(id));
        if (!currentIds.SetEquals(memberships.Where(row => row.FranchiseId == Key(id)).Select(row => Guid.Parse(row.Id))))
            return Result.Failure(Error.Conflict("Franchise membership changed. Reload the group and try again."));
        var category = current.Length > 0 ? FranchiseMatcher.Category(current[0]) : franchise.MediaType;
        if (ValidateAvailability(desired, id, category, memberships) is { } error)
            return Result.Failure(error);
        if (desired.Count == 0)
        {
            await DeleteGroupAsync(tx, id);
        }
        else
        {
            if (request.MemberIds is not null || !currentIds.SetEquals(desired))
            {
                var order = request.MemberIds ?? OrderWithCurrentRanks(library, desired, memberships);
                if (order.Count != desired.Count)
                    return Result.Failure(Error.Conflict("Franchise membership changed. Reload the group and try again."));
                await KeepMemberRejectionsAsync(tx, id, desired);
                await WriteMembersAsync(tx, id, order);
            }
            await Connection.ExecuteAsync(
                """
                UPDATE Franchises SET
                    CustomTitle = CASE WHEN @setTitle THEN @title ELSE CustomTitle END,
                    PrimaryCoverMediaId = CASE WHEN @setCover THEN @coverId
                        WHEN PrimaryCoverMediaId NOT IN (SELECT value FROM json_each(@members)) THEN NULL
                        ELSE PrimaryCoverMediaId END,
                    CustomCoverUrl = CASE WHEN @setUrl THEN @coverUrl ELSE CustomCoverUrl END,
                    UserRatingOverride = CASE WHEN @setRating THEN @rating ELSE UserRatingOverride END,
                    UpdatedAt = @now
                WHERE Id = @id;
                """, new
                {
                    id = Key(id), members = WriteKeys(desired), now = Now(),
                    setTitle = request.HasCustomTitle, title = Trim(request.CustomTitle),
                    setCover = request.HasPrimaryCoverMediaId, coverId = KeyOrNull(request.PrimaryCoverMediaId),
                    setUrl = request.HasCustomCoverUrl, coverUrl = Trim(request.CustomCoverUrl),
                    setRating = request.HasUserRatingOverride, rating = request.UserRatingOverride,
                }, tx);
            await RemoveResolvedSuggestionsAsync(tx, id, desired);
        }
        await tx.CommitAsync(ct);
        Invalidate();
        return Result.Success();
    }

    public async Task<Result> UngroupAsync(Guid id, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        await using var tx = Connection.BeginTransaction(deferred: false);
        if (!await GroupExistsAsync(tx, id)) return Result.Failure(MissingGroup(id));
        await DeleteGroupAsync(tx, id);
        await tx.CommitAsync(ct);
        Invalidate();
        return Result.Success();
    }

    public async Task<Result<Guid>> AcceptAsync(Guid suggestionId, CancellationToken ct)
    {
        var library = await db.LoadAllMediaItemsAsync(ct);
        await using var tx = Connection.BeginTransaction(deferred: false);
        var row = await Connection.QuerySingleOrDefaultAsync<SuggestionRow>(
            """
            SELECT Id, TargetFranchiseId, MediaType, MemberItemIdsJson, MatchConfidence, EvidenceSummary, Status, CreatedAt
            FROM FranchisePendingSuggestions WHERE Id = @id AND Status = 'Pending';
            """, new { id = Key(suggestionId) }, tx);
        if (row is null) return Result<Guid>.Failure(Error.NotFound("Pending suggestion was not found."));
        var suggestion = row.ToDto();
        var memberships = await LoadMembershipAsync(suggestion.MemberItemIds, suggestion.TargetFranchiseId, tx);
        var blacklist = await LoadBlacklistAsync(tx);
        if (ValidateProposal(suggestion.MemberItemIds, suggestion.TargetFranchiseId, suggestion.MediaType,
                memberships, blacklist) is { } error) return Result<Guid>.Failure(error);
        if (!new FranchiseMatcher(library, blacklist).SupportsProposal(
                suggestion.TargetFranchiseId, suggestion.MediaType, suggestion.MemberItemIds))
        {
            await Connection.ExecuteAsync("DELETE FROM FranchisePendingSuggestions WHERE Id = @id;",
                new { id = row.Id }, tx);
            await tx.CommitAsync(ct);
            return Result<Guid>.Failure(Error.Conflict("The series evidence changed. Scan again for a current suggestion."));
        }

        var order = OrderWithCurrentRanks(library, suggestion.MemberItemIds.ToHashSet(), memberships);
        if (order.Count != suggestion.MemberItemIds.Count)
            return Result<Guid>.Failure(Error.Conflict("Library membership changed. Scan again for a current suggestion."));

        var groupId = suggestion.TargetFranchiseId ?? Guid.NewGuid();
        if (suggestion.TargetFranchiseId is null)
        {
            await InsertGroupAsync(tx, groupId, suggestion.MediaType,
                FranchiseMatcher.GroupName(library.Single(item => item.Id == order[0])), null);
        }
        else
        {
            await Connection.ExecuteAsync("UPDATE Franchises SET UpdatedAt = @now WHERE Id = @id;",
                new { now = Now(), id = Key(groupId) }, tx);
        }
        await WriteMembersAsync(tx, groupId, order);
        await RemoveResolvedSuggestionsAsync(tx, groupId, suggestion.MemberItemIds);
        await tx.CommitAsync(ct);
        Invalidate();
        return groupId.ToResult();
    }

    public async Task<Result> DismissAsync(Guid id, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        var changed = await Connection.ExecuteAsync(
            "UPDATE FranchisePendingSuggestions SET Status = 'Dismissed' WHERE Id = @id;", new { id = Key(id) });
        return changed == 0 ? Result.Failure(Error.NotFound("Franchise suggestion was not found.")) : Result.Success();
    }

    public async Task<Result> SetBlacklistAsync(Guid id, Guid itemId, bool blocked, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        await using var tx = Connection.BeginTransaction(deferred: false);
        if (!await GroupExistsAsync(tx, id)) return Result.Failure(MissingGroup(id));
        var members = await LoadMembershipAsync([itemId], id, tx);
        var candidate = members.SingleOrDefault(row => row.Id == Key(itemId));
        if (candidate is null) return Result.Failure(Error.NotFound("Library item was not found."));
        if (blocked && (candidate.FranchiseId == Key(id) ||
            !members.Any(row => row.FranchiseId == Key(id) && row.MediaType == candidate.MediaType)))
            return Result.Failure(Error.Validation("Select a same-category item outside the group."));
        var parameters = new { id = Key(Guid.NewGuid()), type = candidate.MediaType, source = FranchiseMatcher.FranchiseKey(id),
            item = Key(itemId), now = Now() };
        if (blocked)
        {
            await Connection.ExecuteAsync(
                """
                INSERT OR IGNORE INTO FranchiseSuggestionBlacklist (Id, MediaType, SourceKey, RejectedItemId, CreatedAt)
                VALUES (@id, @type, @source, @item, @now);
                """, parameters, tx);
            await Connection.ExecuteAsync(
                """
                DELETE FROM FranchisePendingSuggestions
                WHERE Status = 'Pending' AND MediaType = @type
                    AND EXISTS (SELECT 1 FROM json_each(MemberItemIdsJson) j WHERE upper(j.value) = @item)
                    AND (TargetFranchiseId = @groupId OR EXISTS (
                        SELECT 1 FROM json_each(MemberItemIdsJson) j
                        JOIN MediaItems m ON m.Id = upper(j.value) WHERE m.FranchiseId = @groupId
                    ));
                """, new { groupId = Key(id), item = Key(itemId), type = candidate.MediaType }, tx);
        }
        else
        {
            await Connection.ExecuteAsync(
                """
                DELETE FROM FranchiseSuggestionBlacklist
                WHERE RejectedItemId = @item AND (
                    SourceKey = @source OR (MediaType = @type AND SourceKey IN (
                        SELECT 'item:' || lower(Id) FROM MediaItems WHERE FranchiseId = @groupId
                    ))
                );
                """, new { parameters.item, parameters.source, parameters.type, groupId = Key(id) }, tx);
        }
        await tx.CommitAsync(ct);
        return Result.Success();
    }

    private static Error MissingGroup(Guid id) => Error.NotFound($"Franchise '{id}' was not found.");

    private async Task<Franchise?> LoadFranchiseAsync(Guid id, CancellationToken ct)
    {
        await db.EnsureSchemaAsync(ct);
        using var cmd = Connection.CreateCommand();
        cmd.CommandText = "SELECT * FROM Franchises WHERE Id = @id AND IsUserConfirmed = 1;";
        cmd.Parameters.AddWithValue("@id", Key(id));
        await using var reader = await cmd.ExecuteReaderAsync(ct);
        return await reader.ReadAsync(ct) ? AppDbContext.ReadFranchise(reader) : null;
    }

    private async Task<bool> GroupExistsAsync(SqliteTransaction tx, Guid id) =>
        await Connection.ExecuteScalarAsync<int>("SELECT EXISTS(SELECT 1 FROM Franchises WHERE Id = @id AND IsUserConfirmed = 1);",
            new { id = Key(id) }, tx) == 1;

    private Task InsertGroupAsync(SqliteTransaction tx, Guid id, string type, string name, string? title) =>
        Connection.ExecuteAsync(
            """
            INSERT INTO Franchises (Id, Name, MediaType, CustomTitle, UpdatedAt, IsUserConfirmed)
            VALUES (@id, @name, @type, @title, @now, 1);
            """, new { id = Key(id), name, type, title, now = Now() }, tx);

    private async Task DeleteGroupAsync(SqliteTransaction tx, Guid id)
    {
        await KeepMemberRejectionsAsync(tx, id, []);
        await Connection.ExecuteAsync(
            """
            UPDATE MediaItems SET FranchiseId = NULL, FranchiseOrder = NULL WHERE FranchiseId = @id;
            DELETE FROM FranchiseSuggestionBlacklist WHERE SourceKey = @source;
            DELETE FROM Franchises WHERE Id = @id;
            """, new { id = Key(id), source = FranchiseMatcher.FranchiseKey(id) }, tx);
    }

    // A group-level rejection follows the departing members when the group key stops applying.
    private Task KeepMemberRejectionsAsync(SqliteTransaction tx, Guid id, IEnumerable<Guid> remaining) =>
        Connection.ExecuteAsync(
            """
            INSERT OR IGNORE INTO FranchiseSuggestionBlacklist (Id, MediaType, SourceKey, RejectedItemId, CreatedAt)
            SELECT lower(hex(randomblob(16))), b.MediaType, 'item:' || lower(m.Id), b.RejectedItemId, b.CreatedAt
            FROM FranchiseSuggestionBlacklist b JOIN MediaItems m ON m.FranchiseId = @id
            WHERE b.SourceKey = @source AND m.Id NOT IN (SELECT value FROM json_each(@remaining))
                AND m.Id <> b.RejectedItemId;
            """, new { id = Key(id), source = FranchiseMatcher.FranchiseKey(id), remaining = WriteKeys(remaining) }, tx);

    private Task WriteMembersAsync(SqliteTransaction tx, Guid id, IEnumerable<Guid> order) =>
        Connection.ExecuteAsync(
            """
            UPDATE MediaItems SET FranchiseId = NULL, FranchiseOrder = NULL
            WHERE FranchiseId = @id AND Id NOT IN (SELECT value FROM json_each(@orderJson));
            UPDATE MediaItems SET FranchiseId = @id, FranchiseOrder = (
                SELECT key + 1 FROM json_each(@orderJson) WHERE value = MediaItems.Id
            ) WHERE Id IN (SELECT value FROM json_each(@orderJson));
            """, new { id = Key(id), orderJson = WriteKeys(order) }, tx);

    private Task<IEnumerable<FranchiseBlacklistEntry>> LoadBlacklistAsync(SqliteTransaction? tx = null) =>
        Connection.QueryAsync<FranchiseBlacklistEntry>(
            "SELECT MediaType, SourceKey, RejectedItemId FROM FranchiseSuggestionBlacklist;", transaction: tx);

    private async Task<IReadOnlyList<FranchiseSuggestionDto>> LoadSuggestionsAsync(string status) =>
        (await Connection.QueryAsync<SuggestionRow>(
            """
            SELECT Id, TargetFranchiseId, MediaType, MemberItemIdsJson, MatchConfidence, EvidenceSummary, Status, CreatedAt
            FROM FranchisePendingSuggestions WHERE Status = @status ORDER BY CreatedAt, Id;
            """, new { status })).Select(row => row.ToDto()).ToArray();

    private Task RemoveResolvedSuggestionsAsync(SqliteTransaction tx, Guid target, IEnumerable<Guid> ids) =>
        Connection.ExecuteAsync(
            """
            DELETE FROM FranchisePendingSuggestions
            WHERE Status = 'Pending' AND (TargetFranchiseId IS NULL OR TargetFranchiseId = @target)
                AND NOT EXISTS (
                    SELECT 1 FROM json_each(MemberItemIdsJson) j
                    WHERE upper(j.value) NOT IN (SELECT value FROM json_each(@members))
                );
            """, new { target = Key(target), members = WriteKeys(ids) }, tx);

    private const string MembershipQuery = """
        SELECT m.Id, m.Title, f.Id AS FranchiseId, m.FranchiseOrder,
            CASE WHEN m.Movie_IsAnime = 1 OR m.TvShow_IsAnime = 1 THEN 'anime' ELSE lower(m.MediaType) END AS MediaType
        FROM MediaItems m
        LEFT JOIN Franchises f ON f.Id = m.FranchiseId AND f.IsUserConfirmed = 1
        """;
    private const string VisibleMembership =
        "NOT (SyncStatus = @needsReview AND substr(COALESCE(PendingMatchesJson, ''), 1, 1) = '{')";

    private async Task<MembershipRow[]> LoadMembershipAsync(IEnumerable<Guid> ids, Guid? target, SqliteTransaction tx) =>
        (await Connection.QueryAsync<MembershipRow>(
            MembershipQuery + " WHERE (m.Id IN (SELECT value FROM json_each(@ids)) OR f.Id = @target) AND " + VisibleMembership,
            new { ids = WriteKeys(ids), target = KeyOrNull(target), needsReview = (int)SyncStatus.NeedsReview }, tx)).ToArray();

    private static IReadOnlyList<Guid> OrderWithCurrentRanks(
        IEnumerable<MediaItem> library, IReadOnlySet<Guid> selected, IReadOnlyCollection<MembershipRow> rows)
    {
        var ranks = rows.ToDictionary(row => Guid.Parse(row.Id), row => row.FranchiseId is not null ? row.FranchiseOrder : null);
        var items = library.Where(item => selected.Contains(item.Id)).ToArray();
        foreach (var item in items) item.FranchiseOrder = ranks.GetValueOrDefault(item.Id);
        return FranchiseAggregation.OrderMembers(items).Select(item => item.Id).ToArray();
    }

    private static Error? ValidateAvailability(
        IReadOnlyCollection<Guid> ids, Guid? target, string type, IReadOnlyCollection<MembershipRow> rows)
    {
        var wanted = ids.Select(Key).ToHashSet();
        var selected = rows.Where(row => wanted.Contains(row.Id)).ToArray();
        if (selected.Length != ids.Count) return Error.NotFound("One or more selected library items no longer exist.");
        if (selected.Any(row => row.MediaType != type)) return Error.Validation("All members must belong to the same category.");
        if (selected.Any(row => row.FranchiseId is not null && row.FranchiseId != KeyOrNull(target)))
            return Error.Conflict("A selected item is already in a different franchise.");
        return null;
    }

    private static Error? ValidateProposal(
        IReadOnlyCollection<Guid> ids, Guid? target, string type, IReadOnlyCollection<MembershipRow> rows,
        IEnumerable<FranchiseBlacklistEntry> blacklist)
    {
        if (ValidateAvailability(ids, target, type, rows) is { } error) return error;
        var wanted = ids.ToHashSet();
        if (target is { } id && (!rows.Any(row => row.FranchiseId == Key(id)) ||
            rows.Any(row => row.FranchiseId == Key(id) && !wanted.Contains(Guid.Parse(row.Id))) ||
            rows.All(row => row.FranchiseId == Key(id))))
            return Error.Conflict("Franchise membership changed. Scan again for a current suggestion.");
        var oldMembers = rows.Where(row => row.FranchiseId is not null).Select(row => Guid.Parse(row.Id)).ToHashSet();
        var itemSources = ids.ToDictionary(FranchiseMatcher.ItemKey);
        if (blacklist.Any(entry => entry.MediaType == type && Guid.TryParse(entry.RejectedItemId, out var rejected) &&
            wanted.Contains(rejected) &&
            (target is { } targetId && entry.SourceKey == FranchiseMatcher.FranchiseKey(targetId) && !oldMembers.Contains(rejected) ||
             itemSources.TryGetValue(entry.SourceKey, out var sourceId) &&
                (!oldMembers.Contains(sourceId) || !oldMembers.Contains(rejected)))))
            return Error.Conflict("The suggestion contains a blacklisted member.");
        return null;
    }

    private void Invalidate()
    {
        logger?.LogDebug("Franchise membership or presentation changed");
        MediaListCache.Invalidate();
        AdvancedStatsCalculator.InvalidateCache(cache);
        TasteProfileCalculator.InvalidateCache(cache);
    }

    private static string WriteIds(IEnumerable<Guid> ids) =>
        JsonSerializer.Serialize(ids.ToArray(), AppJsonSerializerContext.Default.GuidArray);

    private static string WriteKeys(IEnumerable<Guid> ids) =>
        JsonSerializer.Serialize(ids.Select(Key).ToArray(), AppJsonSerializerContext.Default.StringArray);

    internal sealed record MembershipRow(string Id, string Title, string? FranchiseId, int? FranchiseOrder, string MediaType);

    internal sealed record SuggestionRow(string Id, string? TargetFranchiseId, string MediaType, string MemberItemIdsJson,
        int MatchConfidence, string EvidenceSummary, string Status, string CreatedAt)
    {
        internal FranchiseSuggestionDto ToDto() => new(Guid.Parse(Id),
            Guid.TryParse(TargetFranchiseId, out var target) ? target : null,
            MediaType,
            JsonSerializer.Deserialize(MemberItemIdsJson, AppJsonSerializerContext.Default.GuidArray) ?? [],
            MatchConfidence, EvidenceSummary, Status, DateTime.Parse(CreatedAt, null, global::System.Globalization.DateTimeStyles.RoundtripKind));
    }
}
