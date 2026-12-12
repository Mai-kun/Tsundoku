using Microsoft.OpenApi;

namespace MediaTracker.Server.Common.Endpoints;

internal static class OpenApiTokenMetadata
{
    internal static RouteHandlerBuilder DescribeTokenAccess(this RouteHandlerBuilder route, string permission) =>
        route.ProducesProblem(StatusCodes.Status401Unauthorized)
            .ProducesProblem(StatusCodes.Status403Forbidden)
            .AddOpenApiOperationTransformer((operation, context, _) =>
            {
                // An empty requirement represents token-free access permitted by the runtime policy.
                operation.Security =
                [
                    new() { [new OpenApiSecuritySchemeReference("Bearer", context.Document)] = [] },
                    new() { [new OpenApiSecuritySchemeReference("ApiKey", context.Document)] = [] },
                    new(),
                ];
                operation.Description = string.Join(" ", new[]
                {
                    operation.Description,
                    "Network authentication policy determines when a token is required. Public HTTPS ingress always requires a token. Supplied tokens must permit this endpoint.",
                    permission,
                }.OfType<string>());
                return Task.CompletedTask;
            });
}
