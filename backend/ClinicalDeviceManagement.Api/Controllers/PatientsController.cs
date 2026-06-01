using ClinicalDeviceManagement.Api.Data;
using ClinicalDeviceManagement.Api.DTOs;
using ClinicalDeviceManagement.Api.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace ClinicalDeviceManagement.Api.Controllers;

[ApiController]
[Route("api/patients")]
[Authorize]
[Produces("application/json")]
public class PatientsController : ControllerBase
{
    private readonly AppDbContext _db;

    public PatientsController(AppDbContext db) => _db = db;

    /// <summary>List or search patients by name/MRN.</summary>
    [HttpGet]
    [ProducesResponseType(typeof(IEnumerable<PatientDto>), StatusCodes.Status200OK)]
    public async Task<IActionResult> GetAll([FromQuery] string? search)
    {
        var query = _db.Patients.AsQueryable();

        if (!string.IsNullOrWhiteSpace(search))
        {
            var term = search.ToLower();
            query = query.Where(p =>
                p.Name.ToLower().Contains(term) ||
                p.MRN.ToLower().Contains(term));
        }

        var patients = await query
            .OrderBy(p => p.Name)
            .Select(p => ToDto(p))
            .ToListAsync();

        return Ok(patients);
    }

    /// <summary>Get a patient by ID.</summary>
    [HttpGet("{id:int}")]
    [ProducesResponseType(typeof(PatientDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> GetById(int id)
    {
        var patient = await _db.Patients.FindAsync(id);
        if (patient == null) return NotFound();
        return Ok(ToDto(patient));
    }

    /// <summary>Create a new patient record.</summary>
    [HttpPost]
    [Authorize(Roles = "Admin,Clinician")]
    [ProducesResponseType(typeof(PatientDto), StatusCodes.Status201Created)]
    [ProducesResponseType(StatusCodes.Status409Conflict)]
    public async Task<IActionResult> Create([FromBody] CreatePatientRequest request)
    {
        if (await _db.Patients.AnyAsync(p => p.MRN == request.MRN))
            return Conflict(new { message = "MRN already exists." });

        var patient = new Patient
        {
            Name        = request.Name,
            DateOfBirth = request.DateOfBirth,
            MRN         = request.MRN,
        };
        _db.Patients.Add(patient);
        await _db.SaveChangesAsync();

        return CreatedAtAction(nameof(GetById), new { id = patient.PatientId }, ToDto(patient));
    }

    /// <summary>Update a patient's details.</summary>
    [HttpPut("{id:int}")]
    [Authorize(Roles = "Admin,Clinician")]
    [ProducesResponseType(typeof(PatientDto), StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Update(int id, [FromBody] UpdatePatientRequest request)
    {
        var patient = await _db.Patients.FindAsync(id);
        if (patient == null) return NotFound();

        if (request.Name != null)            patient.Name        = request.Name;
        if (request.DateOfBirth.HasValue)    patient.DateOfBirth = request.DateOfBirth.Value;

        await _db.SaveChangesAsync();
        return Ok(ToDto(patient));
    }

    private static PatientDto ToDto(Patient p) =>
        new(p.PatientId, p.Name, p.DateOfBirth, p.MRN);
}
