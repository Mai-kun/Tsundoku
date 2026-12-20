using MediaTracker.Server.Domain.Entities;

namespace MediaTracker.Server.Infrastructure.Persistence;

public sealed partial class AppDbContext
{
    public async Task<int> UpdateGoalAsync(Goal goal, CancellationToken ct = default)
    {
        var conn = await OpenConnectionAsync(ct);
        using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            UPDATE Goals
            SET Title = @title, Description = @description, Icon = @icon, Year = @year,
                TargetCount = @target, Category = @category, SmartQueryJson = @query
            WHERE Id = @id;
            """;
        cmd.Parameters.AddWithValue("@id", goal.Id.ToString().ToUpperInvariant());
        cmd.Parameters.AddWithValue("@title", goal.Title);
        cmd.Parameters.AddWithValue("@description", (object?)goal.Description ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@icon", (object?)goal.Icon ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@year", goal.Year);
        cmd.Parameters.AddWithValue("@target", goal.TargetCount);
        cmd.Parameters.AddWithValue("@category", (object?)goal.Category ?? DBNull.Value);
        cmd.Parameters.AddWithValue("@query", (object?)goal.SmartQueryJson ?? DBNull.Value);
        return await cmd.ExecuteNonQueryAsync(ct);
    }
}
