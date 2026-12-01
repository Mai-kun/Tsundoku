using System.Data;
using System.Data.Common;
using System.Globalization;
using System.Text;
using MediaTracker.Server.Features.Media.GetMediaStats;
using MediaTracker.Server.Features.Settings.NavigationCategories;
using Microsoft.Data.Sqlite;

namespace MediaTracker.Server.Infrastructure.Persistence;

/// <summary>
/// SQL-фрагменты сопоставления «элемент библиотеки ↔ вынесенная подкатегория». Все значения
/// идут параметрами (никакой конкатенации пользовательских строк в SQL), условие считается
/// по элементу независимо от типа: формат издания — точным равенством колонки формата,
/// жанр/тег — точным совпадением элемента comma-списка. Значение жанра перед сравнением
/// проходит через GenreResolver: матчятся и канонический слаг ("comics", "fantasy"), и
/// введённое название ("Комиксы", "Фэнтези") — элементы comma-списка хранятся слагами.
/// </summary>
public static class PromotedSubcategorySql
{
    /// <summary>
    /// Условие совпадения строки MediaItems с подкатегорией. <paramref name="columnPrefix"/> —
    /// алиас таблицы в запросе ("m." или пустая строка).
    /// </summary>
    public static string MatchCondition(PromotedSubcategory sub, string columnPrefix)
    {
        var column = MatchColumn(sub.ParentType, sub.MatchKind);
        var param = ParameterName(sub);

        return sub.MatchKind switch
        {
            PromotedMatchKind.Format =>
                $"LOWER(COALESCE({columnPrefix}{column}, '')) = @{param}",
            // Жанры/теги хранятся comma-строкой; пробелы вырезаются с ОБЕИХ сторон (значение и
            // колонка), а границы элементов задаются запятыми в самой строке: "...,Комиксы,..."
            // содержит ",комиксы," но не ",комикс," — целый элемент, не подстрока. Сравнение
            // через contains_ci: встроенный LOWER()/LIKE в SQLite ASCII-only и не берёт кириллицу.
            // Жанровые значения матчатся и слагом, и исходным названием: резолвер даёт канон
            // ("Комиксы" → comics), исходный needles остаётся для строк, записанных мимо пайплайна.
            PromotedMatchKind.Genre => GenreMatchClause(sub, columnPrefix),
            PromotedMatchKind.Tag =>
                $"contains_ci(',' || REPLACE(COALESCE({columnPrefix}{column}, ''), ' ', '') || ',', ',' || @{param} || ',') = 1",
            _ => "1 = 0",
        };
    }

    /// <summary>Значение параметра условия (нормализация как в SQL-фрагменте).</summary>
    public static string ParameterValue(PromotedSubcategory sub) =>
        Needle(sub.MatchValue, sub.MatchKind);

    /// <summary>
    /// Готовый клауз исключения для WHERE/CASE без префикса колонок: "" когда подкатегорий нет,
    /// иначе " AND NOT (frag1 OR frag2)".
    /// </summary>
    public static string ExclusionClause(
        IReadOnlyList<PromotedSubcategory> subcategories,
        string columnPrefix) =>
        subcategories.Count == 0
            ? string.Empty
            : " AND NOT (" +
              string.Join(" OR ", subcategories.Select(s => MatchCondition(s, columnPrefix))) +
              ")";

    /// <summary>
    /// Имя параметра условия — по slug подкатегории: у двух форматов Book ("comics" и
    /// "light-novels") колонка одна, и имя параметра обязано различаться.
    /// </summary>
    public static string ParameterName(PromotedSubcategory sub) =>
        $"sub_{sub.Id.Replace('-', '_')}";

    /// <summary>
    /// Добавляет в запрос исключение всех активных подкатегорий родительского типа: элементы,
    /// попавшие в любую вынесенную категорию, из родительской выборки пропадают.
    /// </summary>
    public static void AppendExclusions(
        StringBuilder sb,
        IReadOnlyList<PromotedSubcategory> subcategories,
        string columnPrefix)
    {
        if (subcategories.Count == 0)
        {
            return;
        }

        sb.Append(ExclusionClause(subcategories, columnPrefix));
    }

    /// <summary>
    /// Привязывает параметры условий к команде (ADO.NET путь — списки и статистика).
    /// Жанровая подкатегория даёт по параметру на каждый needle (слаги + исходное название).
    /// </summary>
    public static void BindParameters(DbCommand cmd, IEnumerable<PromotedSubcategory> subcategories)
    {
        foreach (var sub in subcategories)
        {
            if (sub.MatchKind == PromotedMatchKind.Genre)
            {
                BindGenreParameters(cmd, sub);
            }
            else
            {
                cmd.Parameters.Add(new SqliteParameter(
                    $"@{ParameterName(sub)}", ParameterValue(sub)));
            }
        }
    }

    /// <summary>Привязывает параметры для Dapper-запросов статистики.</summary>
    public static void BindParameters(Dapper.DynamicParameters parameters, IEnumerable<PromotedSubcategory> subcategories)
    {
        foreach (var sub in subcategories)
        {
            if (sub.MatchKind == PromotedMatchKind.Genre)
            {
                BindGenreParameters(parameters, sub);
            }
            else
            {
                parameters.Add($"@{ParameterName(sub)}", ParameterValue(sub));
            }
        }
    }

    /// <summary>
    /// Жанровое условие подкатегории: один параметр на каждый канонический слаг резолвинга
    /// (<c>sub_&lt;id&gt;_&lt;i&gt;</c>) плюс параметр с исходным названием; хотя бы один из них
    /// матчится. Тег нераспознанного жанра не отбрасывает подкатегорию — остаётся исходное
    /// название (совместимо со строками, записанными в БД мимо пайплайна).
    /// </summary>
    private static string GenreMatchClause(PromotedSubcategory sub, string columnPrefix)
    {
        var column = MatchColumn(sub.ParentType, sub.MatchKind);
        var sb = new StringBuilder();
        sb.Append('(');

        var needles = GenreNeedles(sub.MatchValue);
        for (var i = 0; i < needles.Count; i++)
        {
            if (i > 0)
            {
                sb.Append(" OR ");
            }

            sb.Append("contains_ci(',' || REPLACE(COALESCE(")
                .Append(columnPrefix)
                .Append(column)
                .Append(", ''), ' ', '') || ',', ',' || @sub_")
                .Append(sub.Id.Replace('-', '_'))
                .Append('_')
                .Append(i)
                .Append(" || ',') = 1");
        }

        sb.Append(')');
        return sb.ToString();
    }

    /// <summary>Значения для жанрового условия: канонические слаги + исходный needle.</summary>
    public static IReadOnlyList<string> GenreNeedles(string matchValue)
    {
        var raw = Needle(matchValue, PromotedMatchKind.Genre);
        var result = new List<string>();
        foreach (var slug in GenreResolver.ResolveForFilter(matchValue))
        {
            // Слаг не содержит пробелов, поэтому REPLACE-нормализация его не искажает.
            var value = slug.ToLowerInvariant();
            if (!result.Contains(value))
            {
                result.Add(value);
            }
        }

        if (!result.Contains(raw))
        {
            result.Add(raw);
        }

        return result;
    }

    /// <summary>Привязывает параметры жанровых условий к команде (ADO.NET путь).</summary>
    public static void BindGenreParameters(DbCommand cmd, PromotedSubcategory sub)
    {
        var needles = GenreNeedles(sub.MatchValue);
        for (var i = 0; i < needles.Count; i++)
        {
            cmd.Parameters.Add(new SqliteParameter(
                $"@sub_{sub.Id.Replace('-', '_')}_{i}", needles[i]));
        }
    }

    /// <summary>Привязывает параметры жанровых условий для Dapper-запросов.</summary>
    public static void BindGenreParameters(Dapper.DynamicParameters parameters, PromotedSubcategory sub)
    {
        var needles = GenreNeedles(sub.MatchValue);
        for (var i = 0; i < needles.Count; i++)
        {
            parameters.Add($"@sub_{sub.Id.Replace('-', '_')}_{i}", needles[i]);
        }
    }

    private static string Needle(string matchValue, string matchKind)
    {
        var value = matchValue.Trim().ToLower(CultureInfo.InvariantCulture);
        return matchKind == PromotedMatchKind.Format ? value : value.Replace(" ", string.Empty);
    }

    private static string MatchColumn(string parentType, string matchKind) =>
        (parentType, matchKind) switch
        {
            ("Book", PromotedMatchKind.Format) => "Book_Format",
            ("Book", PromotedMatchKind.Genre) => "Genres",
            ("Book", PromotedMatchKind.Tag) => "Tags",
            ("Manga", PromotedMatchKind.Format) => "Manga_Format",
            ("Manga", PromotedMatchKind.Genre) => "Genres",
            ("Manga", PromotedMatchKind.Tag) => "Tags",
            // У остальных типов нет колонок формата/тегов как у книг — жанр общий.
            (_, PromotedMatchKind.Genre) => "Genres",
            (_, PromotedMatchKind.Tag) => "Tags",
            _ => "Genres",
        };
}
