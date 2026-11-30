using Cyberani.SecureChat.Api.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;

namespace Cyberani.SecureChat.Api.Data.Configurations;

public sealed class EncryptedMessageConfiguration : IEntityTypeConfiguration<EncryptedMessage>
{
    public void Configure(EntityTypeBuilder<EncryptedMessage> builder)
    {
        builder.ToTable("EncryptedMessages");
        builder.HasKey(message => message.Id);
        builder.Property(message => message.Algorithm).HasMaxLength(64).IsRequired();
        builder.Property(message => message.Ciphertext).HasMaxLength(65536).IsRequired();
        builder.Property(message => message.Nonce).HasMaxLength(512);
        builder.Property(message => message.AssociatedData).HasMaxLength(4096);
        builder.Property(message => message.ClientMessageId).HasMaxLength(64);
        builder.Property(message => message.ExtensionsJson).HasMaxLength(4096);
        builder.HasIndex(message => new { message.SenderId, message.CreatedAt });
        builder.HasIndex(message => new { message.RecipientId, message.CreatedAt });
        builder.HasIndex(message => new { message.SenderId, message.ClientMessageId }).IsUnique();
        builder.HasOne(message => message.Sender)
            .WithMany()
            .HasForeignKey(message => message.SenderId)
            .OnDelete(DeleteBehavior.Restrict);
        builder.HasOne(message => message.Recipient)
            .WithMany()
            .HasForeignKey(message => message.RecipientId)
            .OnDelete(DeleteBehavior.Restrict);
    }
}
