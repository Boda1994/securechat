using System.Net;
using System.Net.Http.Json;
using System.Security.Cryptography;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Tests.Support;
using Cyberani.SecureChat.Api.Validation;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Tests;

public sealed class PublicKeyTests
{
    [Fact]
    public async Task Participant_can_register_and_retrieve_a_public_key()
    {
        await using var app = await TestApp.CreateAsync();
        var aliceId = await app.GetUserIdAsync("alice");
        var material = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var bob = await app.CreateAuthenticatedClientAsync("bob");

        var anonymous = await app.CreateClient().GetAsync($"/users/{aliceId}/public-key");
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);

        var createdResponse = await alice.PostAsJsonAsync(
            "/users/public-key",
            new RegisterPublicKeyRequest { Algorithm = "X25519", PublicKey = material },
            ApiJson.Options);
        Assert.Equal(HttpStatusCode.Created, createdResponse.StatusCode);
        var created = await createdResponse.Content.ReadFromJsonAsync<PublicKeyResponse>(ApiJson.Options);
        Assert.NotNull(created);
        Assert.Equal(aliceId, created.UserId);
        Assert.Equal("alice", created.Username);
        Assert.Equal(1, created.Version);
        Assert.Equal("X25519", created.Algorithm);
        Assert.Equal(material, created.PublicKey);

        var fetched = await bob.GetFromJsonAsync<PublicKeyResponse>($"/users/{aliceId}/public-key", ApiJson.Options);
        Assert.NotNull(fetched);
        Assert.Equal(material, fetched.PublicKey);
        Assert.Equal(aliceId, fetched.UserId);
    }

    [Fact]
    public async Task Existing_public_key_is_not_replaced()
    {
        await using var app = await TestApp.CreateAsync();
        var aliceId = await app.GetUserIdAsync("alice");
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var first = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        var second = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

        var created = await alice.PostAsJsonAsync(
            "/users/public-key",
            new RegisterPublicKeyRequest { Algorithm = "X25519", PublicKey = first },
            ApiJson.Options);
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);

        var conflict = await alice.PostAsJsonAsync(
            "/users/public-key",
            new RegisterPublicKeyRequest { Algorithm = "X25519", PublicKey = second },
            ApiJson.Options);
        Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);
        var body = await conflict.Content.ReadAsStringAsync();
        var problem = ProblemDetailsReader.Read(body);
        Assert.Equal("public_key_already_registered", problem.Code);
        Assert.DoesNotContain(second, body, StringComparison.Ordinal);

        var current = await alice.GetFromJsonAsync<PublicKeyResponse>($"/users/{aliceId}/public-key", ApiJson.Options);
        Assert.Equal(first, current!.PublicKey);
        Assert.Equal(1, current.Version);
        var count = await app.QueryAsync(db => db.UserPublicKeys.CountAsync(key => key.UserId == aliceId));
        Assert.Equal(1, count);
        var stored = await app.QueryAsync(db => db.UserPublicKeys.SingleAsync(key => key.UserId == aliceId));
        Assert.Equal(first, stored.PublicKey);
    }

    [Fact]
    public async Task Private_key_material_is_rejected()
    {
        await using var app = await TestApp.CreateAsync();
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        const string marker = "NOT-A-REAL-KEY-MARKER-7f3a";
        var pem = $"-----BEGIN PRIVATE KEY-----\n{marker}\n-----END PRIVATE KEY-----\n";
        Assert.False(PublicKeyRules.IsAcceptable(pem));
        Assert.True(PublicKeyRules.IsAcceptable(Convert.ToBase64String(RandomNumberGenerator.GetBytes(32))));

        var response = await alice.PostAsJsonAsync(
            "/users/public-key",
            new RegisterPublicKeyRequest { Algorithm = "X25519", PublicKey = pem },
            ApiJson.Options);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.DoesNotContain(marker, body, StringComparison.Ordinal);
        Assert.DoesNotContain("BEGIN PRIVATE KEY", body, StringComparison.Ordinal);
        var count = await app.QueryAsync(db => db.UserPublicKeys.CountAsync());
        Assert.Equal(0, count);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(marker, StringComparison.Ordinal));
    }

    [Fact]
    public async Task X25519_registration_rejects_the_wrong_length_and_all_zeroes()
    {
        await using var app = await TestApp.CreateAsync();
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var allZero = Convert.ToBase64String(new byte[32]);
        var shortKey = Convert.ToBase64String(RandomNumberGenerator.GetBytes(16));

        foreach (var material in new[] { allZero, shortKey })
        {
            var response = await alice.PostAsJsonAsync(
                "/users/public-key",
                new RegisterPublicKeyRequest { Algorithm = "X25519", PublicKey = material },
                ApiJson.Options);
            Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        }

        var count = await app.QueryAsync(db => db.UserPublicKeys.CountAsync());
        Assert.Equal(0, count);
    }

    [Fact]
    public async Task Authenticated_user_can_list_other_participants_without_secrets()
    {
        await using var app = await TestApp.CreateAsync();
        var anonymous = await app.CreateClient().GetAsync("/users/peers");
        Assert.Equal(HttpStatusCode.Unauthorized, anonymous.StatusCode);

        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var response = await alice.GetAsync("/users/peers");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        var peers = System.Text.Json.JsonSerializer.Deserialize<List<PeerResponse>>(body, ApiJson.Options);
        Assert.NotNull(peers);
        Assert.Equal(["bob", "charlie"], peers.Select(peer => peer.Username));
        Assert.Equal(["Bob", "Charlie"], peers.Select(peer => peer.DisplayName));
        Assert.DoesNotContain(peers, peer => peer.Username == "alice");
        Assert.DoesNotContain("password", body, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("token", body, StringComparison.OrdinalIgnoreCase);
    }
}
