using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Infrastructure;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.FileProviders;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;

namespace Cyberani.SecureChat.Api.Tests;

public sealed class DemoUserSeedingTests : IDisposable
{
    private readonly string _databasePath = Path.Combine(
        Path.GetTempPath(),
        $"securechat-seed-{Guid.NewGuid():N}.db");

    [Fact]
    public void Explicit_user_list_does_not_require_alice_or_bob_passwords()
    {
        var options = new DemoUserOptions
        {
            Seed = true,
            Users =
            [
                new DemoSeedUser
                {
                    Username = "lab-a",
                    DisplayName = "Lab A",
                    Password = "Lab-A-Password-1"
                },
                new DemoSeedUser
                {
                    Username = "lab-b",
                    DisplayName = "Lab B",
                    Password = "Lab-B-Password-1"
                }
            ]
        };

        DemoUserOptionsValidator.Validate(options, new TestHostEnvironment());
    }

    [Fact]
    public async Task Explicit_user_list_creates_only_those_accounts()
    {
        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlite($"Data Source={_databasePath}")
            .Options;
        await using var db = new AppDbContext(options);
        await db.Database.MigrateAsync();

        var seeder = new DemoUserSeeder(
            db,
            new PasswordHasher<User>(),
            Options.Create(new DemoUserOptions
            {
                Seed = true,
                AlicePassword = "Alice-Test-Password-1",
                BobPassword = "Bob-Test-Password-1",
                Users =
                [
                    new DemoSeedUser
                    {
                        Username = "lab-a",
                        DisplayName = "Lab A",
                        Password = "Lab-A-Password-1"
                    },
                    new DemoSeedUser
                    {
                        Username = "lab-b",
                        DisplayName = "Lab B",
                        Password = "Lab-B-Password-1"
                    }
                ]
            }),
            new TestHostEnvironment(),
            NullLogger<DemoUserSeeder>.Instance);

        await seeder.SeedAsync();

        var usernames = await db.Users.Select(user => user.Username).OrderBy(name => name).ToListAsync();
        Assert.Equal(["lab-a", "lab-b"], usernames);
    }

    public void Dispose()
    {
        foreach (var path in new[] { _databasePath, _databasePath + "-wal", _databasePath + "-shm" })
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
    }

    private sealed class TestHostEnvironment : IHostEnvironment
    {
        public string EnvironmentName { get; set; } = Environments.Development;

        public string ApplicationName { get; set; } = "tests";

        public string ContentRootPath { get; set; } = AppContext.BaseDirectory;

        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
    }
}
