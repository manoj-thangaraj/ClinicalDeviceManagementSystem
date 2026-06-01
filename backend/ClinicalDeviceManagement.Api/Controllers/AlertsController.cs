using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Controllers;

[ApiController]
[Route("api/alerts")]
[Authorize]
[Produces("application/json")]
public class AlertsController : ControllerBase
{
    private readonly AppDbContext _db;

    public AlertsController(AppDbContext db) => _db = db;

    /// <summary>Get active and/or acknowledged alerts, optionally filtered by device.</summary>
    [HttpGet]
    [ProducesResponseType(typeof(IEnumerable<AlertDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAll(
        [FromQuery] bool? acknowledged,
        [FromQuery] int? deviceId)
    {
        var query = _db.Alerts
            .Include(a => a.Device)
            .AsQueryable();

        if (acknowledged.HasValue) query = query.Where(a => a.Acknowledged == acknowledged.Value);
        if (deviceId.HasValue)     query = query.Where(a => a.DeviceId == deviceId.Value);

        var alerts = await query
            .OrderByDescending(a => a.CreatedAt)
            .Select(a => ToDto(a))
            .ToListAsync();

        return Ok(alerts);
    }

    /// <summary>Acknowledge an alert.</summary>
    [HttpPost("{id:int}/acknowledge")]
    [ProducesResponseType(typeof(AlertDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Acknowledge(int id)
    {
        var alert = await _db.Alerts
            .Include(a => a.Device)
            .FirstOrDefaultAsync(a => a.AlertId == id);

        if (alert == null) return NotFound();

        alert.Acknowledged   = true;
        alert.AcknowledgedAt = DateTime.UtcNow;

        await _db.SaveChangesAsync();
        return Ok(ToDto(alert));
    }

    private static AlertDto ToDto(Models.Alert a) => new(
        a.AlertId,
        a.DeviceId,
        a.Device?.SerialNumber ?? string.Empty,
        a.Severity.ToString(),
        a.Message,
        a.CreatedAt,
        a.Acknowledged,
        a.AcknowledgedAt
    );
}
