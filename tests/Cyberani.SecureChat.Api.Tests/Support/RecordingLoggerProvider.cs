using System.Collections.Concurrent;
using Microsoft.Extensions.Logging;

namespace Cyberani.SecureChat.Api.Tests.Support;

internal sealed class RecordingLoggerProvider : ILoggerProvider
{
    public ConcurrentQueue<string> Messages { get; } = new();

    public ILogger CreateLogger(string categoryName) => new RecordingLogger(categoryName, Messages);

    public void Dispose()
    {
    }

    private sealed class RecordingLogger(string categoryName, ConcurrentQueue<string> messages) : ILogger
    {
        public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;

        public bool IsEnabled(LogLevel logLevel) => true;

        public void Log<TState>(
            LogLevel logLevel,
            EventId eventId,
            TState state,
            Exception? exception,
            Func<TState, Exception?, string> formatter)
        {
            messages.Enqueue($"{logLevel}: {categoryName}: {formatter(state, exception)}");
            if (exception is not null)
            {
                messages.Enqueue(exception.ToString());
            }
        }
    }
}
