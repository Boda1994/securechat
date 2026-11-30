using System.Threading.RateLimiting;
using Cyberani.SecureChat.Api.Configuration;
using Cyberani.SecureChat.Api.Data;
using Cyberani.SecureChat.Api.Entities;
using Cyberani.SecureChat.Api.Security;
using Cyberani.SecureChat.Api.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Infrastructure;

public static class SecureChatServiceCollectionExtensions
{
    public static IServiceCollection AddSecureChat(this IServiceCollection services, IConfiguration configuration)
    {
        services.AddOptions<JwtOptions>().Bind(configuration.GetSection(JwtOptions.SectionName));
        services.AddOptions<DemoUserOptions>().Bind(configuration.GetSection(DemoUserOptions.SectionName));
        services.AddOptions<LoginRateLimitOptions>().Bind(configuration.GetSection(LoginRateLimitOptions.SectionName));

        services.AddSingleton<ISqliteConnectionStringSource, ConfigurationSqliteConnectionStringSource>();
        services.AddDbContext<AppDbContext>((provider, options) =>
        {
            var connectionString = provider.GetRequiredService<ISqliteConnectionStringSource>().ConnectionString;
            options.UseSqlite(connectionString);
            options.EnableSensitiveDataLogging(false);
            options.EnableDetailedErrors(false);
        });

        services.AddSingleton<IPasswordHasher<User>, PasswordHasher<User>>();
        services.AddSingleton<JwtTokenService>();
        services.AddScoped<TokenRevocationService>();
        services.AddScoped<AuthService>();
        services.AddScoped<PublicKeyService>();
        services.AddScoped<MessageService>();
        services.AddScoped<DemoUserSeeder>();
        services.AddHostedService<DatabaseInitializer>();

        services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
            .AddJwtBearer();
        services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
            .Configure<Microsoft.Extensions.Options.IOptions<JwtOptions>>(JwtBearerConfigurator.Configure);

        services.AddAuthorization(options =>
        {
            options.FallbackPolicy = new AuthorizationPolicyBuilder()
                .RequireAuthenticatedUser()
                .Build();
        });

        services.AddRateLimiter(limiter =>
        {
            limiter.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            limiter.OnRejected = async (context, _) =>
            {
                context.HttpContext.Response.Headers.RetryAfter = "60";
                if (context.HttpContext.Response.HasStarted)
                {
                    return;
                }

                await ProblemResponses.WriteAsync(
                    context.HttpContext,
                    StatusCodes.Status429TooManyRequests,
                    "rate_limited",
                    "Too many login attempts. Try again later.");
            };

            limiter.AddPolicy(LoginRateLimitOptions.PolicyName, httpContext =>
            {
                var permitLimit = httpContext.RequestServices
                    .GetRequiredService<Microsoft.Extensions.Options.IOptions<LoginRateLimitOptions>>()
                    .Value.PermitLimit;

                return RateLimitPartition.GetFixedWindowLimiter(
                    httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                    _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = permitLimit,
                        Window = LoginRateLimitOptions.Window,
                        QueueLimit = 0,
                        AutoReplenishment = true
                    });
            });
        });

        return services;
    }
}
