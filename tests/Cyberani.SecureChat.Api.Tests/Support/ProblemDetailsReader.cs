using System.Text.Json;

namespace Cyberani.SecureChat.Api.Tests.Support;

internal sealed record ApiProblem(string? Title, string? Code, string Body);

internal static class ProblemDetailsReader
{
    public static async Task<ApiProblem> ReadAsync(HttpResponseMessage response)
    {
        return Read(await response.Content.ReadAsStringAsync());
    }

    public static ApiProblem Read(string body)
    {
        using var document = JsonDocument.Parse(body);
        var root = document.RootElement;
        var code = ReadCode(root);
        var title = root.TryGetProperty("title", out var titleElement) && titleElement.ValueKind == JsonValueKind.String
            ? titleElement.GetString()
            : null;
        return new ApiProblem(title, code, body);
    }

    private static string? ReadCode(JsonElement root)
    {
        if (root.TryGetProperty("code", out var codeElement) && codeElement.ValueKind == JsonValueKind.String)
        {
            return codeElement.GetString();
        }

        if (root.TryGetProperty("extensions", out var extensions)
            && extensions.ValueKind == JsonValueKind.Object
            && extensions.TryGetProperty("code", out var nested)
            && nested.ValueKind == JsonValueKind.String)
        {
            return nested.GetString();
        }

        return null;
    }
}
