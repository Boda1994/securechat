using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Security;
using Cyberani.SecureChat.Api.Services;
using Microsoft.AspNetCore.Mvc;

namespace Cyberani.SecureChat.Api.Controllers;

[ApiController]
[Route("messages")]
public sealed class MessagesController(MessageService messageService) : ControllerBase
{
    [HttpPost]
    [ProducesResponseType<MessageResponse>(StatusCodes.Status201Created)]
    [ProducesResponseType<MessageResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<ActionResult<MessageResponse>> Send(
        [FromBody] SendMessageRequest request,
        CancellationToken cancellationToken)
    {
        var result = await messageService.SendAsync(User.GetUserId(), request, cancellationToken);
        return result.Created
            ? StatusCode(StatusCodes.Status201Created, result.Message)
            : Ok(result.Message);
    }

    [HttpGet]
    [ProducesResponseType<IReadOnlyList<MessageResponse>>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<IReadOnlyList<MessageResponse>>> Get(
        [FromQuery(Name = "with")] Guid? withUserId,
        [FromQuery] int? limit,
        CancellationToken cancellationToken)
    {
        var messages = await messageService.ListAsync(User.GetUserId(), withUserId, limit ?? 50, cancellationToken);
        return Ok(messages);
    }
}
