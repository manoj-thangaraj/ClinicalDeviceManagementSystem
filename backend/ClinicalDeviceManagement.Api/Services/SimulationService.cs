using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using ClinicalDeviceManagement.Api.Hubs;
using ClinicalDeviceManagement.Api.Models;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Services;

/// <summary>
/// Hosted background service.  Watches SimulationState for active devices and
/// runs a per-device async loop generating waveform readings every 100 ms.
///
/// Design notes:
///   • DbContext is scoped — we create a fresh scope per device loop tick batch.
///   • Readings are written in batches of ~10 (1 s worth) to reduce DB round-trips.
///   • Alert deduplication: a new alert for the same channel on the same device is
///     only raised if no un-acknowledged alert for that channel already exists.
/// </summary>
public sealed class SimulationService : BackgroundService
{
    private const int TickMs         = 100;  // reading interval
    private const int DbBatchSize    = 10;   // readings per DB write
    private const int AlertCooldownS = 30;   // seconds between repeat alerts per channel

    /// <summary>
    /// Devices that will breach alert thresholds during simulation.
    /// Device IDs match seed order: 1=SN-ECG-001, 2=SN-SPO-002, 3=SN-BP-003,
    /// 4=SN-MULTI-004, 5=SN-ECG-005.
    /// Alerting: device 2 (PulseOx Pro 200) and device 4 (VitalStation 1000).
    /// </summary>
    private static readonly HashSet<int> AlertingDeviceIds = [2, 4];

    private readonly IServiceScopeFactory     _scopeFactory;
    private readonly IHubContext<TelemetryHub> _hub;
    private readonly SimulationState          _state;
    private readonly ILogger<SimulationService> _logger;

    // Per (deviceId, channel) → last alert time, to avoid alert storms
    private readonly Dictionary<(int, string), DateTime> _lastAlertTime = new();

    public SimulationService(
        IServiceScopeFactory      scopeFactory,
        IHubContext<TelemetryHub> hub,
        SimulationState           state,
        ILogger<SimulationService> logger)
    {
        _scopeFactory = scopeFactory;
        _hub          = hub;
        _state        = state;
        _logger       = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("SimulationService started.");

        // Main loop: poll for newly started devices
        while (!stoppingToken.IsCancellationRequested)
        {
            foreach (var deviceId in _state.ActiveDeviceIds)
            {
                if (!_state.TryGetSession(deviceId, out var sessionId)) continue;

                // Each active device gets its own fire-and-forget task
                _ = RunDeviceLoopAsync(deviceId, sessionId, stoppingToken);
            }

            // Poll interval: 500 ms is fine since device loops are self-sustaining
            await Task.Delay(500, stoppingToken);
        }

        _logger.LogInformation("SimulationService stopped.");
    }

    // ── Per-device simulation loop ────────────────────────────────────────────

    private async Task RunDeviceLoopAsync(int deviceId, int sessionId, CancellationToken hostToken)
    {
        if (!_state.TryGetSession(deviceId, out _)) return; // already stopped

        var rng       = new Random();
        var startTime = DateTime.UtcNow;
        var batch     = new List<Reading>(DbBatchSize);
        int tickCount = 0;
        var profile   = AlertingDeviceIds.Contains(deviceId)
                            ? WaveformGenerator.DeviceProfile.Alerting
                            : WaveformGenerator.DeviceProfile.Normal;

        _logger.LogInformation(
            "Simulation loop started — device {DeviceId}, session {SessionId}, profile {Profile}.",
            deviceId, sessionId, profile);

        // Device-local CTS: cancelled when /simulate/stop is called
        // We combine it with the host cancellation token
        while (_state.TryGetSession(deviceId, out _) && !hostToken.IsCancellationRequested)
        {
            var elapsed = (DateTime.UtcNow - startTime).TotalSeconds;
            var now     = DateTime.UtcNow;

            // Generate one sample per channel using the device's profile
            var samples = new[]
            {
                ("ECG",      WaveformGenerator.Ecg(elapsed, rng, profile),      "mV"),
                ("SpO2",     WaveformGenerator.SpO2(elapsed, rng, profile),     "%"),
                ("Pressure", WaveformGenerator.Pressure(elapsed, rng, profile), "mmHg"),
            };

            foreach (var (channel, value, unit) in samples)
            {
                var reading = new Reading
                {
                    SessionId = sessionId,
                    Timestamp = now,
                    Channel   = channel,
                    Value     = value,
                    Unit      = unit,
                };
                batch.Add(reading);

                // Broadcast to SignalR subscribers immediately (don't wait for DB batch)
                var readingDto = new ReadingDto(0, sessionId, now, channel, value, unit);
                await _hub.Clients
                    .Group(TelemetryHub.SessionGroup(sessionId))
                    .SendAsync("ReceiveReading", readingDto, hostToken);
                await _hub.Clients
                    .Group(TelemetryHub.DeviceGroup(deviceId))
                    .SendAsync("ReceiveReading", readingDto, hostToken);

                // Threshold check
                await MaybeRaiseAlertAsync(deviceId, sessionId, channel, value, unit, now, hostToken);
            }

            tickCount++;

            // Flush batch to DB every DbBatchSize ticks
            if (tickCount % DbBatchSize == 0 && batch.Count > 0)
            {
                await PersistBatchAsync(deviceId, batch, hostToken);
                batch.Clear();
            }

            await Task.Delay(TickMs, hostToken);
        }

        // Flush remaining
        if (batch.Count > 0)
            await PersistBatchAsync(deviceId, batch, CancellationToken.None);

        _logger.LogInformation("Simulation loop ended — device {DeviceId}.", deviceId);
    }

    // ── Persist readings batch ────────────────────────────────────────────────

    private async Task PersistBatchAsync(int deviceId, List<Reading> batch, CancellationToken ct)
    {
        try
        {
            await using var scope = _scopeFactory.CreateAsyncScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            db.Readings.AddRange(batch);

            // Update device LastSeen
            var device = await db.Devices.FindAsync(new object[] { deviceId }, ct);
            if (device != null) device.LastSeen = DateTime.UtcNow;

            await db.SaveChangesAsync(ct);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            _logger.LogError(ex, "Failed to persist readings batch for device {DeviceId}.", deviceId);
        }
    }

    // ── Alert generation ──────────────────────────────────────────────────────

    private async Task MaybeRaiseAlertAsync(
        int deviceId, int sessionId, string channel, double value, string unit,
        DateTime now, CancellationToken ct)
    {
        var breach = WaveformGenerator.CheckThreshold(channel, value);
        if (breach == null) return;

        var key = (deviceId, channel);
        if (_lastAlertTime.TryGetValue(key, out var last) &&
            (now - last).TotalSeconds < AlertCooldownS)
            return; // still in cooldown

        _lastAlertTime[key] = now;

        // ── Always broadcast the real-time alert via SignalR ─────────────────
        // This is decoupled from the DB write so the Device Monitor always
        // shows the banner, even when a duplicate DB record already exists.
        var alertDto = new AlertDto(
            AlertId:        0,   // ephemeral — not persisted yet; DB id filled below
            DeviceId:       deviceId,
            DeviceSerial:   string.Empty,
            Severity:       breach.Severity.ToString(),
            Message:        breach.Message,
            CreatedAt:      now,
            Acknowledged:   false,
            AcknowledgedAt: null
        );

        await _hub.Clients
            .Group(TelemetryHub.DeviceGroup(deviceId))
            .SendAsync("ReceiveAlert", alertDto, ct);

        _logger.LogWarning("Alert raised — device {DeviceId} channel {Channel}: {Message}",
            deviceId, channel, breach.Message);

        // ── Persist to DB only when no unacknowledged record already exists ──
        try
        {
            await using var scope = _scopeFactory.CreateAsyncScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();

            bool duplicate = await db.Alerts.AnyAsync(
                a => a.DeviceId == deviceId && a.Message.Contains(channel) && !a.Acknowledged,
                ct);
            if (duplicate) return;

            var alert = new Alert
            {
                DeviceId  = deviceId,
                Severity  = breach.Severity,
                Message   = breach.Message,
                CreatedAt = now,
            };

            // Flip device status to Alert for Critical/Warning
            var device = await db.Devices.FindAsync(new object[] { deviceId }, ct);
            if (device != null && breach.Severity >= AlertSeverity.Warning)
                device.Status = DeviceStatus.Alert;

            db.Alerts.Add(alert);
            await db.SaveChangesAsync(ct);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            _logger.LogError(ex, "Failed to persist alert for device {DeviceId} channel {Channel}.", deviceId, channel);
        }
    }
}
