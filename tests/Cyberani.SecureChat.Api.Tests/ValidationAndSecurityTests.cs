using System.Net;
using System.Net.Http.Json;
using System.Text;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Infrastructure;
using Cyberani.SecureChat.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Tests;

public sealed class ValidationAndSecurityTests
{
    [Fact]
    public async Task Invalid_login_and_message_bodies_are_rejected()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();
        var missingPassword = await client.PostAsJsonAsync("/auth/login", new { username = "alice" }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, missingPassword.StatusCode);
        var missingPasswordProblem = await ProblemDetailsReader.ReadAsync(missingPassword);
        Assert.Equal("invalid_request", missingPasswordProblem.Code);

        var bobId = await app.GetUserIdAsync("bob");
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var missingCiphertext = await alice.PostAsJsonAsync("/messages", new
        {
            recipientId = bobId,
            envelopeVersion = 1,
            algorithm = "envelope-v1"
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, missingCiphertext.StatusCode);

        var badVersion = await alice.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = bobId,
            EnvelopeVersion = 0,
            Algorithm = "envelope-v1",
            Ciphertext = Convert.ToBase64String(new byte[] { 1, 2, 3, 4 })
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, badVersion.StatusCode);

        var badCiphertext = await alice.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = bobId,
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = "not-base64!!!"
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, badCiphertext.StatusCode);

        var limit = await alice.GetAsync("/messages?limit=101");
        Assert.Equal(HttpStatusCode.BadRequest, limit.StatusCode);
        var badWith = await alice.GetAsync("/messages?with=not-a-guid");
        Assert.Equal(HttpStatusCode.BadRequest, badWith.StatusCode);

        var unauthenticated = await client.PostAsJsonAsync("/messages", new { }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.Unauthorized, unauthenticated.StatusCode);
    }

    [Fact]
    public async Task Messages_to_self_or_an_unknown_recipient_are_rejected()
    {
        await using var app = await TestApp.CreateAsync();
        var aliceId = await app.GetUserIdAsync("alice");
        var alice = await app.CreateAuthenticatedClientAsync("alice");
        var ciphertext = Convert.ToBase64String(new byte[] { 9, 8, 7, 6 });

        var self = await alice.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = aliceId,
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = ciphertext
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.BadRequest, self.StatusCode);

        var unknown = await alice.PostAsJsonAsync("/messages", new SendMessageRequest
        {
            RecipientId = Guid.CreateVersion7(),
            EnvelopeVersion = 1,
            Algorithm = "envelope-v1",
            Ciphertext = ciphertext
        }, ApiJson.Options);
        Assert.Equal(HttpStatusCode.NotFound, unknown.StatusCode);
        var problem = await ProblemDetailsReader.ReadAsync(unknown);
        Assert.Equal("recipient_not_found", problem.Code);
        Assert.Equal(0, await app.QueryAsync(db => db.EncryptedMessages.CountAsync()));
    }

    [Fact]
    public async Task Login_attempts_are_rate_limited()
    {
        await using var app = await TestApp.CreateAsync(loginPermitLimit: 2);
        var client = app.CreateClient();
        const string password = "rate-limit-secret-9f3c";

        for (var attempt = 0; attempt < 2; attempt++)
        {
            var response = await client.PostAsJsonAsync(
                "/auth/login",
                new LoginRequest { Username = "alice", Password = password },
                ApiJson.Options);
            Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        }

        var limited = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = "alice", Password = password },
            ApiJson.Options);
        Assert.Equal(HttpStatusCode.TooManyRequests, limited.StatusCode);
        Assert.True(limited.Headers.Contains("Retry-After"));
        var body = await limited.Content.ReadAsStringAsync();
        Assert.DoesNotContain(password, body, StringComparison.Ordinal);
        var problem = ProblemDetailsReader.Read(body);
        Assert.Equal("rate_limited", problem.Code);
    }

    [Fact]
    public async Task Malformed_json_does_not_echo_the_payload()
    {
        await using var app = await TestApp.CreateAsync();
        var client = app.CreateClient();
        const string secret = "SECRETPAYLOAD-9c2e";
        var content = new StringContent($"{{\"password\":\"{secret}\"", Encoding.UTF8, "application/json");

        var response = await client.PostAsync("/auth/login", content);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        var body = await response.Content.ReadAsStringAsync();
        Assert.DoesNotContain(secret, body, StringComparison.Ordinal);
        Assert.DoesNotContain("StackTrace", body, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Configuration_files_do_not_contain_secrets()
    {
        var root = FindRepositoryRoot();
        var settingsDirectory = Path.Combine(root, "backend", "Cyberani.SecureChat.Api");
        var files = Directory.GetFiles(settingsDirectory, "appsettings*.json", SearchOption.AllDirectories)
            .Where(path => !path.Contains($"{Path.DirectorySeparatorChar}bin{Path.DirectorySeparatorChar}", StringComparison.Ordinal)
                && !path.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}", StringComparison.Ordinal));

        Assert.NotEmpty(files);
        foreach (var file in files)
        {
            var text = File.ReadAllText(file);
            Assert.DoesNotContain("SigningKey", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("Password", text, StringComparison.OrdinalIgnoreCase);
            Assert.DoesNotContain("BEGIN PRIVATE", text, StringComparison.OrdinalIgnoreCase);
        }
    }

    [Fact]
    public void Persistence_model_stores_hashes_ciphertext_and_public_keys_only()
    {
        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlite("Data Source=:memory:")
            .Options;
        using var db = new AppDbContext(options);
        var properties = db.Model.GetEntityTypes()
            .SelectMany(entity => entity.GetProperties().Select(property => property.Name))
            .ToList();

        Assert.Contains("PasswordHash", properties);
        Assert.Contains("Ciphertext", properties);
        Assert.Contains("PublicKey", properties);
        Assert.DoesNotContain(properties, name => name.Equals("Password", StringComparison.OrdinalIgnoreCase));
        Assert.DoesNotContain(properties, name => name.Contains("Plaintext", StringComparison.OrdinalIgnoreCase));
        Assert.DoesNotContain(properties, name => name.Contains("PrivateKey", StringComparison.OrdinalIgnoreCase));
        Assert.DoesNotContain(properties, name => name.Contains("SharedSecret", StringComparison.OrdinalIgnoreCase));
    }

    [Fact]
    public void Sqlite_paths_are_resolved_without_rewriting_memory_databases()
    {
        var root = Path.Combine(AppContext.BaseDirectory, "resolver-tests", Guid.NewGuid().ToString("N"));
        try
        {
            var resolved = SqliteConnectionStringResolver.Resolve(root, "Data Source=data/securechat.db");
            Assert.Contains(Path.GetFullPath(Path.Combine(root, "data")), resolved, StringComparison.Ordinal);
            Assert.True(Directory.Exists(Path.Combine(root, "data")));
            Assert.Contains("Foreign Keys=True", resolved, StringComparison.OrdinalIgnoreCase);

            const string memory = "Data Source=file:abc?mode=memory&cache=shared";
            Assert.Equal(memory, SqliteConnectionStringResolver.Resolve(root, memory));

            var absolute = Path.Combine(root, "already.db");
            var absoluteResolved = SqliteConnectionStringResolver.Resolve(
                Path.Combine(root, "other"),
                $"Data Source={absolute}");
            Assert.Contains(absolute, absoluteResolved, StringComparison.Ordinal);
            Assert.DoesNotContain($"{Path.DirectorySeparatorChar}other{Path.DirectorySeparatorChar}", absoluteResolved, StringComparison.Ordinal);
        }
        finally
        {
            if (Directory.Exists(root))
            {
                Directory.Delete(root, recursive: true);
            }
        }
    }

    private static string FindRepositoryRoot()
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null)
        {
            if (File.Exists(Path.Combine(directory.FullName, "Cyberani.SecureChat.slnx")))
            {
                return directory.FullName;
            }

            directory = directory.Parent;
        }

        throw new InvalidOperationException("Could not locate the repository root.");
    }
}
