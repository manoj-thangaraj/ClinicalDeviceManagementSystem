using System.ComponentModel.DataAnnotations;

namespace ClinicalDeviceManagement.Api.DTOs;

public record ReadingDto(
    long ReadingId,
    int SessionId,
    DateTime Timestamp,
    string Channel,
    double Value,
    string Unit
);

public record BatchReadingItem(
    [Required] DateTime Timestamp,
    [Required] string Channel,
    double Value,
    [Required] string Unit
);

public record BatchReadingsRequest(
    [Required] int SessionId,
    [Required] IEnumerable<BatchReadingItem> Readings
);

public record ReadingsQueryRequest(
    DateTime? From,
    DateTime? To,
    string? Channel
);
