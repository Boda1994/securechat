using Cyberani.SecureChat.Api.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Cyberani.SecureChat.Api.Data.Configurations;

public sealed class UserConfiguration : IEntityTypeConfiguration<User>
{
    public void Configure(EntityTypeBuilder<User> builder)
    {
        builder.ToTable("Users");
        builder.HasKey(user => user.Id);
        builder.Property(user => user.Username).HasMaxLength(32).IsRequired();
        builder.Property(user => user.DisplayName).HasMaxLength(64).IsRequired();
        builder.Property(user => user.PasswordHash).HasMaxLength(512).IsRequired();
        builder.HasIndex(user => user.Username).IsUnique();
        builder.HasMany(user => user.PublicKeys)
            .WithOne(key => key.User)
            .HasForeignKey(key => key.UserId)
            .OnDelete(DeleteBehavior.Cascade);
    }
}
