using System.Text.Json;
using System.Text.Json.Serialization;
using MediaTracker.Server.Features.Settings.NavigationCategories;

namespace MediaTracker.Server.Features.Settings.UnifiedConfig;

/// <summary>
/// Отдельный source-gen контекст для чтения/записи settings.jsonc: в отличие от
/// <see cref="MediaTracker.Server.Common.Json.AppJsonSerializerContext"/> он включается
/// ReadCommentHandling/AllowTrailingCommas (пользователь редактирует файл блокнотом —
/// комментарии и висячие запятые обязаны читаться) и WriteIndented. Рефлексии нет — 100% NativeAOT.
/// </summary>
[JsonSourceGenerationOptions(
    PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase,
    PropertyNameCaseInsensitive = true,
    ReadCommentHandling = JsonCommentHandling.Skip,
    AllowTrailingCommas = true,
    WriteIndented = true,
    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
    NumberHandling = JsonNumberHandling.AllowReadingFromString)]
[JsonSerializable(typeof(TsundokuSettingsConfig))]
[JsonSerializable(typeof(WindowSettings))]
[JsonSerializable(typeof(AppearanceSettings))]
[JsonSerializable(typeof(StorageSettings))]
[JsonSerializable(typeof(NetworkSettings))]
[JsonSerializable(typeof(SourcesAndSearchSettings))]
[JsonSerializable(typeof(List<SearchAliasSetting>))]
[JsonSerializable(typeof(Dictionary<string, ProviderImportPreset>))]
[JsonSerializable(typeof(ProviderImportPreset))]
[JsonSerializable(typeof(ReadingAndPaceSettings))]
[JsonSerializable(typeof(MediaDetailSettings))]
[JsonSerializable(typeof(LibraryViewSettings))]
[JsonSerializable(typeof(SortPriorityRuleSetting))]
[JsonSerializable(typeof(List<SortPriorityRuleSetting>))]
[JsonSerializable(typeof(Dictionary<string, string>))]
[JsonSerializable(typeof(Dictionary<string, bool>))]
[JsonSerializable(typeof(Dictionary<string, List<string>>))]
[JsonSerializable(typeof(List<string>))]
[JsonSerializable(typeof(List<PromotedSubcategory>))]
[JsonSerializable(typeof(PromotedSubcategory))]
internal sealed partial class UnifiedSettingsJsonContext : JsonSerializerContext
{
}
