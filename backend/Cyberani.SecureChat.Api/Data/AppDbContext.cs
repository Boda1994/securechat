using Cyberani.SecureChat.Api.Entities;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Data;

public sealed class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();

    public DbSet<UserPublicKey> UserPublicKeys => Set<UserPublicKey>();

    public DbSet<EncryptedMessage> EncryptedMessages => Set<EncryptedMessage>();

    public DbSet<RevokedToken> RevokedTokens => Set<RevokedToken>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(AppDbContext).Assembly);
    }
}
