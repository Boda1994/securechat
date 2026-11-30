using Microsoft.Extensions.Hosting;

namespace Cyberani.SecureChat.Api.Configuration;

public static class DemoUserOptionsValidator
{
    private static readonly HashSet<string> BlockedPasswords = new(StringComparer.OrdinalIgnoreCase)
    {
        "password",
        "password123",
        "changeme",
        "letmein",
        "welcome",
        "alice",
        "bob"
    };

    public static void Validate(DemoUserOptions options, IHostEnvironment environment)
    {
        if (environment.IsEnvironment("Testing") || !options.Seed)
        {
            return;
        }

        ValidatePassword("DemoUsers:AlicePassword", options.AlicePassword);
        ValidatePassword("DemoUsers:BobPassword", options.BobPassword);

        if (string.Equals(options.AlicePassword, options.BobPassword, StringComparison.Ordinal))
        {
            throw new InvalidOperationException("Demo users must not share the same password.");
        }
    }

    private static void ValidatePassword(string name, string? password)
    {
        if (string.IsNullOrWhiteSpace(password) || password.Length is < 12 or > 128 || BlockedPasswords.Contains(password))
        {
            throw new InvalidOperationException(
                $"{name} must be supplied externally, be 12 to 128 characters, and must not be a common password. Do not hardcode it.");
        }
    }
}
