using MediaTracker.Server.Common.Http;
using MediaTracker.Server.Features.Franchises;
using Microsoft.AspNetCore.Mvc;

namespace MediaTracker.Server.Common.Endpoints;

public static class FranchiseEndpoints
{
    public static void MapFranchiseEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/franchises").WithTags("Franchises");

        group.MapGet("/{id:guid}/details", (
            Guid id, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.DetailsAsync(id, ct).ToOk());

        group.MapPost("/", async (
            CreateFranchiseRequest request, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
        {
            var result = (await service.CreateAsync(request, ct)).Map(id => new FranchiseIdDto(id));
            return result.ToCreated($"/api/franchises/{result.Value?.Id}/details");
        });

        group.MapPut("/{id:guid}", (
            Guid id, UpdateFranchiseRequest request, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.UpdateAsync(id, request, ct).ToNoContent());

        group.MapDelete("/{id:guid}", (
            Guid id, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.UngroupAsync(id, ct).ToNoContent());

        group.MapGet("/suggestions", async (
            [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            TypedResults.Ok(await service.GetSuggestionsAsync(ct)));

        group.MapPost("/suggestions/{id:guid}/accept", async (
            Guid id, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            (await service.AcceptAsync(id, ct)).Map(franchiseId => new FranchiseIdDto(franchiseId)).ToOk());

        group.MapPost("/suggestions/{id:guid}/dismiss", (
            Guid id, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.DismissAsync(id, ct).ToNoContent());

        group.MapPost("/{id:guid}/recommendations/{itemId:guid}/blacklist", (
            Guid id, Guid itemId, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.SetBlacklistAsync(id, itemId, blocked: true, ct).ToNoContent());

        group.MapDelete("/{id:guid}/recommendations/{itemId:guid}/blacklist", (
            Guid id, Guid itemId, [FromServices] FranchiseGroupingService service, CancellationToken ct) =>
            service.SetBlacklistAsync(id, itemId, blocked: false, ct).ToNoContent());
    }
}
