using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.Models;

public enum DeviceStatus { Online, Offline, Alert, Maintenance }

public class Device
{
    public int DeviceId { get; set; }

    [Required, MaxLength(100)]
    public string SerialNumber { get; set; } = string.Empty;

    [Required, MaxLength(200)]
    public string Model { get; set; } = string.Empty;

    public DeviceStatus Status { get; set; } = DeviceStatus.Offline;

    public DateTime? LastSeen { get; set; }

    public DateTime? CalibrationDate { get; set; }

    public ICollection<Session> Sessions { get; set; } = new List<Session>();
    public ICollection<Alert> Alerts { get; set; } = new List<Alert>();
}
