using System.Globalization;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using Cyberani.SecureChat.Api.Exceptions;

namespace Cyberani.SecureChat.Api.Security;

public static class ClaimsPrincipalExtensions
{
    public static Guid GetUserId(this ClaimsPrincipal principal)
    {
        var value = principal.FindFirst(JwtRegisteredClaimNames.Sub)?.Value
            ?? principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;

        if (!Guid.TryParse(value, out var userId))
        {
            throw new UnauthorizedAppException("unauthorized", "Authentication is required.");
        }

        return userId;
    }

    public static string GetTokenId(this ClaimsPrincipal principal)
    {
        var jti = principal.FindFirst(JwtRegisteredClaimNames.Jti)?.Value;
        if (string.IsNullOrWhiteSpace(jti))
        {
            throw new UnauthorizedAppException("unauthorized", "Authentication is required.");
        }

        return jti;
    }

    public static DateTimeOffset GetTokenExpiresAt(this ClaimsPrincipal principal)
    {
        var value = principal.FindFirst("token_exp")?.Value
            ?? principal.FindFirst(JwtRegisteredClaimNames.Exp)?.Value;

        if (!long.TryParse(value, NumberStyles.Integer, CultureInfo.InvariantCulture, out var seconds))
        {
            throw new UnauthorizedAppException("unauthorized", "Authentication is required.");
        }

        return DateTimeOffset.FromUnixTimeSeconds(seconds);
    }
}
