using System.Text.Json;

namespace Cyberani.SecureChat.Api.Tests.Support;

internal static class ApiJson
{
    public static readonly JsonSerializerOptions Options = new(JsonSerializerDefaults.Web);
}
