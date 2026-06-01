using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.Models;

public class Reading
{
    public long ReadingId { get; set; }

    public int SessionId { get; set; }
    public Session Session { get; set; } = null!;

    public DateTime Timestamp { get; set; }

    [Required, MaxLength(50)]
    public string Channel { get; set; } = string.Empty;  // ECG, SpO2, Pressure

    public double Value { get; set; }

    [MaxLength(20)]
    public string Unit { get; set; } = string.Empty;
}
