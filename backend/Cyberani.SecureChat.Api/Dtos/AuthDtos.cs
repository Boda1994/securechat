using System.ComponentModel.DataAnnotations;

namespace Cyberani.SecureChat.Api.Dtos;

public sealed class LoginRequest
{
    [Required]
    [StringLength(32, MinimumLength = 1)]
    [RegularExpression("^[A-Za-z0-9._-]+$")]
    public string Username { get; set; } = string.Empty;

    [Required]
    [StringLength(128, MinimumLength = 1)]
    public string Password { get; set; } = string.Empty;
}

public sealed record LoginResponse(
    string AccessToken,
    string TokenType,
    DateTimeOffset ExpiresAt,
    Guid UserId,
    string Username,
    string DisplayName);
