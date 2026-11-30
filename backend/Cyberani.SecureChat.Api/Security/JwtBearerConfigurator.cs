using System.IdentityModel.Tokens.Jwt;
using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Infrastructure;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Options;

namespace Cyberani.SecureChat.Api.Security;

internal static class JwtBearerConfigurator
{
    public static void Configure(JwtBearerOptions options, IOptions<JwtOptions> jwtOptions)
    {
        options.MapInboundClaims = false;
        options.IncludeErrorDetails = false;
        options.TokenValidationParameters = JwtTokenService.CreateValidationParameters(jwtOptions.Value);
        options.Events = new JwtBearerEvents
        {
            OnTokenValidated = OnTokenValidated,
            OnChallenge = OnChallenge,
            OnForbidden = OnForbidden
        };
    }

    private static async Task OnTokenValidated(TokenValidatedContext context)
    {
        var jti = context.Principal?.FindFirst(JwtRegisteredClaimNames.Jti)?.Value;
        if (string.IsNullOrEmpty(jti))
        {
            context.Fail("The access token is missing a token identifier.");
            return;
        }

        var revocation = context.HttpContext.RequestServices.GetRequiredService<TokenRevocationService>();
        if (await revocation.IsRevokedAsync(jti, context.HttpContext.RequestAborted))
        {
            context.Fail("The access token has been revoked.");
        }
    }

    private static Task OnChallenge(JwtBearerChallengeContext context)
    {
        context.HandleResponse();
        if (context.Response.HasStarted)
        {
            return Task.CompletedTask;
        }

        context.Response.Headers.WWWAuthenticate = "Bearer";
        return ProblemResponses.WriteAsync(
            context.HttpContext,
            StatusCodes.Status401Unauthorized,
            "unauthorized",
            "Authentication is required.");
    }

    private static Task OnForbidden(ForbiddenContext context)
    {
        if (context.Response.HasStarted)
        {
            return Task.CompletedTask;
        }

        return ProblemResponses.WriteAsync(
            context.HttpContext,
            StatusCodes.Status403Forbidden,
            "forbidden",
            "You do not have access to this resource.");
    }
}
