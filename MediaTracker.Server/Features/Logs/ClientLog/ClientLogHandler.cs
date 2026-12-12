using MediaTracker.Server.Domain.Common;
using Microsoft.Extensions.Logging;

namespace MediaTracker.Server.Features.Logs.ClientLog;

/// <summary>Accepts an error report from the browser and files it in the server log.</summary>
public sealed class ClientLogHandler(ILogger<ClientLogHandler> logger) : IClientLogHandler
{
    public Result Handle(ClientLogRequest request)
    {
        var category = request.Message switch
        {
            "framework_error" => "framework",
            "platform_error" => "platform",
            _ => "unspecified",
        };
        logger.LogError("[Frontend Error] {Category}", category);

        return Result.Success();
    }
}
