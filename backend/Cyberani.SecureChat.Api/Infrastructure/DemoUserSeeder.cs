using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Entities;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Cyberani.SecureChat.Api.Infrastructure;

public sealed class DemoUserSeeder(
    AppDbContext db,
    IPasswordHasher<User> passwordHasher,
    IOptions<DemoUserOptions> options,
    IHostEnvironment environment,
    ILogger<DemoUserSeeder> logger)
{
    public async Task SeedAsync(CancellationToken cancellationToken = default)
    {
        if (environment.IsEnvironment("Testing") || !options.Value.Seed)
        {
            return;
        }

        if (options.Value.Users.Count > 0)
        {
            foreach (var user in options.Value.Users)
            {
                await CreateIfMissingAsync(
                    user.Username,
                    user.DisplayName,
                    user.Password,
                    cancellationToken);
            }

            return;
        }

        await CreateIfMissingAsync("alice", "Alice", options.Value.AlicePassword, cancellationToken);
        await CreateIfMissingAsync("bob", "Bob", options.Value.BobPassword, cancellationToken);
    }

    private async Task CreateIfMissingAsync(
        string username,
        string displayName,
        string? password,
        CancellationToken cancellationToken)
    {
        var existing = await db.Users.SingleOrDefaultAsync(user => user.Username == username, cancellationToken);
        if (existing is not null)
        {
            logger.LogInformation(
                "Demo user {Username} already exists. The stored password hash was not changed. Delete the SQLite database to recreate demo accounts.",
                username);
            return;
        }

        if (string.IsNullOrWhiteSpace(password))
        {
            throw new InvalidOperationException($"Demo user password for {username} is missing.");
        }

        var passwordHash = passwordHasher.HashPassword(new User(), password);
        db.Users.Add(User.Create(username, displayName, passwordHash));
        await db.SaveChangesAsync(cancellationToken);
        logger.LogInformation("Demo user {Username} was created.", username);
    }
}
