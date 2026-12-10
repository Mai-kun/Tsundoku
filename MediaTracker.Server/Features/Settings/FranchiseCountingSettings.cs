using MediaTracker.Server.Infrastructure.Persistence;

namespace MediaTracker.Server.Features.Settings;

public sealed record FranchiseCountingSettingsDto(string? FranchiseCountingMode = null, string[]? BlurredCoverSources = null);

public static class FranchiseCountingSettings
{
    public const string Key = "App_FranchiseCountingMode";
    public const string GroupAsOne = nameof(GroupAsOne);
    public const string CountMembers = nameof(CountMembers);

    public static bool IsValid(string? value) => value is GroupAsOne or CountMembers;

    public static async Task<string> ReadAsync(AppDbContext db, CancellationToken ct) =>
        await AppSettingStore.ReadAsync(db, Key, ct) == CountMembers ? CountMembers : GroupAsOne;
}
