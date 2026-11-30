namespace Cyberani.SecureChat.Api.Configuration;

public static class JwtOptionsValidator
{
    public static void Validate(JwtOptions options)
    {
        if (string.IsNullOrWhiteSpace(options.Issuer))
        {
            throw new InvalidOperationException("Jwt:Issuer is required.");
        }

        if (string.IsNullOrWhiteSpace(options.Audience))
        {
            throw new InvalidOperationException("Jwt:Audience is required.");
        }

        if (options.ExpirationMinutes is < 5 or > 240)
        {
            throw new InvalidOperationException("Jwt:ExpirationMinutes must be between 5 and 240.");
        }

        if (string.IsNullOrWhiteSpace(options.SigningKey) || options.SigningKey.Length < 32)
        {
            throw new InvalidOperationException(
                "Jwt:SigningKey must be provided through user secrets or the Jwt__SigningKey environment variable and must be at least 32 characters. Do not commit it.");
        }

        if (options.SigningKey.Contains("CHANGE_ME", StringComparison.OrdinalIgnoreCase)
            || options.SigningKey.Contains("placeholder", StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidOperationException("Jwt:SigningKey is still a placeholder. Generate a random value.");
        }
    }
}
