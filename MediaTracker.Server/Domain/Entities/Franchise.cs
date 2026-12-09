namespace MediaTracker.Server.Domain.Entities;

public class Franchise
{
    public Guid Id { get; set; }

    public required string Name { get; set; }

    public string? Description { get; set; }

    public string? CoverUrl { get; set; }

    public string MediaType { get; set; } = "";

    public bool IsUserConfirmed { get; set; }

    public string? CustomTitle { get; set; }

    public Guid? PrimaryCoverMediaId { get; set; }

    public string? CustomCoverUrl { get; set; }

    public double? UserRatingOverride { get; set; }

    public DateTime? UpdatedAt { get; set; }

    public List<MediaItem> Items { get; set; } = new();
}
