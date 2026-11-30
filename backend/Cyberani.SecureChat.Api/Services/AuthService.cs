using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Exceptions;
using Cyberani.SecureChat.Api.Security;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Services;

public sealed class AuthService(
    AppDbContext db,
    IPasswordHasher<User> passwordHasher,
    JwtTokenService tokenService,
    ILogger<AuthService> logger)
{
    private static readonly string DummyPasswordHash = new PasswordHasher<User>().HashPassword(
        new User(),
        Guid.NewGuid().ToString("N"));

    public async Task<LoginResponse> LoginAsync(LoginRequest request, CancellationToken cancellationToken)
    {
        var username = request.Username.Trim().ToLowerInvariant();
        var user = await db.Users.SingleOrDefaultAsync(candidate => candidate.Username == username, cancellationToken);
        if (user is null)
        {
            passwordHasher.VerifyHashedPassword(new User(), DummyPasswordHash, request.Password);
            logger.LogWarning("Authentication failed.");
            throw new UnauthorizedAppException("invalid_credentials", "Invalid username or password.");
        }

        var verification = passwordHasher.VerifyHashedPassword(user, user.PasswordHash, request.Password);
        if (verification == PasswordVerificationResult.Failed)
        {
            logger.LogWarning("Authentication failed.");
            throw new UnauthorizedAppException("invalid_credentials", "Invalid username or password.");
        }

        if (verification == PasswordVerificationResult.SuccessRehashNeeded)
        {
            user.PasswordHash = passwordHasher.HashPassword(user, request.Password);
            await db.SaveChangesAsync(cancellationToken);
        }

        var issued = tokenService.Create(user);
        logger.LogInformation("Authentication succeeded for user {UserId}.", user.Id);
        return new LoginResponse(
            issued.AccessToken,
            "Bearer",
            issued.ExpiresAt,
            user.Id,
            user.Username,
            user.DisplayName);
    }
}
