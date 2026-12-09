namespace MediaTracker.Server.Features.Franchises;

public sealed record CreateFranchiseRequest(IReadOnlyList<Guid> MediaItemIds, string? Title = null);

public sealed class UpdateFranchiseRequest
{
    public string? CustomTitle { get; init { field = value; HasCustomTitle = true; } }
    public Guid? PrimaryCoverMediaId { get; init { field = value; HasPrimaryCoverMediaId = true; } }
    public string? CustomCoverUrl { get; init { field = value; HasCustomCoverUrl = true; } }
    public double? UserRatingOverride { get; init { field = value; HasUserRatingOverride = true; } }
    public IReadOnlyList<Guid>? MemberIds { get; init; }
    public IReadOnlyList<Guid>? AddMemberIds { get; init; }
    public IReadOnlyList<Guid>? RemoveMemberIds { get; init; }

    internal bool HasCustomTitle { get; private set; }
    internal bool HasPrimaryCoverMediaId { get; private set; }
    internal bool HasCustomCoverUrl { get; private set; }
    internal bool HasUserRatingOverride { get; private set; }
}

public sealed record FranchiseIdDto(Guid Id);

public sealed record FranchiseSuggestionDto(
    Guid Id,
    Guid? TargetFranchiseId,
    string MediaType,
    IReadOnlyList<Guid> MemberItemIds,
    int MatchConfidence,
    string EvidenceSummary,
    string Status,
    DateTime CreatedAt,
    IReadOnlyList<string>? MemberTitles = null);

public sealed record FranchiseSuggestionsDto(
    IReadOnlyList<FranchiseSuggestionDto> Suggestions,
    int PendingCount,
    int ClarificationCount);

public sealed record FranchiseScanResult(int ScannedCount, int SuggestionsCreated, int RelationsUpdated);
public sealed record FranchiseRelationCount(int UncheckedCount);
public sealed record FranchiseRelationJob(Guid? JobId, int UncheckedCount);
