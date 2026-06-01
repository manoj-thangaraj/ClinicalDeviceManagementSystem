using ClinicalDeviceManagement.Api.Models;

namespace ClinicalDeviceManagement.Api.Data;

public static class SeedData
{
    public static async Task SeedAsync(AppDbContext db)
    {
        if (db.Users.Any()) return; // Already seeded

        // Users
        var users = new[]
        {
            new User { Username = "admin",     PasswordHash = BCrypt.Net.BCrypt.HashPassword("Admin@123"),     Role = UserRole.Admin },
            new User { Username = "clinician", PasswordHash = BCrypt.Net.BCrypt.HashPassword("Clinician@123"), Role = UserRole.Clinician },
            new User { Username = "tech",      PasswordHash = BCrypt.Net.BCrypt.HashPassword("Tech@123"),      Role = UserRole.Tech },
        };
        db.Users.AddRange(users);

        // Devices
        var devices = new[]
        {
            new Device { SerialNumber = "SN-ECG-001",  Model = "CardioTrack 3000",  Status = DeviceStatus.Online,       LastSeen = DateTime.UtcNow, CalibrationDate = DateTime.UtcNow.AddDays(-30) },
            new Device { SerialNumber = "SN-SPO-002",  Model = "PulseOx Pro 200",   Status = DeviceStatus.Online,       LastSeen = DateTime.UtcNow, CalibrationDate = DateTime.UtcNow.AddDays(-15) },
            new Device { SerialNumber = "SN-BP-003",   Model = "PressureMate 500",  Status = DeviceStatus.Offline,      LastSeen = DateTime.UtcNow.AddHours(-2) },
            new Device { SerialNumber = "SN-MULTI-004",Model = "VitalStation 1000", Status = DeviceStatus.Alert,        LastSeen = DateTime.UtcNow, CalibrationDate = DateTime.UtcNow.AddDays(-7) },
            new Device { SerialNumber = "SN-ECG-005",  Model = "CardioTrack 3000",  Status = DeviceStatus.Maintenance,  CalibrationDate = DateTime.UtcNow.AddDays(3) },
        };
        db.Devices.AddRange(devices);

        // Patients (synthetic only — no real data)
        var patients = new[]
        {
            new Patient { Name = "Alex Morgan",    DateOfBirth = new DateOnly(1975, 3, 14), MRN = "MRN-10001" },
            new Patient { Name = "Jordan Taylor",  DateOfBirth = new DateOnly(1988, 7, 22), MRN = "MRN-10002" },
            new Patient { Name = "Casey Rivera",   DateOfBirth = new DateOnly(1962, 11, 5), MRN = "MRN-10003" },
            new Patient { Name = "Riley Chen",     DateOfBirth = new DateOnly(1995, 1, 30), MRN = "MRN-10004" },
            new Patient { Name = "Dana Williams",  DateOfBirth = new DateOnly(1980, 9, 18), MRN = "MRN-10005" },
        };
        db.Patients.AddRange(patients);

        await db.SaveChangesAsync();
    }
}
