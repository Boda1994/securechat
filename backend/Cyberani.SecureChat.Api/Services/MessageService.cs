using System.Text.Json;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Exceptions;
using Cyberani.SecureChat.Api.Infrastructure;
using Cyberani.SecureChat.Api.Validation;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Services;

public sealed record SendMessageResult(MessageResponse Message, bool Created);

public sealed class MessageService(AppDbContext db)
{
    public async Task<SendMessageResult> SendAsync(
        Guid senderId,
        SendMessageRequest request,
        CancellationToken cancellationToken)
    {
        if (request.RecipientId is not Guid recipientId)
        {
            throw new InvalidRequestException("A recipient is required.");
        }

        if (recipientId == senderId)
        {
            throw new InvalidRequestException("Messages must be addressed to another participant.");
        }

        if (!await db.Users.AnyAsync(user => user.Id == senderId, cancellationToken))
        {
            throw new UnauthorizedAppException("unauthorized", "The authenticated user no longer exists.");
        }

        if (!await db.Users.AnyAsync(user => user.Id == recipientId, cancellationToken))
        {
            throw new NotFoundException("recipient_not_found", "The recipient was not found.");
        }

        var extensions = NormalizeExtensions(request.Extensions);
        RejectPrivateKeyMarker(request.AssociatedData, "associatedData");
        var clientMessageId = string.IsNullOrWhiteSpace(request.ClientMessageId)
            ? null
            : request.ClientMessageId.Trim();

        if (clientMessageId is not null)
        {
            var existing = await db.EncryptedMessages.AsNoTracking().SingleOrDefaultAsync(
                message => message.SenderId == senderId && message.ClientMessageId == clientMessageId,
                cancellationToken);
            if (existing is not null)
            {
                if (!SamePayload(existing, request, recipientId, extensions, clientMessageId))
                {
                    throw new ConflictException(
                        "message_conflict",
                        "A message with this clientMessageId already exists with a different payload.");
                }

                return new SendMessageResult(Map(existing), Created: false);
            }
        }

        var entity = new EncryptedMessage
        {
            Id = Guid.CreateVersion7(),
            SenderId = senderId,
            RecipientId = recipientId,
            EnvelopeVersion = request.EnvelopeVersion,
            Algorithm = request.Algorithm.Trim(),
            Ciphertext = request.Ciphertext,
            Nonce = request.Nonce,
            AssociatedData = request.AssociatedData,
            SenderKeyVersion = request.SenderKeyVersion,
            RecipientKeyVersion = request.RecipientKeyVersion,
            ClientMessageId = clientMessageId,
            ExtensionsJson = extensions,
            CreatedAt = DateTime.UtcNow
        };
        db.EncryptedMessages.Add(entity);

        try
        {
            await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (SqliteErrors.IsUniqueViolation(exception) && clientMessageId is not null)
        {
            var existing = await db.EncryptedMessages.AsNoTracking().SingleOrDefaultAsync(
                message => message.SenderId == senderId && message.ClientMessageId == clientMessageId,
                cancellationToken);
            if (existing is null)
            {
                throw;
            }

            if (!SamePayload(existing, request, recipientId, extensions, clientMessageId))
            {
                throw new ConflictException(
                    "message_conflict",
                    "A message with this clientMessageId already exists with a different payload.");
            }

            return new SendMessageResult(Map(existing), Created: false);
        }

        return new SendMessageResult(Map(entity), Created: true);
    }

    public async Task<IReadOnlyList<MessageResponse>> ListAsync(
        Guid userId,
        Guid? withUserId,
        int limit,
        CancellationToken cancellationToken)
    {
        if (limit is < 1 or > 100)
        {
            throw new InvalidRequestException("limit must be between 1 and 100.");
        }

        if (withUserId == userId)
        {
            throw new InvalidRequestException("The conversation partner must be a different user.");
        }

        if (withUserId is Guid otherUserId
            && !await db.Users.AsNoTracking().AnyAsync(user => user.Id == otherUserId, cancellationToken))
        {
            throw new NotFoundException("user_not_found", "User was not found.");
        }

        IQueryable<EncryptedMessage> query = db.EncryptedMessages.AsNoTracking()
            .Where(message => message.SenderId == userId || message.RecipientId == userId);

        if (withUserId is Guid otherId)
        {
            query = query.Where(message =>
                (message.SenderId == userId && message.RecipientId == otherId)
                || (message.SenderId == otherId && message.RecipientId == userId));
        }

        var messages = await query
            .OrderByDescending(message => message.CreatedAt)
            .ThenByDescending(message => message.Id)
            .Take(limit)
            .ToListAsync(cancellationToken);

        messages.Reverse();
        return messages.Select(Map).ToList();
    }

    private static bool SamePayload(
        EncryptedMessage existing,
        SendMessageRequest request,
        Guid recipientId,
        string? extensions,
        string? clientMessageId)
    {
        return existing.RecipientId == recipientId
            && existing.EnvelopeVersion == request.EnvelopeVersion
            && existing.Algorithm == request.Algorithm.Trim()
            && existing.Ciphertext == request.Ciphertext
            && existing.Nonce == request.Nonce
            && existing.AssociatedData == request.AssociatedData
            && existing.SenderKeyVersion == request.SenderKeyVersion
            && existing.RecipientKeyVersion == request.RecipientKeyVersion
            && existing.ClientMessageId == clientMessageId
            && existing.ExtensionsJson == extensions;
    }

    private static string? NormalizeExtensions(JsonElement? extensions)
    {
        if (extensions is null)
        {
            return null;
        }

        var element = extensions.Value;
        if (element.ValueKind is JsonValueKind.Null or JsonValueKind.Undefined)
        {
            return null;
        }

        if (element.ValueKind != JsonValueKind.Object)
        {
            throw new InvalidRequestException("extensions must be a JSON object of non-secret public metadata.");
        }

        var raw = element.GetRawText();
        if (raw.Length > 4096)
        {
            throw new InvalidRequestException("extensions exceeds the maximum size.");
        }

        RejectPrivateKeyMarker(raw, "extensions");
        using var document = JsonDocument.Parse(raw, new JsonDocumentOptions
        {
            MaxDepth = 8,
            CommentHandling = JsonCommentHandling.Disallow,
            AllowTrailingCommas = false
        });

        if (document.RootElement.ValueKind != JsonValueKind.Object)
        {
            throw new InvalidRequestException("extensions must be a JSON object of non-secret public metadata.");
        }

        return raw;
    }

    private static void RejectPrivateKeyMarker(string? value, string fieldName)
    {
        if (value is not null && PublicKeyRules.ContainsPrivateMarker(value))
        {
            throw new InvalidRequestException($"{fieldName} must not contain private key material.");
        }
    }

    private static MessageResponse Map(EncryptedMessage message)
    {
        return new MessageResponse(
            message.Id,
            message.SenderId,
            message.RecipientId,
            message.EnvelopeVersion,
            message.Algorithm,
            message.Ciphertext,
            message.Nonce,
            message.AssociatedData,
            message.SenderKeyVersion,
            message.RecipientKeyVersion,
            message.ClientMessageId,
            ReadExtensions(message.ExtensionsJson),
            UtcTime.ToOffset(message.CreatedAt));
    }

    private static JsonElement? ReadExtensions(string? json)
    {
        if (json is null)
        {
            return null;
        }

        using var document = JsonDocument.Parse(json);
        return document.RootElement.Clone();
    }
}
