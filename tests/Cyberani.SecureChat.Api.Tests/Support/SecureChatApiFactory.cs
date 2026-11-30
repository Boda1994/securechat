using System.Globalization;
using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Infrastructure;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging;

namespace Cyberani.SecureChat.Api.Tests.Support;

public sealed class SecureChatApiFactory : WebApplicationFactory<Program>
{
    public const string SigningKey = "test-signing-key-at-least-32-characters-long";
    public const string Issuer = "cyberani-securechat-tests";
    public const string Audience = "cyberani-securechat-tests";

    private readonly string _connectionString;
    private readonly int _loginPermitLimit;

    public SecureChatApiFactory(string databasePath, int loginPermitLimit)
    {
        DatabasePath = databasePath;
        _loginPermitLimit = loginPermitLimit;
        _connectionString = new SqliteConnectionStringBuilder
        {
            DataSource = databasePath,
            ForeignKeys = true,
            Pooling = false,
            Mode = SqliteOpenMode.ReadWriteCreate
        }.ToString();
    }

    public string DatabasePath { get; }

    internal RecordingLoggerProvider Logs { get; } = new();

    public async Task InitializeAsync()
    {
        using var scope = Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var hasher = scope.ServiceProvider.GetRequiredService<IPasswordHasher<User>>();

        foreach (var (username, displayName, password) in TestUsers.All)
        {
            if (await db.Users.AnyAsync(user => user.Username == username))
            {
                continue;
            }

            var passwordHash = hasher.HashPassword(new User(), password);
            db.Users.Add(User.Create(username, displayName, passwordHash));
        }

        await db.SaveChangesAsync();
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Testing");
        builder.ConfigureAppConfiguration((_, config) =>
        {
            config.AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ConnectionStrings:Default"] = _connectionString,
                ["Jwt:SigningKey"] = SigningKey,
                ["Jwt:Issuer"] = Issuer,
                ["Jwt:Audience"] = Audience,
                ["Jwt:ExpirationMinutes"] = "30",
                ["DemoUsers:Seed"] = "false",
                ["LoginRateLimit:PermitLimit"] = _loginPermitLimit.ToString(CultureInfo.InvariantCulture)
            });
        });
        builder.ConfigureLogging(logging => logging.AddProvider(Logs));
        builder.ConfigureTestServices(services =>
        {
            services.RemoveAll<ISqliteConnectionStringSource>();
            services.AddSingleton<ISqliteConnectionStringSource>(new TestConnectionStringSource(_connectionString));
            services.PostConfigure<JwtOptions>(options =>
            {
                options.SigningKey = SigningKey;
                options.Issuer = Issuer;
                options.Audience = Audience;
                options.ExpirationMinutes = 30;
            });
            services.PostConfigure<DemoUserOptions>(options => options.Seed = false);
            services.PostConfigure<LoginRateLimitOptions>(options => options.PermitLimit = _loginPermitLimit);
        });
    }

    private sealed class TestConnectionStringSource(string connectionString) : ISqliteConnectionStringSource
    {
        public string ConnectionString { get; } = connectionString;
    }
}
