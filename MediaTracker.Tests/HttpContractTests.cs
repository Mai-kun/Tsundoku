using System.Text.Json;
using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Domain.Common;
using MediaTracker.Server.Infrastructure.ExternalApis.Providers.MangaUpdates;
using Microsoft.AspNetCore.Http.HttpResults;
using Xunit;

namespace MediaTracker.Tests;

public class HttpContractTests
{
    [Fact]
    public void MissingResourcePreservesProblemTitleDetailAndCode()
    {
        var failure = Result.Failure(Error.NotFound("Missing title"));
        var result = Assert.IsType<ProblemHttpResult>(failure.ToHttpResult());

        Assert.Equal(404, result.StatusCode);
        Assert.Equal("Resource not found.", result.ProblemDetails.Title);
        Assert.Equal("Missing title", result.ProblemDetails.Detail);
        Assert.Equal("not_found", result.ProblemDetails.Extensions["code"]);
    }

    [Fact]
    public void GeneratedMetadataPreservesSearchAndScopePayloads()
    {
        var context = AppJsonSerializerContext.Default;
        var search = new MuSearchRequest("sample", "title", 10);
        var payload = JsonSerializer.SerializeToElement(search, context.MuSearchRequest);

        Assert.Equal("sample", payload.GetProperty("search").GetString());
        Assert.Equal("title", payload.GetProperty("stype").GetString());
        Assert.Equal(10, payload.GetProperty("perpage").GetInt32());
        Assert.Equal("""["read","write"]""",
            JsonSerializer.Serialize(["read", "write"], context.IReadOnlyListString));
    }
}
