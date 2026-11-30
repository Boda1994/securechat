namespace Cyberani.SecureChat.Api.Infrastructure;

public interface ISqliteConnectionStringSource
{
    string ConnectionString { get; }
}

internal sealed class ConfigurationSqliteConnectionStringSource(IConfiguration configuration, IHostEnvironment environment)
    : ISqliteConnectionStringSource
{
    public string ConnectionString { get; } = SqliteConnectionStringResolver.Resolve(
        environment.ContentRootPath,
        configuration.GetConnectionString("Default")
            ?? throw new InvalidOperationException("ConnectionStrings:Default is not configured."));
}
