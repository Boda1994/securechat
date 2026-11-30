using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Security;
using Cyberani.SecureChat.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace Cyberani.SecureChat.Api.Controllers;

[ApiController]
[Route("auth")]
public sealed class AuthController(AuthService authService, TokenRevocationService revocationService) : ControllerBase
{
    [AllowAnonymous]
    [EnableRateLimiting(LoginRateLimitOptions.PolicyName)]
    [HttpPost("login")]
    [ProducesResponseType<LoginResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status429TooManyRequests)]
    public async Task<ActionResult<LoginResponse>> Login([FromBody] LoginRequest request, CancellationToken cancellationToken)
    {
        var response = await authService.LoginAsync(request, cancellationToken);
        return Ok(response);
    }

    [HttpPost("logout")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    public async Task<IActionResult> Logout(CancellationToken cancellationToken)
    {
        await revocationService.RevokeAsync(
            User.GetTokenId(),
            User.GetUserId(),
            User.GetTokenExpiresAt(),
            cancellationToken);
        return NoContent();
    }
}
