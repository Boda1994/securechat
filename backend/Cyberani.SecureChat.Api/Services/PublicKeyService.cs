using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Exceptions;
using Cyberani.SecureChat.Api.Infrastructure;
using Cyberani.SecureChat.Api.Validation;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Services;

public sealed class PublicKeyService(AppDbContext db)
{
    public async Task<PublicKeyResponse> RegisterAsync(
        Guid userId,
        RegisterPublicKeyRequest request,
        CancellationToken cancellationToken)
    {
        var material = request.PublicKey.Trim();
        if (!PublicKeyRules.IsAcceptable(material))
        {
            throw new InvalidRequestException("Public key material must be a base64-encoded public key or a PEM public key, and must not be a private key.");
        }

        if (string.Equals(request.Algorithm.Trim(), "X25519", StringComparison.Ordinal)
            && !PublicKeyRules.IsX25519PublicKey(material))
        {
            throw new InvalidRequestException(
                "An X25519 public key must be 32 bytes and must not be all zeroes.");
        }

        if (!await db.Users.AnyAsync(user => user.Id == userId, cancellationToken))
        {
            throw new UnauthorizedAppException("unauthorized", "The authenticated user no longer exists.");
        }

        if (await db.UserPublicKeys.AnyAsync(key => key.UserId == userId, cancellationToken))
        {
            throw new ConflictException(
                "public_key_already_registered",
                "A public key is already registered for this account. This endpoint does not replace keys. Key rotation must publish a new version and retain the previous public key.");
        }

        var entity = new UserPublicKey
        {
            Id = Guid.CreateVersion7(),
            UserId = userId,
            Version = 1,
            Algorithm = request.Algorithm.Trim(),
            PublicKey = material,
            CreatedAt = DateTime.UtcNow
        };
        db.UserPublicKeys.Add(entity);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (SqliteErrors.IsUniqueViolation(exception))
        {
            throw new ConflictException(
                "public_key_already_registered",
                "A public key is already registered for this account. This endpoint does not replace keys.");
        }

        var username = await db.Users.Where(user => user.Id == userId).Select(user => user.Username).SingleAsync(cancellationToken);
        return Map(entity, username);
    }

    public async Task<IReadOnlyList<PeerResponse>> ListPeersAsync(Guid currentUserId, CancellationToken cancellationToken)
    {
        return await db.Users.AsNoTracking()
            .Where(user => user.Id != currentUserId)
            .OrderBy(user => user.Username)
            .Select(user => new PeerResponse(user.Id, user.Username, user.DisplayName))
            .ToListAsync(cancellationToken);
    }

    public async Task<PublicKeyResponse> GetAsync(Guid userId, CancellationToken cancellationToken)
    {
        var user = await db.Users.AsNoTracking().SingleOrDefaultAsync(candidate => candidate.Id == userId, cancellationToken);
        if (user is null)
        {
            throw new NotFoundException("user_not_found", "User was not found.");
        }

        var key = await db.UserPublicKeys.AsNoTracking()
            .Where(candidate => candidate.UserId == userId)
            .OrderByDescending(candidate => candidate.Version)
            .FirstOrDefaultAsync(cancellationToken);

        if (key is null)
        {
            throw new NotFoundException("public_key_not_found", "This user has not registered a public key.");
        }

        return Map(key, user.Username);
    }

    private static PublicKeyResponse Map(UserPublicKey key, string username)
    {
        return new PublicKeyResponse(
            key.UserId,
            username,
            key.Version,
            key.Algorithm,
            key.PublicKey,
            UtcTime.ToOffset(key.CreatedAt));
    }
}
