namespace Cyberani.SecureChat.Api.Tests.Support;

internal static class TestUsers
{
    public const string AlicePassword = "Alice-Test-Password-1";
    public const string BobPassword = "Bob-Test-Password-1";
    public const string CharliePassword = "Charlie-Test-Password-1";

    public static IReadOnlyList<(string Username, string DisplayName, string Password)> All { get; } =
    [
        ("alice", "Alice", AlicePassword),
        ("bob", "Bob", BobPassword),
        ("charlie", "Charlie", CharliePassword)
    ];

    public static string PasswordFor(string username) => username switch
    {
        "alice" => AlicePassword,
        "bob" => BobPassword,
        "charlie" => CharliePassword,
        _ => throw new ArgumentOutOfRangeException(nameof(username), username, "Unknown test user.")
    };
}
