using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using ClinicalDeviceManagement.Api.Models;
using ClinicalDeviceManagement.Api.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Controllers;

[ApiController]
[Route("api/devices")]
[Authorize]
[Produces("application/json")]
public class DevicesController : ControllerBase
{
    private readonly AppDbContext    _db;
    private readonly SimulationState _simState;

    public DevicesController(AppDbContext db, SimulationState simState)
    {
        _db       = db;
        _simState = simState;
    }

    /// <summary>List all devices, optionally filtered by status.</summary>
    [HttpGet]
    [ProducesResponseType(typeof(IEnumerable<DeviceDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAll([FromQuery] DeviceStatus? status)
    {
        var query = _db.Devices.AsQueryable();
        if (status.HasValue) query = query.Where(d => d.Status == status.Value);

        var devices = await query
            .OrderBy(d => d.SerialNumber)
            .Select(d => ToDto(d))
            .ToListAsync();

        return Ok(devices);
    }

    /// <summary>Get a single device by ID.</summary>
    [HttpGet("{id:int}")]
    [ProducesResponseType(typeof(DeviceDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetById(int id)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound();
        return Ok(ToDto(device));
    }

    /// <summary>Create a new device.</summary>
    [HttpPost]
    [Authorize(Roles = "Admin,Tech")]
    [ProducesResponseType(typeof(DeviceDto), StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<IActionResult> Create([FromBody] CreateDeviceRequest request)
    {
        if (await _db.Devices.AnyAsync(d => d.SerialNumber == request.SerialNumber))
            return Conflict(new { message = "Serial number already exists." });

        var device = new Device
        {
            SerialNumber    = request.SerialNumber,
            Model           = request.Model,
            CalibrationDate = request.CalibrationDate,
            Status          = DeviceStatus.Offline,
        };
        _db.Devices.Add(device);
        await _db.SaveChangesAsync();

        return CreatedAtAction(nameof(GetById), new { id = device.DeviceId }, ToDto(device));
    }

    /// <summary>Update device fields.</summary>
    [HttpPut("{id:int}")]
    [Authorize(Roles = "Admin,Tech")]
    [ProducesResponseType(typeof(DeviceDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Update(int id, [FromBody] UpdateDeviceRequest request)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound();

        if (request.Model != null)           device.Model           = request.Model;
        if (request.Status.HasValue)         device.Status          = request.Status.Value;
        if (request.CalibrationDate.HasValue) device.CalibrationDate = request.CalibrationDate.Value;

        await _db.SaveChangesAsync();
        return Ok(ToDto(device));
    }

    /// <summary>Delete a device.</summary>
    [HttpDelete("{id:int}")]
    [Authorize(Roles = "Admin")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Delete(int id)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound();

        _db.Devices.Remove(device);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    /// <summary>Get the latest telemetry snapshot for a device.</summary>
    [HttpGet("{id:int}/health")]
    [ProducesResponseType(typeof(DeviceHealthDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetHealth(int id)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound();

        // Latest reading per channel from the most recent active/completed session
        var latestSession = await _db.Sessions
            .Where(s => s.DeviceId == id)
            .OrderByDescending(s => s.StartTime)
            .FirstOrDefaultAsync();

        var latestReadings = new List<LatestChannelReading>();
        if (latestSession != null)
        {
            latestReadings = await _db.Readings
                .Where(r => r.SessionId == latestSession.SessionId)
                .GroupBy(r => r.Channel)
                .Select(g => new LatestChannelReading(
                    g.Key,
                    g.OrderByDescending(r => r.Timestamp).First().Value,
                    g.OrderByDescending(r => r.Timestamp).First().Unit,
                    g.OrderByDescending(r => r.Timestamp).First().Timestamp
                ))
                .ToListAsync();
        }

        return Ok(new DeviceHealthDto(
            device.DeviceId,
            device.SerialNumber,
            device.Status.ToString(),
            device.LastSeen,
            latestReadings
        ));
    }

    // ── Simulation endpoints ──────────────────────────────────────────────────

    /// <summary>
    /// Assignment-spec endpoint: emit synthetic telemetry for the demo.
    /// POST body is optional. Omit action (or set "start") to start simulation;
    /// set action "stop" to stop it. Delegates to SimulateStart / SimulateStop.
    /// </summary>
    [HttpPost("{id:int}/simulate")]
    [Authorize(Roles = "Admin,Tech,Clinician")]
    [ProducesResponseType(typeof(SimulateStartResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(typeof(object), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Simulate(int id, [FromBody] SimulateRequest? request)
    {
        var action = request?.Action?.Trim().ToLowerInvariant() ?? "start";
        return action switch
        {
            "stop"  => await SimulateStop(id),
            _       => await SimulateStart(id, new SimulateStartRequest(request?.PatientId)),
        };
    }

    /// <summary>
    /// Start synthetic telemetry simulation for a device.
    /// Creates a new monitoring session (patient 1 by default if none specified),
    /// then begins emitting ECG, SpO2, and Pressure readings every 100 ms via SignalR.
    /// </summary>
    [HttpPost("{id:int}/simulate/start")]
    [Authorize(Roles = "Admin,Tech,Clinician")]
    [ProducesResponseType(typeof(SimulateStartResponse), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> SimulateStart(int id, [FromBody] SimulateStartRequest? request)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound(new { message = "Device not found." });

        if (_simState.IsRunning(id))
            return BadRequest(new { message = "Simulation already running for this device." });

        // Resolve patient — use provided ID or fall back to first seeded patient
        int patientId = request?.PatientId ?? 0;
        if (patientId == 0)
        {
            var firstPatient = await _db.Patients.OrderBy(p => p.PatientId).FirstOrDefaultAsync();
            if (firstPatient == null)
                return BadRequest(new { message = "No patients found. Create a patient first." });
            patientId = firstPatient.PatientId;
        }
        else if (!await _db.Patients.AnyAsync(p => p.PatientId == patientId))
        {
            return NotFound(new { message = "Patient not found." });
        }

        // End any existing active session for this device
        var existingSession = await _db.Sessions
            .FirstOrDefaultAsync(s => s.DeviceId == id && s.EndTime == null);
        if (existingSession != null)
        {
            existingSession.EndTime = DateTime.UtcNow;
            await _db.SaveChangesAsync();
        }

        // Create a new session
        var session = new Session
        {
            DeviceId  = id,
            PatientId = patientId,
            StartTime = DateTime.UtcNow,
        };
        _db.Sessions.Add(session);

        device.Status   = DeviceStatus.Online;
        device.LastSeen = DateTime.UtcNow;

        await _db.SaveChangesAsync();

        // Register in simulation state — the BackgroundService will pick it up
        var cts = new CancellationTokenSource();
        _simState.TryStart(id, session.SessionId, cts);

        return Ok(new SimulateStartResponse(id, session.SessionId, "Simulation started."));
    }

    /// <summary>
    /// Stop synthetic telemetry simulation for a device and close the session.
    /// </summary>
    [HttpPost("{id:int}/simulate/stop")]
    [Authorize(Roles = "Admin,Tech,Clinician")]
    [ProducesResponseType(typeof(object), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> SimulateStop(int id)
    {
        var device = await _db.Devices.FindAsync(id);
        if (device == null) return NotFound(new { message = "Device not found." });

        if (!_simState.TryStop(id, out var sessionId))
            return BadRequest(new { message = "No simulation running for this device." });

        // Close the session
        var session = await _db.Sessions.FindAsync(sessionId);
        if (session != null)
        {
            session.EndTime = DateTime.UtcNow;
        }

        device.Status   = DeviceStatus.Offline;
        device.LastSeen = DateTime.UtcNow;

        await _db.SaveChangesAsync();

        return Ok(new { message = "Simulation stopped.", deviceId = id, sessionId });
    }

    private static DeviceDto ToDto(Device d) => new(
        d.DeviceId,
        d.SerialNumber,
        d.Model,
        d.Status.ToString(),
        d.LastSeen,
        d.CalibrationDate
    );
}
