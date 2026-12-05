using System.Text.RegularExpressions;
using Microsoft.Extensions.Hosting;

namespace Cyberani.SecureChat.Api.Configuration;

public static class DemoUserOptionsValidator
{
    private static readonly Regex UsernamePattern = new("^[A-Za-z0-9._-]+$", RegexOptions.CultureInvariant);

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

        if (options.Users.Count > 0)
        {
            ValidateUserList(options.Users);
            return;
        }

        ValidatePassword("DemoUsers:AlicePassword", options.AlicePassword);
        ValidatePassword("DemoUsers:BobPassword", options.BobPassword);

        if (string.Equals(options.AlicePassword, options.BobPassword, StringComparison.Ordinal))
        {
            throw new InvalidOperationException("Demo users must not share the same password.");
        }
    }

    private static void ValidateUserList(IReadOnlyList<DemoSeedUser> users)
    {
        var usernames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var passwords = new HashSet<string>(StringComparer.Ordinal);
        foreach (var user in users)
        {
            if (string.IsNullOrWhiteSpace(user.Username)
                || user.Username.Length > 32
                || !UsernamePattern.IsMatch(user.Username))
            {
                throw new InvalidOperationException(
                    "Each DemoUsers:Users username must be 1 to 32 characters and use only letters, digits, dots, underscores, or hyphens.");
            }

            if (string.IsNullOrWhiteSpace(user.DisplayName) || user.DisplayName.Trim().Length > 64)
            {
                throw new InvalidOperationException("Each DemoUsers:Users display name must be 1 to 64 characters.");
            }

            if (!usernames.Add(user.Username))
            {
                throw new InvalidOperationException("Demo user usernames must be unique.");
            }

            ValidatePassword($"DemoUsers:Users:{user.Username}", user.Password);
            if (!passwords.Add(user.Password!))
            {
                throw new InvalidOperationException("Demo users must not share the same password.");
            }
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
