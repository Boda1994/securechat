namespace Cyberani.SecureChat.Api.Infrastructure;

internal static class ProblemResponses
{
    public static Task WriteAsync(HttpContext httpContext, int statusCode, string code, string title)
    {
        return Results.Problem(
            title: title,
            statusCode: statusCode,
            type: TypeFor(statusCode),
            extensions: new Dictionary<string, object?>
            {
                ["code"] = code
            }).ExecuteAsync(httpContext);
    }

    private static string TypeFor(int statusCode) => statusCode switch
    {
        StatusCodes.Status400BadRequest => "https://tools.ietf.org/html/rfc9110#section-15.5.1",
        StatusCodes.Status401Unauthorized => "https://tools.ietf.org/html/rfc9110#section-15.5.2",
        StatusCodes.Status403Forbidden => "https://tools.ietf.org/html/rfc9110#section-15.5.4",
        StatusCodes.Status404NotFound => "https://tools.ietf.org/html/rfc9110#section-15.5.5",
        StatusCodes.Status409Conflict => "https://tools.ietf.org/html/rfc9110#section-15.5.10",
        StatusCodes.Status429TooManyRequests => "https://tools.ietf.org/html/rfc6585#section-4",
        _ => "https://tools.ietf.org/html/rfc9110#section-15.6.1"
    };
}
