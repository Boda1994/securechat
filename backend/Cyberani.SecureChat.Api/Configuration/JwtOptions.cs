namespace Cyberani.SecureChat.Api.Configuration;

public sealed class JwtOptions
{
    public const string SectionName = "Jwt";

    public string Issuer { get; set; } = "cyberani-securechat";

    public string Audience { get; set; } = "cyberani-securechat-mobile";

    public string? SigningKey { get; set; }

    public int ExpirationMinutes { get; set; } = 60;
}
