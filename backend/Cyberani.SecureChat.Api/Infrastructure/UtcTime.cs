namespace Cyberani.SecureChat.Api.Infrastructure;

internal static class UtcTime
{
    public static DateTimeOffset ToOffset(DateTime value)
    {
        return new DateTimeOffset(DateTime.SpecifyKind(value, DateTimeKind.Utc));
    }
}
