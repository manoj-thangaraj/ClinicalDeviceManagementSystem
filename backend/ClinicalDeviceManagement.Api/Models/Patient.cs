using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.Models;

public class Patient
{
    public int PatientId { get; set; }

    [Required, MaxLength(200)]
    public string Name { get; set; } = string.Empty;

    public DateOnly DateOfBirth { get; set; }

    [Required, MaxLength(50)]
    public string MRN { get; set; } = string.Empty;

    public ICollection<Session> Sessions { get; set; } = new List<Session>();
}
