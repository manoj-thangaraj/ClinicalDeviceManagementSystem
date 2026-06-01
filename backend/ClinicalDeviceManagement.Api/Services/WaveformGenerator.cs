namespace ClinicalDeviceManagement.Api.Services;

/// <summary>
/// Generates realistic synthetic waveforms for ECG, SpO2, and Pressure channels.
/// All math is pure — no I/O, no dependencies.
/// </summary>
public static class WaveformGenerator
{
    // ── Device simulation profile ─────────────────────────────────────────────

    public enum DeviceProfile
    {
        /// <summary>All channels stay within safe thresholds — no alerts.</summary>
        Normal,
        /// <summary>SpO2 dips below threshold every ~20 s; Pressure peaks above threshold.</summary>
        Alerting,
    }

    // ── Thresholds that trigger alerts ────────────────────────────────────────

    public static class Thresholds
    {
        // ECG  — heart rate proxy via amplitude spike; alert on amplitude extremes
        public const double EcgLow      = -1.5;   // mV
        public const double EcgHigh     =  2.5;   // mV

        // SpO2 — oxygen saturation %
        public const double SpO2Low      = 90.0;  // %
        public const double SpO2High     = 100.0; // % (physiological ceiling, no high alert)
        public const double SpO2Critical = 85.0;  // %

        // Pressure — systolic mmHg proxy
        public const double PressureLow  = 60.0;  // mmHg
        public const double PressureHigh = 130.0; // mmHg — lowered for demo visibility
    }

    // ── ECG ───────────────────────────────────────────────────────────────────
    // Identical for both profiles — max value ~2.19 mV, safely under 2.5 mV threshold.

    public static double Ecg(double elapsedSeconds, Random rng, DeviceProfile profile = DeviceProfile.Normal)
    {
        // Slow baseline wander
        double baseline = 0.05 * Math.Sin(2 * Math.PI * 0.05 * elapsedSeconds);

        // P-wave
        double p = 0.15 * Math.Sin(2 * Math.PI * 1.2 * elapsedSeconds);

        // R-peak spike: sharp gaussian every ~0.833 s
        double rCycle = elapsedSeconds % 0.833;
        double rPeak  = 1.8 * Math.Exp(-Math.Pow((rCycle - 0.1) / 0.02, 2));

        // T-wave (delayed)
        double tCycle = elapsedSeconds % 0.833;
        double tWave  = 0.3 * Math.Exp(-Math.Pow((tCycle - 0.45) / 0.06, 2));

        // Gaussian noise (~5% of signal)
        double noise = 0.04 * (rng.NextDouble() * 2 - 1);

        return Math.Round(baseline + p + rPeak + tWave + noise, 4);
    }

    // ── SpO2 ─────────────────────────────────────────────────────────────────
    // Normal  profile: 95–99%, no desaturation events.
    // Alerting profile: periodic dip to ~86% every 20 s (triggers Warning + Critical).

    public static double SpO2(double elapsedSeconds, Random rng, DeviceProfile profile = DeviceProfile.Normal)
    {
        // Slow physiological drift ±2% around 97%
        double drift = 2.0 * Math.Sin(2 * Math.PI * 0.008 * elapsedSeconds);

        // Noise ±0.3%
        double noise = 0.3 * (rng.NextDouble() * 2 - 1);

        double desat = 0;
        if (profile == DeviceProfile.Alerting)
        {
            // Desaturation event every 20 s, lasting 6 s — dips to ~86% (Warning + Critical)
            double cycle = elapsedSeconds % 20.0;
            if (cycle < 6.0)
                desat = -9.0 * Math.Sin(Math.PI * cycle / 6.0);
        }

        double value = 97.0 + drift + desat + noise;
        return Math.Round(Math.Clamp(value, 70.0, 100.0), 1);
    }

    // ── Blood Pressure (systolic proxy) ──────────────────────────────────────
    // Normal  profile: 112–128 mmHg — safely under 130 threshold.
    // Alerting profile: 105–139 mmHg — breaches 130 on each slow-wave peak.

    public static double Pressure(double elapsedSeconds, Random rng, DeviceProfile profile = DeviceProfile.Normal)
    {
        // Respiration-coupled variation (~0.25 Hz) — same for both profiles
        double resp  = 3.0 * Math.Sin(2 * Math.PI * 0.25 * elapsedSeconds);
        double noise = 1.0 * (rng.NextDouble() * 2 - 1);

        double wave = profile == DeviceProfile.Alerting
            ? 15.0 * Math.Sin(2 * Math.PI * (1.0 / 30.0) * elapsedSeconds)  // ±15 → peaks at 135
            :  5.0 * Math.Sin(2 * Math.PI * (1.0 / 30.0) * elapsedSeconds); // ±5  → peaks at 128

        double value = 120.0 + wave + resp + noise;
        return Math.Round(Math.Clamp(value, 50.0, 200.0), 1);
    }

    // ── Alert evaluation ─────────────────────────────────────────────────────

    public record ThresholdBreach(string Channel, double Value, string Unit, Models.AlertSeverity Severity, string Message);

    public static ThresholdBreach? CheckThreshold(string channel, double value)
    {
        return channel switch
        {
            "ECG" when value > Thresholds.EcgHigh =>
                new("ECG", value, "mV", Models.AlertSeverity.Warning,
                    $"ECG amplitude high: {value:F3} mV (threshold {Thresholds.EcgHigh} mV)"),

            "ECG" when value < Thresholds.EcgLow =>
                new("ECG", value, "mV", Models.AlertSeverity.Warning,
                    $"ECG amplitude low: {value:F3} mV (threshold {Thresholds.EcgLow} mV)"),

            "SpO2" when value <= Thresholds.SpO2Critical =>
                new("SpO2", value, "%", Models.AlertSeverity.Critical,
                    $"SpO2 critically low: {value:F1}% (threshold {Thresholds.SpO2Critical}%)"),

            "SpO2" when value < Thresholds.SpO2Low =>
                new("SpO2", value, "%", Models.AlertSeverity.Warning,
                    $"SpO2 low: {value:F1}% (threshold {Thresholds.SpO2Low}%)"),

            "Pressure" when value > Thresholds.PressureHigh =>
                new("Pressure", value, "mmHg", Models.AlertSeverity.Warning,
                    $"Blood pressure high: {value:F1} mmHg (threshold {Thresholds.PressureHigh} mmHg)"),

            "Pressure" when value < Thresholds.PressureLow =>
                new("Pressure", value, "mmHg", Models.AlertSeverity.Critical,
                    $"Blood pressure critically low: {value:F1} mmHg (threshold {Thresholds.PressureLow} mmHg)"),

            _ => null
        };
    }
}
