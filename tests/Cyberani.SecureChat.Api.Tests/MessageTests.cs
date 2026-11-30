using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Tests;

public sealed class MessageTests
{
    [Fact]
    public async Task Encrypted_message_is_stored_and_returned_only_to_participants()
    {
        await using var app = await TestApp.CreateAsync();
        var aliceId = await app.GetUserIdAsync("alice");
        var bobId = await app.GetUserIdAsync("bob");
        var charlieId = await app.GetUserIdAsync("charlie");
        var ciphertext = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        var nonce = Convert.ToBase64String(RandomNumberGenerator.GetBytes(12));
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var bob = await app.CreateAuthenticatedClientAsync("bob");
        var charlie = await app.CreateAuthenticatedClientAsync("charlie");

        var send = await alice.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = bobId,
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = ciphertext,
            Nonce = nonce,
            AssociatedData = "conversation-public-metadata",
            SenderKeyVersion = 1,
            RecipientKeyVersion = 1
        }, ApiJson.Options);

        Assert.Equal(HttpStatusCode.Created, send.StatusCode);
        var created = await send.Content.ReadFromJsonAsync<MessageResponse>(ApiJson.Options);
        Assert.NotNull(created);
        Assert.Equal(aliceId, created.SenderId);
        Assert.Equal(bobId, created.RecipientId);
        Assert.Equal(ciphertext, created.Ciphertext);
        Assert.Equal(nonce, created.Nonce);
        Assert.Equal("conversation-public-metadata", created.AssociatedData);
        Assert.Equal(1, created.EnvelopeVersion);

        var stored = await app.QueryAsync(db => db.EncryptedMessages.SingleAsync());
        Assert.Equal(ciphertext, stored.Ciphertext);
        Assert.Equal(aliceId, stored.SenderId);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(ciphertext, StringComparison.Ordinal));

        var bobView = await bob.GetFromJsonAsync<List<MessageResponse>>($"/messages?with={aliceId}", ApiJson.Options);
        Assert.NotNull(bobView);
        Assert.Contains(bobView, message => message.Id == created.Id && message.Ciphertext == ciphertext);

        var charlieAll = await charlie.GetFromJsonAsync<List<MessageResponse>>("/messages", ApiJson.Options);
        Assert.NotNull(charlieAll);
        Assert.Empty(charlieAll);

        var charlieWithAlice = await charlie.GetFromJsonAsync<List<MessageResponse>>($"/messages?with={aliceId}", ApiJson.Options);
        Assert.NotNull(charlieWithAlice);
        Assert.Empty(charlieWithAlice);

        var charlieCiphertext = Convert.ToBase64String(RandomNumberGenerator.GetBytes(16));
        var charlieSend = await charlie.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = aliceId,
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = charlieCiphertext
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.Created, charlieSend.StatusCode);

        var bobAfter = await bob.GetFromJsonAsync<List<MessageResponse>>($"/messages?with={aliceId}", ApiJson.Options);
        Assert.NotNull(bobAfter);
        Assert.Single(bobAfter);
        Assert.Equal(created.Id, bobAfter[0].Id);

        var aliceAll = await alice.GetFromJsonAsync<List<MessageResponse>>("/messages", ApiJson.Options);
        Assert.NotNull(aliceAll);
        Assert.Equal(2, aliceAll.Count);
        Assert.Contains(aliceAll, message => message.SenderId == charlieId && message.RecipientId == aliceId && message.Ciphertext == charlieCiphertext);

        var charlieAfter = await charlie.GetFromJsonAsync<List<MessageResponse>>($"/messages?with={aliceId}", ApiJson.Options);
        Assert.NotNull(charlieAfter);
        Assert.Single(charlieAfter);
        Assert.Equal(charlieId, charlieAfter[0].SenderId);
    }

    [Fact]
    public async Task Sender_identity_comes_from_the_access_token()
    {
        await using var app = await TestApp.CreateAsync();
        var aliceId = await app.GetUserIdAsync("alice");
        var bobId = await app.GetUserIdAsync("bob");
        var ciphertext = Convert.ToBase64String(RandomNumberGenerator.GetBytes(24));
        var nonce = Convert.ToBase64String(RandomNumberGenerator.GetBytes(12));
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var payload = new Dictionary<string, object?>
        {
            ["senderId"] = bobId,
            ["recipientId"] = bobId,
            ["createdAt"] = "2000-01-01T00:00:00Z",
            ["envelopeVersion"] = 1,
            ["algorithm"] = "envelope-v1",
            ["ciphertext"] = ciphertext,
            ["nonce"] = nonce
        };

        using var request = new HttpRequestMessage(HttpMethod.Post, "/messages");
        request.Headers.TryAddWithoutValidation("X-Sender-Id", bobId.ToString());
        request.Content = JsonContent.Create(payload, options: ApiJson.Options);
        var response = await alice.SendAsync(request);

        Assert.Equal(HttpStatusCode.Created, response.StatusCode);
        var created = await response.Content.ReadFromJsonAsync<MessageResponse>(ApiJson.Options);
        Assert.NotNull(created);
        Assert.Equal(aliceId, created.SenderId);
        Assert.NotEqual(bobId, created.SenderId);
        Assert.Equal(bobId, created.RecipientId);
        Assert.InRange(created.CreatedAt, DateTimeOffset.UtcNow.AddMinutes(-2), DateTimeOffset.UtcNow.AddMinutes(2));

        var stored = await app.QueryAsync(db => db.EncryptedMessages.SingleAsync());
        Assert.Equal(aliceId, stored.SenderId);
        Assert.Equal(ciphertext, stored.Ciphertext);

        var charlie = await app.CreateAuthenticatedClientAsync("charlie");
        var hidden = await charlie.GetFromJsonAsync<List<MessageResponse>>("/messages", ApiJson.Options);
        Assert.NotNull(hidden);
        Assert.Empty(hidden);
    }

    [Fact]
    public async Task Repeated_client_message_id_does_not_duplicate_the_payload()
    {
        await using var app = await TestApp.CreateAsync();
        var bobId = await app.GetUserIdAsync("bob");
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var request = new SendMessageRequest
        {
            RecipientId = bobId,
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = Convert.ToBase64String(RandomNumberGenerator.GetBytes(16)),
            ClientMessageId = "client-msg-1",
            Extensions = JsonSerializer.SerializeToElement(new { protocol = "v1" })
        };

        var first = await alice.PostAsJsonAsync("/messages", request, ApiJson.Options);
        var second = await alice.PostAsJsonAsync("/messages", request, ApiJson.Options);
        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.OK, second.StatusCode);
        var firstBody = await first.Content.ReadFromJsonAsync<MessageResponse>(ApiJson.Options);
        var secondBody = await second.Content.ReadFromJsonAsync<MessageResponse>(ApiJson.Options);
        Assert.Equal(firstBody!.Id, secondBody!.Id);
        Assert.Equal("v1", firstBody.Extensions?.GetProperty("protocol").GetString());
        var count = await app.QueryAsync(db => db.EncryptedMessages.CountAsync());
        Assert.Equal(1, count);

        request.Ciphertext = Convert.ToBase64String(RandomNumberGenerator.GetBytes(16));
        var conflict = await alice.PostAsJsonAsync("/messages", request, ApiJson.Options);
        Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);
        var problem = await ProblemDetailsReader.ReadAsync(conflict);
        Assert.Equal("message_conflict", problem.Code);
        Assert.Equal(1, await app.QueryAsync(db => db.EncryptedMessages.CountAsync()));
    }
}
