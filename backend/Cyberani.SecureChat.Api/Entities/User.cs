namespace Cyberani.SecureChat.Api.Entities;

public sealed class User
{
    public Guid Id { get; set; }

    public string Username { get; set; } = string.Empty;

    public string DisplayName { get; set; } = string.Empty;

    /// <summary>
    /// Password hash produced by ASP.NET Core <c>PasswordHasher</c>. The plaintext password is never stored.
    /// </summary>
    public string PasswordHash { get; set; } = string.Empty;

    public DateTime CreatedAt { get; set; }

    public ICollection<UserPublicKey> PublicKeys { get; set; } = new List<UserPublicKey>();

    public static User Create(string username, string displayName, string passwordHash)
    {
        if (string.IsNullOrWhiteSpace(passwordHash))
        {
            throw new ArgumentException("A password hash is required.", nameof(passwordHash));
        }

        return new User
        {
            Id = Guid.CreateVersion7(),
            Username = username.Trim().ToLowerInvariant(),
            DisplayName = displayName.Trim(),
            PasswordHash = passwordHash,
            CreatedAt = DateTime.UtcNow
        };
    }
}
