using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.Models;

public enum AlertSeverity { Info, Warning, Critical }

public class Alert
{
    public int AlertId { get; set; }

    public int DeviceId { get; set; }
    public Device Device { get; set; } = null!;

    public AlertSeverity Severity { get; set; }

    [Required, MaxLength(500)]
    public string Message { get; set; } = string.Empty;

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    public bool Acknowledged { get; set; } = false;
    public DateTime? AcknowledgedAt { get; set; }
}
