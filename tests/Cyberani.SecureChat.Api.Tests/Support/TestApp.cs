using System.Net.Http.Headers;
using System.Net.Http.Json;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Dtos;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Cyberani.SecureChat.Api.Tests.Support;

public sealed class TestApp : IAsyncDisposable
{
    private readonly SecureChatApiFactory _factory;

    private TestApp(SecureChatApiFactory factory)
    {
        _factory = factory;
    }

    public IReadOnlyCollection<string> LogMessages => _factory.Logs.Messages.ToArray();

    public static async Task<TestApp> CreateAsync(int loginPermitLimit = 1000)
    {
        var directory = Path.Combine(AppContext.BaseDirectory, "test-dbs");
        Directory.CreateDirectory(directory);
        var databasePath = Path.Combine(directory, $"{Guid.NewGuid():N}.db");
        var factory = new SecureChatApiFactory(databasePath, loginPermitLimit);
        await factory.InitializeAsync();
        return new TestApp(factory);
    }

    public HttpClient CreateClient()
    {
        return _factory.CreateClient(new WebApplicationFactoryClientOptions
        {
            AllowAutoRedirect = false
        });
    }

    public async Task<HttpClient> CreateAuthenticatedClientAsync(string username)
    {
        var client = CreateClient();
        var login = await LoginAsync(client, username, TestUsers.PasswordFor(username));
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", login.AccessToken);
        return client;
    }

    public async Task<LoginResponse> LoginAsync(HttpClient client, string username, string password)
    {
        var response = await client.PostAsJsonAsync(
            "/auth/login",
            new LoginRequest { Username = username, Password = password },
            ApiJson.Options);
        response.EnsureSuccessStatusCode();
        var body = await response.Content.ReadFromJsonAsync<LoginResponse>(ApiJson.Options);
        return body ?? throw new InvalidOperationException("Login response was empty.");
    }

    public Task<Guid> GetUserIdAsync(string username)
    {
        return QueryAsync(db => db.Users.Where(user => user.Username == username).Select(user => user.Id).SingleAsync());
    }

    public async Task<T> QueryAsync<T>(Func<AppDbContext, Task<T>> query)
    {
        await using var scope = _factory.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        return await query(db);
    }

    public async ValueTask DisposeAsync()
    {
        await _factory.DisposeAsync();
        SqliteConnection.ClearAllPools();
        TryDelete(_factory.DatabasePath);
        TryDelete(_factory.DatabasePath + "-wal");
        TryDelete(_factory.DatabasePath + "-shm");
    }

    private static void TryDelete(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
        catch (IOException)
        {
        }
        catch (UnauthorizedAccessException)
        {
        }
    }
}
