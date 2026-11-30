namespace Cyberani.SecureChat.Api.Configuration;

public sealed class DemoUserOptions
{
    public const string SectionName = "DemoUsers";

    public bool Seed { get; set; }

    public string? AlicePassword { get; set; }

    public string? BobPassword { get; set; }
}
