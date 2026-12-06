namespace Cyberani.SecureChat.Api.Validation;

public static class PublicKeyRules
{
    public const int MinimumCharacters = 32;

    public const int MaximumCharacters = 8192;

    private static readonly string[] PrivateMarkers =
    [
        "PRIVATE KEY",
        "BEGIN OPENSSH PRIVATE",
        "BEGIN ENCRYPTED PRIVATE"
    ];

    public static bool IsAcceptable(string? material)
    {
        if (string.IsNullOrWhiteSpace(material))
        {
            return false;
        }

        var trimmed = material.Trim();
        if (trimmed.Length is < MinimumCharacters or > MaximumCharacters || ContainsPrivateMarker(trimmed))
        {
            return false;
        }

        if (trimmed.Contains("BEGIN PUBLIC KEY", StringComparison.Ordinal)
            || trimmed.Contains("BEGIN RSA PUBLIC KEY", StringComparison.Ordinal))
        {
            return true;
        }

        return IsRawBase64(trimmed);
    }

    public static bool IsX25519PublicKey(string material)
    {
        try
        {
            var decoded = Convert.FromBase64String(material);
            return decoded.Length == 32 && decoded.Any(value => value != 0);
        }
        catch (FormatException)
        {
            return false;
        }
    }

    public static bool ContainsPrivateMarker(string value)
    {
        foreach (var marker in PrivateMarkers)
        {
            if (value.Contains(marker, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsRawBase64(string value)
    {
        if (value.Contains('\n') || value.Contains('\r') || value.Contains(' '))
        {
            return false;
        }

        try
        {
            var decodedLength = Convert.FromBase64String(value).Length;
            return decodedLength is >= 16 and <= 4096;
        }
        catch (FormatException)
        {
            return false;
        }
    }
}
