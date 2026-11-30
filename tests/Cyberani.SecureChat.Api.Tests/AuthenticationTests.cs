using System.IdentityModel.Tokens.Jwt;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Logging;
using Microsoft.IdentityModel.Tokens;

namespace Cyberani.SecureChat.Api.Tests;

public sealed class AuthenticationTests
{
    [Fact]
    public async Task Valid_credentials_return_a_bearer_token()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();

        var response = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = "alice", Password = TestUsers.AlicePassword },
            ApiJson.Options);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        var login = System.Text.Json.JsonSerializer.Deserialize<LoginResponse>(body, ApiJson.Options);
        Assert.NotNull(login);
        Assert.Equal("Bearer", login.TokenType);
        Assert.Equal("alice", login.Username);
        Assert.Equal("Alice", login.DisplayName);
        Assert.InRange(login.ExpiresAt, DateTimeOffset.UtcNow.AddMinutes(20), DateTimeOffset.UtcNow.AddMinutes(35));
        Assert.DoesNotContain(TestUsers.AlicePassword, body, StringComparison.Ordinal);

        var userId = await app.GetUserIdAsync("alice");
        Assert.Equal(userId, login.UserId);
        var jwt = new JwtSecurityTokenHandler().ReadJwtToken(login.AccessToken);
        Assert.Equal(userId.ToString(), jwt.Subject);
        Assert.DoesNotContain(jwt.Claims, claim => claim.Value.Contains(TestUsers.AlicePassword, StringComparison.Ordinal));

        var hash = await app.QueryAsync(db => db.Users.Where(user => user.Username == "alice").Select(user => user.PasswordHash).SingleAsync());
        Assert.NotEqual(TestUsers.AlicePassword, hash);
        Assert.DoesNotContain(TestUsers.AlicePassword, hash, StringComparison.Ordinal);
        Assert.True(hash.Length > 48);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", login.AccessToken);
        var messages = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.OK, messages.StatusCode);
        Assert.False(IdentityModelEventSource.ShowPII);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(TestUsers.AlicePassword, StringComparison.Ordinal));
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(login.AccessToken, StringComparison.Ordinal));
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(SecureChatApiFactory.SigningKey, StringComparison.Ordinal));
    }

    [Fact]
    public async Task Username_matching_is_case_insensitive()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();

        var response = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = "Alice", Password = TestUsers.AlicePassword },
            ApiJson.Options);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var login = await response.Content.ReadFromJsonAsync<LoginResponse>(ApiJson.Options);
        Assert.Equal("alice", login!.Username);
    }

    [Fact]
    public async Task Invalid_password_and_unknown_user_return_the_same_error()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();
        const string wrongPassword = "pw-do-not-log-9f3c2a";
        const string missingUserPassword = "missing-user-secret-zz9";

        var wrongPasswordResponse = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = "alice", Password = wrongPassword },
            ApiJson.Options);
        var unknownUserResponse = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = "nobody", Password = missingUserPassword },
            ApiJson.Options);

        Assert.Equal(HttpStatusCode.Unauthorized, wrongPasswordResponse.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, unknownUserResponse.StatusCode);
        var wrongProblem = await ProblemDetailsReader.ReadAsync(wrongPasswordResponse);
        var unknownProblem = await ProblemDetailsReader.ReadAsync(unknownUserResponse);
        Assert.Equal("invalid_credentials", wrongProblem.Code);
        Assert.Equal(wrongProblem.Title, unknownProblem.Title);
        Assert.Equal("invalid_credentials", unknownProblem.Code);
        Assert.DoesNotContain(wrongPassword, wrongProblem.Body, StringComparison.Ordinal);
        Assert.DoesNotContain(missingUserPassword, unknownProblem.Body, StringComparison.Ordinal);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(wrongPassword, StringComparison.Ordinal));
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(missingUserPassword, StringComparison.Ordinal));
    }

    [Fact]
    public async Task Logout_revokes_only_the_presented_token()
    {
        await using var app = await TestApp.CreateAsync();
        var firstClient = app.CreateClient();
        var secondClient = app.CreateClient();
        var first = await app.LoginAsync(firstClient, "alice", TestUsers.AlicePassword);
        var second = await app.LoginAsync(secondClient, "alice", TestUsers.AlicePassword);
        firstClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", first.AccessToken);
        secondClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", second.AccessToken);

        var logout = await firstClient.PostAsync("/auth/logout", content: null);
        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);

        var revoked = await firstClient.GetAsync("/messages");
        var stillValid = await secondClient.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, revoked.StatusCode);
        Assert.Equal(HttpStatusCode.OK, stillValid.StatusCode);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(first.AccessToken, StringComparison.Ordinal));
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(second.AccessToken, StringComparison.Ordinal));
    }

    [Fact]
    public async Task Missing_invalid_and_expired_tokens_are_rejected()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();

        var missing = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, missing.StatusCode);

        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "not-a-jwt");
        var garbage = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, garbage.StatusCode);
        var garbageBody = await garbage.Content.ReadAsStringAsync();
        Assert.DoesNotContain("not-a-jwt", garbageBody, StringComparison.Ordinal);

        var expired = CreateToken(expiresUtc: DateTime.UtcNow.AddMinutes(-10), SecureChatApiFactory.SigningKey);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", expired);
        var expiredResponse = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, expiredResponse.StatusCode);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(expired, StringComparison.Ordinal));

        var wrongKey = CreateToken(expiresUtc: DateTime.UtcNow.AddMinutes(10), new string('x', 48));
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", wrongKey);
        var wrongKeyResponse = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, wrongKeyResponse.StatusCode);
        Assert.DoesNotContain(app.LogMessages, message => message.Contains(wrongKey, StringComparison.Ordinal));
    }

    [Fact]
    public async Task Revoked_token_stays_revoked_during_clock_skew()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();
        var login = await app.LoginAsync(client, "alice", TestUsers.AlicePassword);
        var token = CreateToken(
            DateTime.UtcNow.AddSeconds(-30),
            SecureChatApiFactory.SigningKey,
            login.UserId);
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);

        var logout = await client.PostAsync("/auth/logout", content: null);
        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);

        var again = await client.GetAsync("/messages");
        Assert.Equal(HttpStatusCode.Unauthorized, again.StatusCode);
    }

    [Fact]
    public async Task Wrong_algorithm_issuer_and_audience_are_rejected()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();

        foreach (var token in new[]
                 {
                     CreateUnsignedToken(),
                     CreateToken(DateTime.UtcNow.AddMinutes(10), new string('k', 48), algorithm: SecurityAlgorithms.HmacSha384),
                     CreateToken(DateTime.UtcNow.AddMinutes(10), SecureChatApiFactory.SigningKey, issuer: "other-issuer"),
                     CreateToken(DateTime.UtcNow.AddMinutes(10), SecureChatApiFactory.SigningKey, audience: "other-audience")
                 })
        {
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
            var response = await client.GetAsync("/messages");
            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
            var body = await response.Content.ReadAsStringAsync();
            Assert.DoesNotContain(token, body, StringComparison.Ordinal);
        }
    }

    private static string CreateToken(
        DateTime expiresUtc,
        string signingKey,
        Guid? subject = null,
        string? issuer = null,
        string? audience = null,
        string? algorithm = null)
    {
        var handler = new JwtSecurityTokenHandler();
        var token = new JwtSecurityToken(
            issuer: issuer ?? SecureChatApiFactory.Issuer,
            audience: audience ?? SecureChatApiFactory.Audience,
            claims:
            [
                new Claim(JwtRegisteredClaimNames.Sub, (subject ?? Guid.CreateVersion7()).ToString()),
                new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString("N")),
                new Claim(
                    "token_exp",
                    new DateTimeOffset(DateTime.SpecifyKind(expiresUtc, DateTimeKind.Utc)).ToUnixTimeSeconds().ToString(System.Globalization.CultureInfo.InvariantCulture),
                    ClaimValueTypes.Integer64)
            ],
            notBefore: DateTime.UtcNow.AddMinutes(-30),
            expires: expiresUtc,
            signingCredentials: new SigningCredentials(
                new SymmetricSecurityKey(Encoding.UTF8.GetBytes(signingKey)),
                algorithm ?? SecurityAlgorithms.HmacSha256));
        return handler.WriteToken(token);
    }

    private static string CreateUnsignedToken()
    {
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        var header = Base64UrlEncoder.Encode("""{"alg":"none","typ":"JWT"}""");
        var payload = Base64UrlEncoder.Encode(
            $$"""{"sub":"019a5c3e-7b10-7c2a-8d11-0a1b2c3d4e5f","jti":"fictional","iss":"{{SecureChatApiFactory.Issuer}}","aud":"{{SecureChatApiFactory.Audience}}","nbf":{{now - 60}},"exp":{{now + 600}}}""");
        return $"{header}.{payload}.";
    }
}
