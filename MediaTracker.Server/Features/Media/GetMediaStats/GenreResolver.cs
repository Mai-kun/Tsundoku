using System.Collections.Frozen;
using System.Collections.Immutable;
using System.Text.Json;

using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.Storage;

namespace MediaTracker.Server.Features.Media.GetMediaStats;

/// <summary>
/// Один узел <c>taxonomy</c>: вид записи (genre | subgenre | demographic | theme | format)
/// и родители поджанра для агрегации широкой статистики.
/// </summary>
public sealed record GenreTaxonomyNode(string Kind, string[]? Parents);

/// <summary>
/// Корневая модель <c>genres-dictionary.json</c>. Четыре секции: канонические слаги,
/// приоритетные маппинги источников, глобальные алиасы («один ко многим») и чёрный список
/// технического мусора. Модель зарегистрирована в <see cref="AppJsonSerializerContext"/>,
/// поэтому разбор идёт без рефлексии (NativeAOT) и терпит ручные правки файла
/// (комментарии и висячие запятые пропускаются).
/// </summary>
public sealed record GenreDictionaryModel(
    Dictionary<string, GenreTaxonomyNode>? Taxonomy,
    Dictionary<string, Dictionary<string, string[]>>? Providers,
    Dictionary<string, string[]>? GlobalAliases,
    string[]? Ignored);

/// <summary>
/// Приёмник нераспознанных тегов (карантин жанров). Запись ленивая: только в момент
/// парсинга тега, без фоновых таймеров — внешний Idle Sleep не нарушается.
/// </summary>
public interface IGenreQuarantineSink
{
    /// <summary>Записывает один «промах» резолвинга. Реализация не должна бросать.</summary>
    void Record(string? provider, string normalizedTag, string rawSample);
}

/// <summary>
/// 4-ступенчатый резолвер жанрового тега в канонические латинские слаги, поверх
/// <see cref="FrozenDictionary{TKey,TValue}"/> со span-lookup
/// (<c>GetAlternateLookup&lt;ReadOnlySpan&lt;char&gt;&gt;</c>) и стековым буфером
/// нормализации: хранение и API-контракт жанров — только канонические слаги
/// (<c>action</c>, <c>sci_fi</c>, ...), без русских/английских переводов.
///
/// Порядок прохождения тега: 1) приоритетный маппинг источника <c>providers[providerId]</c>,
/// 2) чёрный список <c>ignored</c> (тихий отброс), 3) <c>globalAliases</c> (маппинг
/// «один ко многим», слаги формата вырезаются из жанрового результата),
/// 4) карантин <c>UnknownGenreTags</c> — неизвестный тег не попадает в жанры тайтла.
/// Повторная нормализация уже сохранённого слага идемпотентна (само-маппинг).
/// </summary>
public static class GenreResolver
{
    private const string EmbeddedResourceName = "MediaTracker.Server.Resources.genres-dictionary.json";
    private const string ExternalOverrideFolder = "data/dictionaries";
    private const string DictionaryFileName = "genres-dictionary.json";

    /// <summary>
    /// Размер стекового буфера нормализации. Теги длиннее уходят на кучу
    /// (<c>new char[len]</c>), оставаясь корректными: нормализованная форма не длиннее входа.
    /// </summary>
    public const int NormalizeStackBufferLength = 128;

    private const string KindFormat = "format";

    private sealed record TaxonomyEntry(string Kind, ImmutableArray<string> Parents)
    {
        public bool IsFormat => string.Equals(Kind, KindFormat, StringComparison.Ordinal);
    }

    private sealed record GenreRegistry(
        FrozenDictionary<string, ImmutableArray<string>> GlobalAliases,
        FrozenDictionary<string, FrozenDictionary<string, ImmutableArray<string>>> Providers,
        FrozenDictionary<string, TaxonomyEntry> Taxonomy,
        FrozenSet<string> Ignored);

    private static readonly Lazy<GenreRegistry> LazyRegistry = new(LoadRegistry);

    private static GenreRegistry Registry => LazyRegistry.Value;

    private static volatile IGenreQuarantineSink? _quarantineSink;

    /// <summary>
    /// Подключает хранилище карантина. Вызывается один раз при старте (до инициализации
    /// схемы, чтобы миграция тоже карантинила нераспознанные legacy-теги); <c>null</c>
    /// отключает запись — тесты так сбрасывают состояние.
    /// </summary>
    public static void SetQuarantineSink(IGenreQuarantineSink? sink) => _quarantineSink = sink;

    /// <summary>
    /// Нормализует входящий тег в <paramref name="output"/>: трим, схлопывание
    /// пробелов/дефисов/подчёркиваний/слэшей в один пробел, <c>char.ToLowerInvariant</c>,
    /// <c>'ё' → 'е'</c>. Возвращает число записанных символов или -1, если буфер мал
    /// (берите буфер не короче входа — нормализованная форма длиннее не бывает).
    /// </summary>
    public static int NormalizeInto(ReadOnlySpan<char> input, Span<char> output)
    {
        var written = 0;
        var inWhitespace = true;
        for (var i = 0; i < input.Length; i++)
        {
            var ch = input[i];
            if (ch is ' ' or '-' or '_' or '/' or '\t' or '\r' or '\n')
            {
                // Ведущие и повторные разделители не пишутся вовсе.
                if (!inWhitespace)
                {
                    if (written >= output.Length) return -1;
                    output[written++] = ' ';
                    inWhitespace = true;
                }
            }
            else
            {
                inWhitespace = false;
                if (written >= output.Length) return -1;
                // 'ё'/'Ё' → 'е' делается до ToLowerInvariant: ToLowerInvariant('Ё') = 'ё',
                // и без явной ветки заглавная Ё ускользала бы из маппинга.
                output[written++] = ch is 'ё' or 'Ё' ? 'е' : char.ToLowerInvariant(ch);
            }
        }

        if (written > 0 && output[written - 1] == ' ')
        {
            written--;
        }

        return written;
    }

    /// <summary>
    /// Шаги 1–4 пайплайна: канонические слаги тега без слагов формата (формат — не жанр
    /// тайтла: «аниме», «книга», «комиксы» в <c>Genres</c> не пишутся). Неизвестный тег
    /// уходит в карантин. <paramref name="providerId"/> — регистронезависимый ключ
    /// приоритетного маппинга ("tmdb", "kinopoisk", ...).
    /// </summary>
    public static ImmutableArray<string> Resolve(
        ReadOnlySpan<char> rawTag, string? providerId = null, bool recordQuarantine = true) =>
        ResolveCore(rawTag, providerId, includeFormats: false, recordQuarantine);

    /// <summary>
    /// Вариант для фильтрации (умные списки, вынесенные подкатегории): слаги формата
    /// учитываются, чтобы фильтр находил тайтлы и по слагу, и по введённому названию
    /// («Комиксы» → comics); промахи карантин не пополняют (путь чтения, не парсинга).
    /// </summary>
    public static ImmutableArray<string> ResolveForFilter(ReadOnlySpan<char> rawTag) =>
        ResolveCore(rawTag, providerId: null, includeFormats: true, recordQuarantine: false);

    /// <summary>Тег распознан (шаги 1–3) и даёт хотя бы один жанровый слаг.</summary>
    public static bool IsKnownTag(string? rawTag) =>
        !string.IsNullOrWhiteSpace(rawTag) && !Resolve(rawTag).IsEmpty;

    /// <summary>Вид записи таксономии для канонического слага ("genre" | "subgenre" | ...).</summary>
    public static string? KindOf(string slug) =>
        Registry.Taxonomy.TryGetValue(slug, out var entry) ? entry.Kind : null;

    /// <summary>Тег заведомо нерелевантен (секция <c>ignored</c>).</summary>
    public static bool IsIgnored(string? rawTag)
    {
        if (string.IsNullOrEmpty(rawTag))
        {
            return false;
        }

        var span = rawTag.AsSpan().Trim();
        Span<char> buffer = span.Length <= NormalizeStackBufferLength
            ? stackalloc char[NormalizeStackBufferLength]
            : new char[span.Length];
        var written = NormalizeInto(span, buffer);
        return written > 0 && Registry.Ignored.GetAlternateLookup<ReadOnlySpan<char>>().Contains(buffer[..written]);
    }

    /// <summary>
    /// Расширяет слаги родителями поджанров для агрегации широкой статистики
    /// (киберпанк подпитывает sci_fi, махо-сёдзё — fantasy). Порядок стабилен, дубликатов нет.
    /// </summary>
    public static ImmutableArray<string> WithParents(ImmutableArray<string> slugs)
    {
        if (slugs.IsEmpty) return ImmutableArray<string>.Empty;
        var taxonomy = Registry.Taxonomy;
        if (slugs.Length == 1)
        {
            var single = slugs[0];
            if (!taxonomy.TryGetValue(single, out var entry) || entry.Parents.Length == 0)
            {
                return slugs;
            }
        }

        var builder = ImmutableArray.CreateBuilder<string>(slugs.Length + 2);
        foreach (var slug in slugs)
        {
            if (!builder.Contains(slug)) builder.Add(slug);
        }
        foreach (var slug in slugs)
        {
            if (!taxonomy.TryGetValue(slug, out var entry)) continue;
            foreach (var parent in entry.Parents)
            {
                if (!builder.Contains(parent)) builder.Add(parent);
            }
        }
        return builder.ToImmutable();
    }

    public static IReadOnlyCollection<string> WithParents(IEnumerable<string> slugs)
    {
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var slug in slugs)
        {
            seen.Add(slug);
        }

        var taxonomy = Registry.Taxonomy;
        foreach (var slug in slugs)
        {
            if (!taxonomy.TryGetValue(slug, out var entry))
            {
                continue;
            }

            foreach (var parent in entry.Parents)
            {
                seen.Add(parent);
            }
        }

        return seen;
    }

    private static ImmutableArray<string> ResolveCore(
        ReadOnlySpan<char> rawTag,
        string? providerId,
        bool includeFormats,
        bool recordQuarantine)
    {
        var trimmed = rawTag.Trim();
        if (trimmed.IsEmpty)
        {
            return ImmutableArray<string>.Empty;
        }

        // Стековый буфер для типовых тегов; фолбэк на кучу для длинных. Нормализованная
        // форма не длиннее входа, поэтому буфера длиной с вход всегда достаточно.
        Span<char> buffer = trimmed.Length <= NormalizeStackBufferLength
            ? stackalloc char[NormalizeStackBufferLength]
            : new char[trimmed.Length];
        var written = NormalizeInto(trimmed, buffer);
        if (written <= 0)
        {
            return ImmutableArray<string>.Empty;
        }

        var data = Registry;
        var key = buffer[..written];

        // Шаг 1: приоритетный маппинг источника.
        if (providerId is not null)
        {
            var provider = providerId.Trim();
            if (data.Providers.TryGetValue(provider, out var mapping)
                || data.Providers.TryGetValue(provider.ToLowerInvariant(), out mapping))
            {
                if (mapping.GetAlternateLookup<ReadOnlySpan<char>>().TryGetValue(key, out var providerSlugs))
                {
                    return includeFormats ? providerSlugs : FilterFormats(providerSlugs, data);
                }
            }
        }

        // Шаг 2: чёрный список — тихий отброс, в карантин не пишется.
        if (data.Ignored.GetAlternateLookup<ReadOnlySpan<char>>().Contains(key))
        {
            return ImmutableArray<string>.Empty;
        }

        // Шаг 3: глобальные алиасы (маппинг «один ко многим»).
        if (data.GlobalAliases.GetAlternateLookup<ReadOnlySpan<char>>().TryGetValue(key, out var slugs))
        {
            return includeFormats ? slugs : FilterFormats(slugs, data);
        }

        // Шаг 4: карантин — тег не попадает в жанры тайтла.
        if (recordQuarantine)
        {
            RecordQuarantine(providerId, key.ToString(), rawTag.ToString());
        }

        return ImmutableArray<string>.Empty;
    }

    private static void RecordQuarantine(string? providerId, string normalizedTag, ReadOnlySpan<char> rawTag)
    {
        var sink = _quarantineSink;
        if (sink is null)
        {
            return;
        }

        try
        {
            // Ключ провайдера приводится к нижнему регистру сразу: у карантина и маппингов
            // providers одно пространство значений ("tmdb", "steam", ...).
            var provider = string.IsNullOrWhiteSpace(providerId)
                ? null
                : providerId.Trim().ToLowerInvariant();
            sink.Record(provider, normalizedTag, rawTag.ToString());
        }
        catch (Exception ex) when (ex is not OutOfMemoryException)
        {
            // Карантин — побочная ветка парсинга: его сбой не должен ронять импорт.
        }
    }

    private static ImmutableArray<string> FilterFormats(ImmutableArray<string> slugs, GenreRegistry data)
    {
        var hasFormat = false;
        foreach (var slug in slugs)
        {
            if (data.Taxonomy.TryGetValue(slug, out var entry) && entry.IsFormat)
            {
                hasFormat = true;
                break;
            }
        }

        if (!hasFormat)
        {
            return slugs;
        }

        var builder = ImmutableArray.CreateBuilder<string>(slugs.Length);
        foreach (var slug in slugs)
        {
            if (data.Taxonomy.TryGetValue(slug, out var entry) && entry.IsFormat)
            {
                continue;
            }

            builder.Add(slug);
        }

        return builder.ToImmutable();
    }

    // ------------------------------------------------------------------
    // Загрузка словаря
    // ------------------------------------------------------------------

    private static GenreRegistry LoadRegistry()
    {
        var model = TryParseEmbedded() ?? new GenreDictionaryModel([], [], [], []);

        try
        {
            var overridePath = Path.Combine(AppPaths.GetAppDirectory(), ExternalOverrideFolder, DictionaryFileName);
            if (File.Exists(overridePath))
            {
                using var stream = File.OpenRead(overridePath);
                var external = JsonSerializer.Deserialize(stream, AppJsonSerializerContext.Default.GenreDictionaryModel);
                model = Merge(model, external);
            }
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            Console.Error.WriteLine($"[GenreResolver] Ignoring broken external genre dictionary override: {ex.Message}");
        }

        return Freeze(model);
    }

    private static GenreDictionaryModel? TryParseEmbedded()
    {
        try
        {
            using var stream = typeof(GenreResolver).Assembly.GetManifestResourceStream(EmbeddedResourceName)
                ?? throw new InvalidOperationException($"Embedded resource '{EmbeddedResourceName}' is missing.");
            return JsonSerializer.Deserialize(stream, AppJsonSerializerContext.Default.GenreDictionaryModel)
                ?? new GenreDictionaryModel([], [], [], []);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            // Сломанный словарь не должен ронять процесс: пайплайн вырождается в отправку
            // всех тегов в карантин (жанры остаются чистыми, пропуск виден в эндпоинте).
            Console.Error.WriteLine($"[GenreResolver] Failed to load the embedded genre dictionary: {ex.Message}");
            return null;
        }
    }

    /// <summary>Внешний override доливает/заменяет записи секциями, не затирая остальное.</summary>
    private static GenreDictionaryModel Merge(GenreDictionaryModel current, GenreDictionaryModel? external)
    {
        if (external is null)
        {
            return current;
        }

        // Модель иммутабельна: слияние собирается в локальные копии, результат — новый экземпляр.
        var taxonomy = new Dictionary<string, GenreTaxonomyNode>(current.Taxonomy ?? []);
        if (external.Taxonomy is { Count: > 0 })
        {
            foreach (var (slug, node) in external.Taxonomy)
            {
                taxonomy[slug] = node;
            }
        }

        var providers = new Dictionary<string, Dictionary<string, string[]>>(current.Providers ?? []);
        if (external.Providers is { Count: > 0 })
        {
            foreach (var (providerId, mapping) in external.Providers)
            {
                if (!providers.TryGetValue(providerId, out var existing))
                {
                    existing = [];
                    providers[providerId] = existing;
                }

                foreach (var (key, slugs) in mapping)
                {
                    existing[key] = slugs;
                }
            }
        }

        var aliases = new Dictionary<string, string[]>(current.GlobalAliases ?? []);
        if (external.GlobalAliases is { Count: > 0 })
        {
            foreach (var (alias, slugs) in external.GlobalAliases)
            {
                aliases[alias] = slugs;
            }
        }

        var ignored = new List<string>(current.Ignored ?? []);
        if (external.Ignored is { Length: > 0 })
        {
            foreach (var tag in external.Ignored)
            {
                if (!ignored.Contains(tag))
                {
                    ignored.Add(tag);
                }
            }
        }

        return new GenreDictionaryModel(taxonomy, providers, aliases, [.. ignored]);
    }

    private static GenreRegistry Freeze(GenreDictionaryModel model)
    {
        // Два прохода: сначала все слаги с видами, затем родители — иначе поджанр,
        // объявленный в JSON раньше своего родителя, терял бы связь.
        var taxonomy = new Dictionary<string, TaxonomyEntry>(StringComparer.Ordinal);
        foreach (var (slug, node) in model.Taxonomy ?? [])
        {
            taxonomy[slug] = new TaxonomyEntry(node.Kind, []);
        }

        foreach (var (slug, node) in model.Taxonomy ?? [])
        {
            if (node.Parents is { Length: > 0 })
            {
                taxonomy[slug] = taxonomy[slug] with { Parents = [.. node.Parents.Where(taxonomy.ContainsKey)] };
            }
        }

        var globalAliases = new Dictionary<string, ImmutableArray<string>>(StringComparer.Ordinal);
        AddAliases(globalAliases, model.GlobalAliases, taxonomy);

        // Само-маппинг нормализованной формы каждого канонического слага: повторная
        // нормализация сохранённых слагов ("sci_fi" → "sci fi" → sci_fi) идемпотентна.
        foreach (var slug in taxonomy.Keys)
        {
            var selfKey = NormalizeKey(slug);
            if (selfKey.Length > 0 && !globalAliases.ContainsKey(selfKey))
            {
                globalAliases[selfKey] = [slug];
            }
        }

        var providers = new Dictionary<string, FrozenDictionary<string, ImmutableArray<string>>>(StringComparer.Ordinal);
        foreach (var (providerId, mapping) in model.Providers ?? [])
        {
            var providerAliases = new Dictionary<string, ImmutableArray<string>>(StringComparer.Ordinal);
            AddAliases(providerAliases, mapping, taxonomy);
            providers[NormalizeKey(providerId)] = providerAliases.ToFrozenDictionary(StringComparer.Ordinal);
        }

        return new GenreRegistry(
            globalAliases.ToFrozenDictionary(StringComparer.Ordinal),
            providers.ToFrozenDictionary(StringComparer.Ordinal),
            taxonomy.ToFrozenDictionary(StringComparer.Ordinal),
            (model.Ignored ?? [])
                .Select(NormalizeKey)
                .Where(tag => tag.Length > 0)
                .ToFrozenSet(StringComparer.Ordinal));
    }

    private static void AddAliases(
        Dictionary<string, ImmutableArray<string>> aliases,
        Dictionary<string, string[]>? source,
        Dictionary<string, TaxonomyEntry> taxonomy)
    {
        if (source is null)
        {
            return;
        }

        foreach (var (rawAlias, rawSlugs) in source)
        {
            var key = NormalizeKey(rawAlias);
            if (key.Length == 0)
            {
                continue;
            }

            var slugs = ImmutableArray.CreateBuilder<string>(rawSlugs.Length);
            foreach (var slug in rawSlugs)
            {
                // Слаги, отсутствующие в taxonomy, выкидываются: опечатка в JSON не должна
                // протаскивать в Genres мусорный «канон».
                if (taxonomy.ContainsKey(slug))
                {
                    slugs.Add(slug);
                }
            }

            // MoveToImmutable требует Count == Capacity, а часть слагов могла быть отброшена.
            aliases[key] = slugs.ToImmutable();
        }
    }

    /// <summary>Нормализация ключей словаря при загрузке: JSON правится руками.</summary>
    private static string NormalizeKey(string raw)
    {
        var span = raw.AsSpan().Trim();
        if (span.IsEmpty)
        {
            return string.Empty;
        }

        Span<char> buffer = span.Length <= NormalizeStackBufferLength
            ? stackalloc char[NormalizeStackBufferLength]
            : new char[span.Length];
        var written = NormalizeInto(span, buffer);
        return written <= 0 ? string.Empty : new string(buffer[..written]);
    }
}
