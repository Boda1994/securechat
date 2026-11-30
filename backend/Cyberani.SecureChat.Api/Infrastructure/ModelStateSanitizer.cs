using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.ModelBinding;

namespace Cyberani.SecureChat.Api.Infrastructure;

internal static class ModelStateSanitizer
{
    public static IActionResult CreateValidationResult(ActionContext context)
    {
        var modelState = new ModelStateDictionary();
        foreach (var entry in context.ModelState)
        {
            if (entry.Value is null)
            {
                continue;
            }

            foreach (var error in entry.Value.Errors)
            {
                modelState.AddModelError(entry.Key, Sanitize(entry.Key, error));
            }
        }

        var errors = modelState
            .Where(entry => entry.Value is { Errors.Count: > 0 })
            .ToDictionary(
                entry => entry.Key,
                entry => entry.Value!.Errors.Select(error => Sanitize(entry.Key, error)).ToArray());

        return new BadRequestObjectResult(new
        {
            type = "https://tools.ietf.org/html/rfc9110#section-15.5.1",
            title = "The request is invalid.",
            status = StatusCodes.Status400BadRequest,
            code = "invalid_request",
            errors
        })
        {
            ContentTypes = { "application/problem+json" }
        };
    }

    private static string Sanitize(string key, ModelError error)
    {
        if (string.IsNullOrEmpty(key) || key == "$")
        {
            return "The request body could not be read.";
        }

        var message = error.ErrorMessage;
        if (string.IsNullOrWhiteSpace(message)
            || message.Length > 240
            || message.Contains("Path:", StringComparison.Ordinal)
            || message.Contains("BytePositionInLine", StringComparison.Ordinal)
            || message.Contains("LineNumber", StringComparison.Ordinal))
        {
            return "The value is invalid.";
        }

        return message;
    }
}
