namespace Cyberani.SecureChat.Api.Exceptions;

public class AppException : Exception
{
    public AppException(int statusCode, string errorCode, string message)
        : base(message)
    {
        StatusCode = statusCode;
        ErrorCode = errorCode;
    }

    public int StatusCode { get; }

    public string ErrorCode { get; }
}

public sealed class UnauthorizedAppException : AppException
{
    public UnauthorizedAppException(string errorCode, string message)
        : base(StatusCodes.Status401Unauthorized, errorCode, message)
    {
    }
}

public sealed class NotFoundException : AppException
{
    public NotFoundException(string errorCode, string message)
        : base(StatusCodes.Status404NotFound, errorCode, message)
    {
    }
}

public sealed class ConflictException : AppException
{
    public ConflictException(string errorCode, string message)
        : base(StatusCodes.Status409Conflict, errorCode, message)
    {
    }
}

public sealed class InvalidRequestException : AppException
{
    public InvalidRequestException(string message)
        : base(StatusCodes.Status400BadRequest, "invalid_request", message)
    {
    }
}
