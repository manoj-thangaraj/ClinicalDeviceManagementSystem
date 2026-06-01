using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using ClinicalDeviceManagement.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Controllers;

[ApiController]
[Route("api/sessions")]
[Authorize]
[Produces("application/json")]
public class SessionsController : ControllerBase
{
    private readonly AppDbContext _db;

    public SessionsController(AppDbContext db) => _db = db;

    /// <summary>List all sessions, with optional filtering.</summary>
    [HttpGet]
    [ProducesResponseType(typeof(IEnumerable<SessionDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAll([FromQuery] int? deviceId, [FromQuery] int? patientId, [FromQuery] bool? active)
    {
        var query = _db.Sessions
            .Include(s => s.Device)
            .Include(s => s.Patient)
            .AsQueryable();

        if (deviceId.HasValue)  query = query.Where(s => s.DeviceId  == deviceId.Value);
        if (patientId.HasValue) query = query.Where(s => s.PatientId == patientId.Value);
        if (active.HasValue)    query = active.Value
            ? query.Where(s => s.EndTime == null)
            : query.Where(s => s.EndTime != null);

        var sessions = await query
            .OrderByDescending(s => s.StartTime)
            .Select(s => ToDto(s))
            .ToListAsync();

        return Ok(sessions);
    }

    /// <summary>Get a single session by ID.</summary>
    [HttpGet("{id:int}")]
    [ProducesResponseType(typeof(SessionDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetById(int id)
    {
        var session = await _db.Sessions
            .Include(s => s.Device)
            .Include(s => s.Patient)
            .FirstOrDefaultAsync(s => s.SessionId == id);

        if (session == null) return NotFound();
        return Ok(ToDto(session));
    }

    /// <summary>Start a new monitoring session.</summary>
    [HttpPost("start")]
    [ProducesResponseType(typeof(SessionDto), StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Start([FromBody] StartSessionRequest request)
    {
        var device  = await _db.Devices.FindAsync(request.DeviceId);
        var patient = await _db.Patients.FindAsync(request.PatientId);

        if (device == null)  return NotFound(new { message = "Device not found." });
        if (patient == null) return NotFound(new { message = "Patient not found." });

        // Ensure device is not already in an active session
        var existing = await _db.Sessions
            .AnyAsync(s => s.DeviceId == request.DeviceId && s.EndTime == null);

        if (existing)
            return BadRequest(new { message = "Device already has an active session." });

        var session = new Session
        {
            DeviceId  = request.DeviceId,
            PatientId = request.PatientId,
            StartTime = DateTime.UtcNow,
        };

        device.Status   = DeviceStatus.Online;
        device.LastSeen = DateTime.UtcNow;

        _db.Sessions.Add(session);
        await _db.SaveChangesAsync();

        // Reload nav props for DTO mapping
        await _db.Entry(session).Reference(s => s.Device).LoadAsync();
        await _db.Entry(session).Reference(s => s.Patient).LoadAsync();

        return CreatedAtAction(nameof(GetById), new { id = session.SessionId }, ToDto(session));
    }

    /// <summary>Stop an active monitoring session.</summary>
    [HttpPost("{id:int}/stop")]
    [ProducesResponseType(typeof(SessionDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Stop(int id)
    {
        var session = await _db.Sessions
            .Include(s => s.Device)
            .Include(s => s.Patient)
            .FirstOrDefaultAsync(s => s.SessionId == id);

        if (session == null) return NotFound();
        if (session.EndTime != null) return BadRequest(new { message = "Session already stopped." });

        session.EndTime = DateTime.UtcNow;

        if (session.Device != null)
        {
            session.Device.Status   = DeviceStatus.Offline;
            session.Device.LastSeen = DateTime.UtcNow;
        }

        await _db.SaveChangesAsync();
        return Ok(ToDto(session));
    }

    private static SessionDto ToDto(Session s) => new(
        s.SessionId,
        s.DeviceId,
        s.Device?.SerialNumber ?? string.Empty,
        s.PatientId,
        s.Patient?.Name ?? string.Empty,
        s.StartTime,
        s.EndTime,
        s.IsActive
    );
}
