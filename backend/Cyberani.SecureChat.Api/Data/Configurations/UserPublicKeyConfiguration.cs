using Cyberani.SecureChat.Api.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Cyberani.SecureChat.Api.Data.Configurations;

public sealed class UserPublicKeyConfiguration : IEntityTypeConfiguration<UserPublicKey>
{
    public void Configure(EntityTypeBuilder<UserPublicKey> builder)
    {
        builder.ToTable("UserPublicKeys");
        builder.HasKey(key => key.Id);
        builder.Property(key => key.Algorithm).HasMaxLength(64).IsRequired();
        builder.Property(key => key.PublicKey).HasMaxLength(8192).IsRequired();
        builder.HasIndex(key => new { key.UserId, key.Version }).IsUnique();
    }
}
