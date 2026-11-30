using System.ComponentModel.DataAnnotations;
using System.Text.Json;

namespace Cyberani.SecureChat.Api.Dtos;

public sealed class SendMessageRequest
{
    [Required]
    public Guid? RecipientId { get; set; }

    [Range(1, 1000)]
    public int EnvelopeVersion { get; set; }

    [Required]
    [StringLength(64, MinimumLength = 1)]
    [RegularExpression("^[A-Za-z0-9][A-Za-z0-9._+-]{0,63}$")]
    public string Algorithm { get; set; } = string.Empty;

    [Required]
    [StringLength(65536, MinimumLength = 1)]
    [Base64String]
    public string Ciphertext { get; set; } = string.Empty;

    [StringLength(512)]
    [Base64String]
    public string? Nonce { get; set; }

    [StringLength(4096)]
    public string? AssociatedData { get; set; }

    [Range(1, 100000)]
    public int? SenderKeyVersion { get; set; }

    [Range(1, 100000)]
    public int? RecipientKeyVersion { get; set; }

    [StringLength(64, MinimumLength = 1)]
    [RegularExpression("^[A-Za-z0-9._:-]+$")]
    public string? ClientMessageId { get; set; }

    public JsonElement? Extensions { get; set; }
}

public sealed record MessageResponse(
    Guid Id,
    Guid SenderId,
    Guid RecipientId,
    int EnvelopeVersion,
    string Algorithm,
    string Ciphertext,
    string? Nonce,
    string? AssociatedData,
    int? SenderKeyVersion,
    int? RecipientKeyVersion,
    string? ClientMessageId,
    JsonElement? Extensions,
    DateTimeOffset CreatedAt);
