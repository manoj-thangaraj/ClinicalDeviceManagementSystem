using System.Collections.Concurrent;

namespace ClinicalDeviceManagement.Api.Services;

/// <summary>
/// Singleton that tracks which devices are actively simulating.
/// Thread-safe: multiple HTTP requests and the BackgroundService share this.
/// </summary>
public sealed class SimulationState
{
    private readonly ConcurrentDictionary<int, ActiveSimulation> _active = new();

    public bool TryStart(int deviceId, int sessionId, CancellationTokenSource cts)
    {
        var sim = new ActiveSimulation(sessionId, cts);
        return _active.TryAdd(deviceId, sim);
    }

    public bool TryStop(int deviceId, out int sessionId)
    {
        sessionId = 0;
        if (!_active.TryRemove(deviceId, out var sim)) return false;
        sessionId = sim.SessionId;
        sim.Cts.Cancel();
        sim.Cts.Dispose();
        return true;
    }

    public bool IsRunning(int deviceId) => _active.ContainsKey(deviceId);

    public bool TryGetSession(int deviceId, out int sessionId)
    {
        sessionId = 0;
        if (!_active.TryGetValue(deviceId, out var sim)) return false;
        sessionId = sim.SessionId;
        return true;
    }

    public IReadOnlyCollection<int> ActiveDeviceIds => _active.Keys.ToArray();
}

public sealed record ActiveSimulation(int SessionId, CancellationTokenSource Cts);
