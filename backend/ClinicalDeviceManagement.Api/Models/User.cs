using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.Models;

public enum UserRole { Admin, Clinician, Tech }

public class User
{
    public int UserId { get; set; }

    [Required, MaxLength(100)]
    public string Username { get; set; } = string.Empty;

    [Required]
    public string PasswordHash { get; set; } = string.Empty;

    public UserRole Role { get; set; } = UserRole.Clinician;

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
