using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Features.Settings.UnifiedConfig;

namespace MediaTracker.Server.Features.Settings.ReadingSettings;

public interface ISaveReadingSettingsHandler
{
    Task<Result<ReadingSettingsDto>> HandleAsync(ReadingSettingsDto command, CancellationToken ct);
}

public sealed class SaveReadingSettingsHandler(IUnifiedSettingsService store) : ISaveReadingSettingsHandler
{
    public async Task<Result<ReadingSettingsDto>> HandleAsync(ReadingSettingsDto command, CancellationToken ct)
    {
        var saved = await store.MutateAsync(config =>
        {
            config.ReadingAndPace.BookMinutesPerPage = command.BookPageMinutes;
            config.ReadingAndPace.MangaMinutesPerChapter = command.MangaChapterMinutes;
            return null;
        }, ct);
        return saved.TryGetValue(out var result)
            ? Result<ReadingSettingsDto>.Success(new ReadingSettingsDto(
                result.ReadingAndPace.BookMinutesPerPage, result.ReadingAndPace.MangaMinutesPerChapter))
            : Result<ReadingSettingsDto>.Failure(saved.Error!);
    }
}
