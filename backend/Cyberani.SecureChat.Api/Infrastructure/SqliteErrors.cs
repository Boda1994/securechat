using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;

namespace Cyberani.SecureChat.Api.Infrastructure;

internal static class SqliteErrors
{
    public static bool IsUniqueViolation(DbUpdateException exception)
    {
        if (exception.InnerException is not SqliteException sqlite)
        {
            return false;
        }

        return sqlite.SqliteExtendedErrorCode is 2067 or 1555
            || (sqlite.SqliteErrorCode == 19 && sqlite.Message.Contains("UNIQUE", StringComparison.OrdinalIgnoreCase));
    }
}
