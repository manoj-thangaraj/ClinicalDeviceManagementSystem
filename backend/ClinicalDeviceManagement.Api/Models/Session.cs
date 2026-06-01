namespace ClinicalDeviceManagement.Api.Models;

public class Session
{
    public int SessionId { get; set; }

    public int DeviceId { get; set; }
    public Device Device { get; set; } = null!;

    public int PatientId { get; set; }
    public Patient Patient { get; set; } = null!;

    public DateTime StartTime { get; set; }
    public DateTime? EndTime { get; set; }

    public bool IsActive => EndTime == null;

    public ICollection<Reading> Readings { get; set; } = new List<Reading>();
}
