namespace Cyberani.SecureChat.Api.Configuration;

public sealed class LoginRateLimitOptions
{
    public const string SectionName = "LoginRateLimit";

    public const string PolicyName = "login";

    public static readonly TimeSpan Window = TimeSpan.FromMinutes(1);

    public int PermitLimit { get; set; } = 10;
}

public static class LoginRateLimitOptionsValidator
{
    public static void Validate(LoginRateLimitOptions options)
    {
        if (options.PermitLimit is < 1 or > 1000)
        {
            throw new InvalidOperationException("LoginRateLimit:PermitLimit must be between 1 and 1000.");
        }
    }
}
