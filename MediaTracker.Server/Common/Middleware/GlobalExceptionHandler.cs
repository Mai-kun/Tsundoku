using MediaTracker.Server.Infrastructure.ExternalApis;
using MediaTracker.Server.Infrastructure.Jobs;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Mvc;

using System.Text.Json;
using MediaTracker.Server.Common.Json;
using MediaTracker.Server.Infrastructure.ExternalApis.Common;

namespace MediaTracker.Server.Common.Middleware;

public sealed class GlobalExceptionHandler(ILogger<GlobalExceptionHandler> logger) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(
        HttpContext httpContext,
        Exception exception,
        CancellationToken cancellationToken)
    {
        var route = (httpContext.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText;
        if (exception is JobQueueFullException)
        {
            await WriteProblemAsync(httpContext, cancellationToken, StatusCodes.Status429TooManyRequests,
                "Background queue is full or stopping.");
            return true;
        }

        if (exception is SourceUnavailableException sourceUnavailable)
        {
            logger.LogWarning(
                "External metadata source '{Source}' is unavailable on {Route}",
                sourceUnavailable.SourceId,
                route);

            await WriteProblemAsync(
                httpContext,
                cancellationToken,
                StatusCodes.Status502BadGateway,
                "External metadata source is unavailable.");

            return true;
        }

        logger.LogError(
            "Unhandled {ErrorType} on {Route}",
            exception.GetType().Name,
            route);

        await WriteProblemAsync(
            httpContext,
            cancellationToken,
            StatusCodes.Status500InternalServerError,
            "An unexpected error occurred.");

        return true;
    }

    private static async ValueTask WriteProblemAsync(
        HttpContext httpContext,
        CancellationToken cancellationToken,
        int status,
        string title)
    {
        httpContext.Response.StatusCode = status;
        httpContext.Response.ContentType = "application/problem+json";

        await httpContext.Response.WriteAsync(
            JsonSerializer.Serialize(
                new ProblemDetails
                {
                    Title = title,
                    Status = status,
                    Instance = (httpContext.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText,
                },
                AppJsonSerializerContext.Default.ProblemDetails),
            cancellationToken);
    }
}
