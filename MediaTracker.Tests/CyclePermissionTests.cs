using MediaTracker.Server.Domain.Entities;
using MediaTracker.Server.Infrastructure.Security;
using Xunit;

namespace MediaTracker.Tests;

public sealed class CyclePermissionTests
{
    [Fact]
    public void RemovalRequiresDeletionAndWriteAndReadingTheRestoredHistory()
    {
        var token = new ApiToken { Name = "Fixture", TokenPrefix = "", TokenHash = "", CanDelete = false };
        var start = $"/api/media/{Guid.NewGuid()}/cycles";
        var historical = $"{start}/{Guid.NewGuid()}";
        var remove = $"{historical}/REMOVE/";
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "POST", remove, out _));
        Assert.True(ApiEndpointScopes.IsTokenAllowed(token, "POST", start, out _));
        Assert.True(ApiEndpointScopes.IsTokenAllowed(token, "PATCH", historical, out _));
        token.CanDelete = true;
        Assert.True(ApiEndpointScopes.IsTokenAllowed(token, "POST", remove, out _));
        token.CanWrite = false;
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "POST", remove, out _));
        token.CanWrite = true;
        token.CanRead = false;
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "POST", start, out _));
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "PATCH", historical, out _));
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "POST", remove, out _));
        Assert.False(ApiEndpointScopes.IsTokenAllowed(token, "POST", "/api/goals/preview", out _));
    }
}
