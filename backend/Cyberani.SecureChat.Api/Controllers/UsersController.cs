using Cyberani.SecureChat.Api.Dtos;
using Cyberani.SecureChat.Api.Security;
using Cyberani.SecureChat.Api.Services;
using Microsoft.AspNetCore.Mvc;

namespace Cyberani.SecureChat.Api.Controllers;

[ApiController]
[Route("users")]
public sealed class UsersController(PublicKeyService publicKeyService) : ControllerBase
{
    [HttpPost("public-key")]
    [ProducesResponseType<PublicKeyResponse>(StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<ActionResult<PublicKeyResponse>> RegisterPublicKey(
        [FromBody] RegisterPublicKeyRequest request,
        CancellationToken cancellationToken)
    {
        var created = await publicKeyService.RegisterAsync(User.GetUserId(), request, cancellationToken);
        return StatusCode(StatusCodes.Status201Created, created);
    }

    [HttpGet("peers")]
    [ProducesResponseType<IReadOnlyList<PeerResponse>>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    public async Task<ActionResult<IReadOnlyList<PeerResponse>>> ListPeers(CancellationToken cancellationToken)
    {
        var peers = await publicKeyService.ListPeersAsync(User.GetUserId(), cancellationToken);
        return Ok(peers);
    }

    [HttpGet("{id:guid}/public-key")]
    [ProducesResponseType<PublicKeyResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status401Unauthorized)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<ActionResult<PublicKeyResponse>> GetPublicKey(Guid id, CancellationToken cancellationToken)
    {
        var key = await publicKeyService.GetAsync(id, cancellationToken);
        return Ok(key);
    }
}
