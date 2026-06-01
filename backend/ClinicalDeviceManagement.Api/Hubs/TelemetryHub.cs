using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;

namespace ClinicalDeviceManagement.Api.Hubs;

/// <summary>
/// Clients call SubscribeDevice / SubscribeSession to join a group.
/// Server broadcasts ReceiveReading and ReceiveAlert to group members.
/// </summary>
[Authorize]
public class TelemetryHub : Hub
{
    // Group name conventions
    public static string DeviceGroup(int deviceId)   => $"device-{deviceId}";
    public static string SessionGroup(int sessionId) => $"session-{sessionId}";

    public async Task SubscribeDevice(int deviceId)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, DeviceGroup(deviceId));
    }

    public async Task UnsubscribeDevice(int deviceId)
    {
        await Groups.RemoveFromGroupAsync(Context.ConnectionId, DeviceGroup(deviceId));
    }

    public async Task SubscribeSession(int sessionId)
    {
        await Groups.AddToGroupAsync(Context.ConnectionId, SessionGroup(sessionId));
    }

    public async Task UnsubscribeSession(int sessionId)
    {
        await Groups.RemoveFromGroupAsync(Context.ConnectionId, SessionGroup(sessionId));
    }

    public override async Task OnDisconnectedAsync(Exception? exception)
    {
        // Groups are cleaned up automatically by SignalR on disconnect
        await base.OnDisconnectedAsync(exception);
    }
}
