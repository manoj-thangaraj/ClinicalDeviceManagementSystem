using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.DTOs;

public record PatientDto(
    int PatientId,
    string Name,
    DateOnly DateOfBirth,
    string MRN
);

public record CreatePatientRequest(
    [Required, MaxLength(200)] string Name,
    DateOnly DateOfBirth,
    [Required, MaxLength(50)] string MRN
);

public record UpdatePatientRequest(
    [MaxLength(200)] string? Name,
    DateOnly? DateOfBirth
);
