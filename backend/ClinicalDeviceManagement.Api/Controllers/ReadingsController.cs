using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using ClinicalDeviceManagement.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Controllers;

[ApiController]
[Route("api/readings")]
[Authorize]
[Produces("application/json")]
public class ReadingsController : ControllerBase
{
    private readonly AppDbContext _db;

    public ReadingsController(AppDbContext db) => _db = db;

    /// <summary>Ingest a batch of readings for a session.</summary>
    [HttpPost("batch")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> IngestBatch([FromBody] BatchReadingsRequest request)
    {
        var session = await _db.Sessions.FindAsync(request.SessionId);
        if (session == null) return NotFound(new { message = "Session not found." });

        var readings = request.Readings.Select(r => new Reading
        {
            SessionId = request.SessionId,
            Timestamp = r.Timestamp,
            Channel   = r.Channel,
            Value     = r.Value,
            Unit      = r.Unit,
        }).ToList();

        _db.Readings.AddRange(readings);
        await _db.SaveChangesAsync();

        return NoContent();
    }

    /// <summary>Get historical readings for a session with optional time-range and channel filters.</summary>
    [HttpGet("{sessionId:int}")]
    [ProducesResponseType(typeof(IEnumerable<ReadingDto>), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetBySession(
        int sessionId,
        [FromQuery] DateTime? from,
        [FromQuery] DateTime? to,
        [FromQuery] string? channel,
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = 1000)
    {
        if (!await _db.Sessions.AnyAsync(s => s.SessionId == sessionId))
            return NotFound(new { message = "Session not found." });

        var query = _db.Readings
            .Where(r => r.SessionId == sessionId)
            .AsQueryable();

        if (from.HasValue)                       query = query.Where(r => r.Timestamp >= from.Value);
        if (to.HasValue)                         query = query.Where(r => r.Timestamp <= to.Value);
        if (!string.IsNullOrWhiteSpace(channel)) query = query.Where(r => r.Channel == channel);

        var readings = await query
            .OrderBy(r => r.Timestamp)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .Select(r => new ReadingDto(r.ReadingId, r.SessionId, r.Timestamp, r.Channel, r.Value, r.Unit))
            .ToListAsync();

        return Ok(readings);
    }
}
