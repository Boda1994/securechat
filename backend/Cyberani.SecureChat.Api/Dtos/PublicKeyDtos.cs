using System.ComponentModel.DataAnnotations;
using Cyberani.SecureChat.Api.Validation;

namespace Cyberani.SecureChat.Api.Dtos;

public sealed class RegisterPublicKeyRequest
{
    [Required]
    [StringLength(64, MinimumLength = 1)]
    [RegularExpression("^[A-Za-z0-9][A-Za-z0-9._+-]{0,63}$")]
    public string Algorithm { get; set; } = string.Empty;

    [Required]
    [StringLength(PublicKeyRules.MaximumCharacters, MinimumLength = PublicKeyRules.MinimumCharacters)]
    [PublicKeyMaterial]
    public string PublicKey { get; set; } = string.Empty;
}

public sealed record PeerResponse(Guid UserId, string Username, string DisplayName);

public sealed record PublicKeyResponse(
    Guid UserId,
    string Username,
    int Version,
    string Algorithm,
    string PublicKey,
    DateTimeOffset CreatedAt);
