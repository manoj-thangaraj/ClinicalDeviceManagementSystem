using ClinicalDeviceManagement.Api.Models;
using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.DTOs;

public record DeviceDto(
    int DeviceId,
    string SerialNumber,
    string Model,
    string Status,
    DateTime? LastSeen,
    DateTime? CalibrationDate
);

public record CreateDeviceRequest(
    [Required, MaxLength(100)] string SerialNumber,
    [Required, MaxLength(200)] string Model,
    DateTime? CalibrationDate
);

public record UpdateDeviceRequest(
    [MaxLength(200)] string? Model,
    DeviceStatus? Status,
    DateTime? CalibrationDate
);

public record DeviceHealthDto(
    int DeviceId,
    string SerialNumber,
    string Status,
    DateTime? LastSeen,
    IEnumerable<LatestChannelReading> LatestReadings
);

public record LatestChannelReading(string Channel, double Value, string Unit, DateTime Timestamp);

public record SimulateStartRequest(int? PatientId);

public record SimulateStartResponse(int DeviceId, int SessionId, string Message);

/// <summary>Body for POST /api/devices/{id}/simulate (assignment-spec endpoint).</summary>
/// <param name="Action">"start" (default) or "stop"</param>
/// <param name="PatientId">Optional patient to associate when starting.</param>
public record SimulateRequest(string? Action, int? PatientId);
