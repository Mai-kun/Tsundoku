using System.Text.Json;
using FluentAssertions;
using MediaTracker.Server.Common.Utilities;
using Microsoft.AspNetCore.OpenApi;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Microsoft.OpenApi;
using Xunit;

namespace MediaTracker.Tests;

/// <summary>
/// Контракт OpenAPI-спецификации: документ строится из тех же регистраций эндпоинтов, что и
/// рабочий сервер (единый MapAllEndpoints в Program.cs), поэтому тест ловит появление новой
/// группы API без описания в схеме и потерю описания авторизации по токену.
/// </summary>
public class OpenApiDocumentTests : IClassFixture<CustomWebApplicationFactory>
{
    private readonly CustomWebApplicationFactory _factory;

    public OpenApiDocumentTests(CustomWebApplicationFactory factory)
    {
        _factory = factory;
    }

    [Fact]
    public async Task Document_contains_all_API_endpoint_groups()
    {
        var document = await GetDocumentAsync();

        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/media"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/external"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/lists"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/settings"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/jobs"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/logs"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/goals"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/system"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/history"));
        // Сезоны и календарь вложены в группы: /api/seasons, /api/media/calendar*.
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/seasons"));
        document.Paths.Keys.Should().Contain(p => p.StartsWith("/api/media/calendar"));
    }

    [Fact]
    public async Task Document_describes_token_authorization_from_middleware()
    {
        var document = await GetDocumentAsync();

        // Ровно те способы передачи токена, что понимает ApiKeyAuthMiddleware:
        // Authorization: Bearer <token> или заголовок X-Api-Key.
        var schemes = document.Components!.SecuritySchemes!;
        schemes.Should().ContainKey("Bearer");
        schemes.Should().ContainKey("ApiKey");
        schemes["Bearer"].Type.Should().Be(SecuritySchemeType.Http);
        schemes["Bearer"].Scheme.Should().Be("bearer");
        schemes["ApiKey"].Type.Should().Be(SecuritySchemeType.ApiKey);
        schemes["ApiKey"].Name.Should().Be("X-Api-Key");
        schemes["ApiKey"].In.Should().Be(ParameterLocation.Header);
    }

    [Fact]
    public async Task Document_contains_sourcegen_DTO_schemas_and_serializes_to_valid_json()
    {
        var document = await GetDocumentAsync();

        // Схемы DTO идут из source-gen метаданных AppJsonSerializerContext — без рефлексии.
        document.Components!.Schemas!.Should().NotBeEmpty();
        document.Components.Schemas.Should().ContainKey("CreateMediaRequest");

        using var parsed = Serialize(document);
        parsed.RootElement.TryGetProperty("openapi", out var version).Should().BeTrue();
        version.GetString().Should().StartWith("3.").And.NotBeNullOrEmpty();
        document.Info.Version.Should().Be(AppVersion.Current);
    }

    [Theory]
    [InlineData("/api/media/import/preview", "post", "200", "ImportPreviewResponseDto")]
    [InlineData("/api/media/import/commit", "post", "200", "ImportResultDto")]
    [InlineData("/api/media/import/file", "post", "200", "ImportResultDto")]
    [InlineData("/api/system/updates/progress", "get", "200", "UpdateInstallProgressDto")]
    [InlineData("/api/system/updates/apply", "post", "202", null)]
    public async Task Import_and_update_operations_document_method_response_and_token_policy(
        string path, string method, string status, string? responseSchema)
    {
        using var parsed = Serialize(await GetDocumentAsync());
        var operation = parsed.RootElement.GetProperty("paths").GetProperty(path).GetProperty(method);
        var responses = operation.GetProperty("responses");
        var success = responses.GetProperty(status);
        if (responseSchema is null)
        {
            success.TryGetProperty("content", out _).Should().BeFalse();
            responses.TryGetProperty("200", out _).Should().BeFalse();
            operation.GetProperty("description").GetString().Should().Contain("unrestricted administrator token");
        }
        else
        {
            AssertSchema(success, "application/json", responseSchema);
        }

        if (path.StartsWith("/api/media/import/", StringComparison.Ordinal))
        {
            AssertSchema(responses.GetProperty("400"), "application/json", "ApiErrorDetail");
            responses.TryGetProperty("429", out _).Should().BeTrue();
        }

        AssertSchema(responses.GetProperty("401"), "application/problem+json", "ProblemDetails");
        AssertSchema(responses.GetProperty("403"), "application/problem+json", "ProblemDetails");
        var alternatives = operation.GetProperty("security").EnumerateArray()
            .Select(requirement => requirement.EnumerateObject().Select(scheme => scheme.Name).ToArray())
            .ToArray();
        alternatives.Should().HaveCount(3);
        alternatives.Should().Contain(alternative => alternative.Length == 0);
        alternatives.Should().Contain(alternative => alternative.Length == 1 && alternative[0] == "Bearer");
        alternatives.Should().Contain(alternative => alternative.Length == 1 && alternative[0] == "ApiKey");
        operation.GetProperty("description").GetString().Should().Contain("Network authentication policy");
    }

    [Theory]
    [InlineData("ImportPreviewResponseDto", "items", "provider", "totalCount", "newCount", "existingCount")]
    [InlineData("ImportResultDto", "items", "totalFound", "importedCount", "skippedDuplicates", "mergedCount")]
    [InlineData("UpdateInstallProgressDto", "stage", "bytesReceived", "totalBytes", "percent", "errorMessage")]
    public async Task Import_and_update_response_schemas_expose_the_public_fields(string schema, params string[] fields)
    {
        using var parsed = Serialize(await GetDocumentAsync());
        var properties = parsed.RootElement.GetProperty("components").GetProperty("schemas")
            .GetProperty(schema).GetProperty("properties");
        properties.EnumerateObject().Select(property => property.Name).Should().Contain(fields);
    }

    private static void AssertSchema(JsonElement response, string contentType, string schema)
    {
        var reference = response.GetProperty("content").GetProperty(contentType)
            .GetProperty("schema").GetProperty("$ref");
        reference.GetString().Should().Be($"#/components/schemas/{schema}");
    }

    private JsonDocument Serialize(OpenApiDocument document)
    {
        var specVersion = _factory.Services.GetRequiredService<IOptions<OpenApiOptions>>().Value.OpenApiVersion;
        using var textWriter = new StringWriter();
        document.SerializeAs(specVersion, new OpenApiJsonWriter(textWriter));
        return JsonDocument.Parse(textWriter.ToString());
    }

    private async Task<OpenApiDocument> GetDocumentAsync()
    {
        // AddOpenApi регистрирует IOpenApiDocumentProvider keyed-сервисом с ключом = имени документа.
        var provider = _factory.Services.GetRequiredKeyedService<IOpenApiDocumentProvider>("v1");
        return await provider.GetOpenApiDocumentAsync(CancellationToken.None);
    }
}
