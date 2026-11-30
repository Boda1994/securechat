namespace Cyberani.SecureChat.Api.Entities;

public sealed class EncryptedMessage
{
    public Guid Id { get; set; }

    public Guid SenderId { get; set; }

    public User? Sender { get; set; }

    public Guid RecipientId { get; set; }

    public User? Recipient { get; set; }

    public int EnvelopeVersion { get; set; }

    /// <summary>
    /// Client-declared protocol identifier. The server stores it and does not interpret it.
    /// </summary>
    public string Algorithm { get; set; } = string.Empty;

    /// <summary>
    /// Opaque ciphertext produced by the mobile client. The server never decrypts this value.
    /// </summary>
    public string Ciphertext { get; set; } = string.Empty;

    public string? Nonce { get; set; }

    public string? AssociatedData { get; set; }

    public int? SenderKeyVersion { get; set; }

    public int? RecipientKeyVersion { get; set; }

    public string? ClientMessageId { get; set; }

    public string? ExtensionsJson { get; set; }

    public DateTime CreatedAt { get; set; }
}
