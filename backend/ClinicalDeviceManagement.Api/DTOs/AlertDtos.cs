namespace ClinicalDeviceManagement.Api.DTOs;

public record AlertDto(
    int AlertId,
    int DeviceId,
    string DeviceSerial,
    string Severity,
    string Message,
    DateTime CreatedAt,
    bool Acknowledged,
    DateTime? AcknowledgedAt
);
