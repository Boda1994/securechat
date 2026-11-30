using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Infrastructure;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Security;

public sealed class TokenRevocationService(AppDbContext db, ILogger<TokenRevocationService> logger)
{
    public Task<bool> IsRevokedAsync(string jti, CancellationToken cancellationToken)
    {
        return db.RevokedTokens.AsNoTracking()
            .AnyAsync(token => token.Jti == jti, cancellationToken);
    }

    public async Task RevokeAsync(string jti, Guid userId, DateTimeOffset expiresAt, CancellationToken cancellationToken)
    {
        var now = DateTime.UtcNow;
        var retentionCutoff = now - JwtTokenService.ClockSkew;
        await db.RevokedTokens.Where(token => token.ExpiresAt <= retentionCutoff).ExecuteDeleteAsync(cancellationToken);

        if (await db.RevokedTokens.AnyAsync(token => token.Jti == jti, cancellationToken))
        {
            return;
        }

        db.RevokedTokens.Add(new RevokedToken
        {
            Jti = jti,
            UserId = userId,
            ExpiresAt = expiresAt.UtcDateTime,
            RevokedAt = now
        });

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (SqliteErrors.IsUniqueViolation(exception))
        {
            return;
        }

        logger.LogInformation("Revoked the current access token for user {UserId}.", userId);
    }
}
