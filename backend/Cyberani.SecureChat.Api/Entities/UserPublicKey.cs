namespace Cyberani.SecureChat.Api.Entities;

public sealed class UserPublicKey
{
    public Guid Id { get; set; }

    public Guid UserId { get; set; }

    public User? User { get; set; }

    public int Version { get; set; }

    public string Algorithm { get; set; } = string.Empty;

    /// <summary>
    /// Public key material only. Private keys are rejected and are not stored.
    /// </summary>
    public string PublicKey { get; set; } = string.Empty;

    public DateTime CreatedAt { get; set; }
}
