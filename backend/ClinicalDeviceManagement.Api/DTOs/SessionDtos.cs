using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.DTOs;

public record SessionDto(
    int SessionId,
    int DeviceId,
    string DeviceSerial,
    int PatientId,
    string PatientName,
    DateTime StartTime,
    DateTime? EndTime,
    bool IsActive
);

public record StartSessionRequest(
    [Required] int DeviceId,
    [Required] int PatientId
);
