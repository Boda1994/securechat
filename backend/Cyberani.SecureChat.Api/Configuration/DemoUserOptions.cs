namespace Cyberani.SecureChat.Api.Configuration;

public sealed class DemoUserOptions
{
    public const string SectionName = "DemoUsers";

    public bool Seed { get; set; }

    public string? AlicePassword { get; set; }

    public string? BobPassword { get; set; }

    /// <summary>
    /// When set, these accounts are seeded instead of Alice and Bob.
    /// An isolated lab uses this so it never creates the existing identities.
    /// </summary>
    public List<DemoSeedUser> Users { get; set; } = [];
}

public sealed class DemoSeedUser
{
    public string Username { get; set; } = string.Empty;

    public string DisplayName { get; set; } = string.Empty;

    public string? Password { get; set; }
}
