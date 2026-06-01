using ClinicalDeviceManagement.Api.Models;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Data;

public class AppDbContext : DbContext
{
    public AppDbContext(DbContextOptions<AppDbContext> options) : base(options) { }

    public DbSet<Device> Devices => Set<Device>();
    public DbSet<Patient> Patients => Set<Patient>();
    public DbSet<Session> Sessions => Set<Session>();
    public DbSet<Reading> Readings => Set<Reading>();
    public DbSet<Alert> Alerts => Set<Alert>();
    public DbSet<User> Users => Set<User>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Device>(e =>
        {
            e.HasIndex(d => d.SerialNumber).IsUnique();
            e.Property(d => d.Status).HasConversion<string>();
        });

        modelBuilder.Entity<Patient>(e =>
        {
            e.HasIndex(p => p.MRN).IsUnique();
        });

        modelBuilder.Entity<Session>(e =>
        {
            e.HasOne(s => s.Device)
             .WithMany(d => d.Sessions)
             .HasForeignKey(s => s.DeviceId)
             .OnDelete(DeleteBehavior.Restrict);

            e.HasOne(s => s.Patient)
             .WithMany(p => p.Sessions)
             .HasForeignKey(s => s.PatientId)
             .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<Reading>(e =>
        {
            e.HasOne(r => r.Session)
             .WithMany(s => s.Readings)
             .HasForeignKey(r => r.SessionId)
             .OnDelete(DeleteBehavior.Cascade);

            // Covering index for time-range queries per session
            e.HasIndex(r => new { r.SessionId, r.Timestamp });
            e.HasIndex(r => new { r.SessionId, r.Channel, r.Timestamp });
        });

        modelBuilder.Entity<Alert>(e =>
        {
            e.Property(a => a.Severity).HasConversion<string>();
            e.HasOne(a => a.Device)
             .WithMany(d => d.Alerts)
             .HasForeignKey(a => a.DeviceId)
             .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<User>(e =>
        {
            e.HasIndex(u => u.Username).IsUnique();
            e.Property(u => u.Role).HasConversion<string>();
        });
    }
}
