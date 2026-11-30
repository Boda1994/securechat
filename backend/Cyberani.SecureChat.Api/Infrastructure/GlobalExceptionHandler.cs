using System.Text.Json;
using Cyberani.SecureChat.Api.Exceptions;
using Microsoft.AspNetCore.Diagnostics;

namespace Cyberani.SecureChat.Api.Infrastructure;

public sealed class GlobalExceptionHandler(ILogger<GlobalExceptionHandler> logger) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(
        HttpContext httpContext,
        Exception exception,
        CancellationToken cancellationToken)
    {
        if (exception is OperationCanceledException && httpContext.RequestAborted.IsCancellationRequested)
        {
            return true;
        }

        if (httpContext.Response.HasStarted)
        {
            return true;
        }

        var (statusCode, errorCode, title) = Map(exception);
        if (statusCode >= StatusCodes.Status500InternalServerError)
        {
            logger.LogError(exception, "Unhandled exception. Trace identifier: {TraceId}", httpContext.TraceIdentifier);
        }
        else
        {
            logger.LogWarning(
                "Request failed with {ErrorCode}. Trace identifier: {TraceId}",
                errorCode,
                httpContext.TraceIdentifier);
        }

        await ProblemResponses.WriteAsync(httpContext, statusCode, errorCode, title);
        return true;
    }

    private static (int StatusCode, string ErrorCode, string Title) Map(Exception exception) => exception switch
    {
        AppException app => (app.StatusCode, app.ErrorCode, app.Message),
        BadHttpRequestException bad => (bad.StatusCode, "invalid_request", "The request is invalid."),
        JsonException => (StatusCodes.Status400BadRequest, "invalid_request", "The request body is not valid JSON."),
        _ => (StatusCodes.Status500InternalServerError, "internal_error", "An unexpected error occurred.")
    };
}
