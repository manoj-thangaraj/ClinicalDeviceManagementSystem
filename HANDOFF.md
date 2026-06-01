# Clinical Device Management System — Complete Project Handoff

**Date produced:** 2026-06-01  
**Working directory:** `/Users/manojt/Desktop/ClinicalDeviceManagementSystem`  
**This document assumes the reader has zero prior context.**

---

## 1. Assignment Overview and Completion Status

### What the assignment is

Build a full-stack Clinical Device Management System that:
- Manages medical devices (CRUD), patients (CRUD), and monitoring sessions
- Streams synthetic physiological telemetry (ECG, SpO₂, Blood Pressure) in real time via WebSocket
- Generates threshold-based clinical alerts
- Provides a Flutter app that runs on Chrome (web), Android, and macOS desktop

### Overall completion: approximately 85–87%

| Area | Status |
|---|---|
| Backend API (all endpoints) | ✅ 100% complete |
| Backend simulation & waveforms | ✅ 100% complete |
| Backend alerting pipeline | ✅ 100% complete |
| Docker / infrastructure | ✅ 100% complete |
| Flutter Login | ✅ 100% complete |
| Flutter Dashboard | ✅ 100% complete |
| Flutter Device Monitor (live charts) | ✅ 100% complete |
| Flutter Patients (list + add + edit) | ✅ 100% complete |
| Flutter Alerts screen | ✅ 100% complete |
| Flutter History & Playback | ✅ 100% complete |
| Flutter Patient → session linking in Device Monitor | ❌ Not implemented |


---

## 2. Backend Status

### 2.1 Technologies

| Technology | Version / Detail |
|---|---|
| Framework | ASP.NET Core 8 (`net8.0`) |
| ORM | Entity Framework Core 8.0.11 (code-first, SQL Server provider) |
| Database | SQL Server 2022 (Docker container, port 1433) |
| Real-time | SignalR (`Microsoft.AspNetCore.SignalR`) |
| Auth | JWT Bearer — HS256, BCrypt.Net-Next 4.0.3 for password hashing |
| API docs | Swashbuckle 6.9.0 (Swagger UI at `/swagger`) |
| Containerisation | Docker + `docker-compose.yml` |

**NuGet packages in `.csproj`:**
```
BCrypt.Net-Next 4.0.3
Microsoft.AspNetCore.Authentication.JwtBearer 8.0.11
Microsoft.AspNetCore.OpenApi 8.0.27
Microsoft.EntityFrameworkCore.Design 8.0.11
Microsoft.EntityFrameworkCore.SqlServer 8.0.11
Microsoft.EntityFrameworkCore.Tools 8.0.11
Swashbuckle.AspNetCore 6.9.0
```

### 2.2 Database Schema

All tables are created by EF Core code-first migrations. One migration exists: `20260601061340_InitialCreate`.

**Devices**
```
DeviceId        int PK auto
SerialNumber    nvarchar(100) UNIQUE NOT NULL
Model           nvarchar(200) NOT NULL
Status          nvarchar (enum stored as string: Online/Offline/Alert/Maintenance)
LastSeen        datetime2 NULL
CalibrationDate datetime2 NULL
```

**Patients**
```
PatientId   int PK auto
Name        nvarchar(200) NOT NULL
DateOfBirth date NOT NULL
MRN         nvarchar(50) UNIQUE NOT NULL
```

**Sessions**
```
SessionId  int PK auto
DeviceId   int FK → Devices (Restrict on delete)
PatientId  int FK → Patients (Restrict on delete)
StartTime  datetime2 NOT NULL
EndTime    datetime2 NULL   (null = active session)
IsActive   computed: EndTime == null
```

**Readings**
```
ReadingId  bigint PK auto
SessionId  int FK → Sessions (Cascade on delete)
Timestamp  datetime2 NOT NULL
Channel    nvarchar (ECG | SpO2 | Pressure)
Value      float NOT NULL
Unit       nvarchar (mV | % | mmHg)

Indexes:
  IX_Readings_SessionId_Timestamp        (covering for time-range queries)
  IX_Readings_SessionId_Channel_Timestamp (covering for channel+time queries)
```

**Alerts**
```
AlertId        int PK auto
DeviceId       int FK → Devices (Cascade on delete)
Severity       nvarchar (enum stored as string: Info/Warning/Critical)
Message        nvarchar(500) NOT NULL
CreatedAt      datetime2 NOT NULL
Acknowledged   bit NOT NULL default 0
AcknowledgedAt datetime2 NULL
```

**Users**
```
UserId       int PK auto
Username     nvarchar UNIQUE NOT NULL
PasswordHash nvarchar NOT NULL  (BCrypt)
Role         nvarchar (enum stored as string: Admin/Clinician/Tech)
```

**Seed data** (created on first startup if `Users` table is empty):
- 3 users: admin / Admin@123 (Admin), clinician / Clinician@123 (Clinician), tech / Tech@123 (Tech)
- 5 devices: SN-ECG-001, SN-SPO-002, SN-BP-003, SN-MULTI-004, SN-ECG-005
- 5 patients: Alex Morgan (MRN-10001), Jordan Taylor (MRN-10002), Casey Rivera (MRN-10003), Riley Chen (MRN-10004), Dana Williams (MRN-10005)

### 2.3 All Completed API Endpoints

Base URL (local development): `http://localhost:5216` (dotnet run) or `http://localhost:5000` (Docker)  
All protected endpoints require `Authorization: Bearer <JWT>` header.

**Auth**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| POST | `/api/auth/login` | Public | — | Body: `{"username":"","password":""}` → returns `{token, username, role, expiresAt}` |

**Devices**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| GET | `/api/devices` | Bearer | Any | `?status=Online\|Offline\|Alert\|Maintenance` optional |
| GET | `/api/devices/{id}` | Bearer | Any | Single device |
| POST | `/api/devices` | Bearer | Admin, Tech | Create |
| PUT | `/api/devices/{id}` | Bearer | Admin, Tech | Update model/status/calibrationDate |
| DELETE | `/api/devices/{id}` | Bearer | Admin | Delete |
| GET | `/api/devices/{id}/health` | Bearer | Any | Latest reading per channel from most-recent session |
| POST | `/api/devices/{id}/simulate` | Bearer | Admin, Tech, Clinician | Body `{"action":"start"\|"stop","patientId":N}` — triggers simulation |
| POST | `/api/devices/{id}/simulate/start` | Bearer | Admin, Tech, Clinician | Typed helper |
| POST | `/api/devices/{id}/simulate/stop` | Bearer | Admin, Tech, Clinician | Typed helper |

**Patients**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| GET | `/api/patients` | Bearer | Any | `?search=` filters name or MRN |
| GET | `/api/patients/{id}` | Bearer | Any | Single patient |
| POST | `/api/patients` | Bearer | Admin, Clinician | Body: `{name, dateOfBirth, mrn}` |
| PUT | `/api/patients/{id}` | Bearer | Admin, Clinician | Body: `{name?, dateOfBirth?}` — MRN not updatable |

**Sessions**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| GET | `/api/sessions` | Bearer | Any | `?deviceId=&patientId=&active=true\|false` |
| GET | `/api/sessions/{id}` | Bearer | Any | Single session |
| POST | `/api/sessions/start` | Bearer | Any | Body: `{deviceId, patientId}` |
| POST | `/api/sessions/{id}/stop` | Bearer | Any | Close session, set device Offline |

**Readings**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| POST | `/api/readings/batch` | Bearer | Any | Body: `{sessionId, readings:[{timestamp,channel,value,unit}]}` |
| GET | `/api/readings/{sessionId}` | Bearer | Any | `?from=&to=&channel=&page=1&pageSize=1000` |

**Alerts**

| Method | Path | Auth | Roles | Notes |
|---|---|---|---|---|
| GET | `/api/alerts` | Bearer | Any | `?acknowledged=true\|false&deviceId=` |
| POST | `/api/alerts/{id}/acknowledge` | Bearer | Any | Sets Acknowledged=true, AcknowledgedAt=now |

### 2.4 JWT Configuration

```json
{
  "Jwt": {
    "Key": "ClinicalDeviceManagement_SuperSecretKey_32chars!",
    "Issuer": "ClinicalDeviceApi",
    "Audience": "ClinicalDeviceClients",
    "ExpiryHours": "8"
  }
}
```

- Algorithm: HS256
- Expiry: 8 hours
- Token carries `sub` (userId), `unique_name` (username), `role` (Admin/Clinician/Tech)
- No refresh token mechanism — user must re-login after 8 hours

### 2.5 SignalR Implementation

**Hub class:** `ClinicalDeviceManagement.Api.Hubs.TelemetryHub`  
**URL:** `/hubs/telemetry`  
**Auth:** JWT passed as query param `?access_token=<token>` (configured in `Program.cs` `OnMessageReceived`)  
**CORS policy for hub:** `SignalRCors` — `SetIsOriginAllowed(_ => true) + AllowCredentials()`

**Group conventions:**
- Device group: `"device-{deviceId}"` — receives readings AND alerts for that device
- Session group: `"session-{sessionId}"` — receives readings for that session only

**Client → Server methods (hub methods clients can invoke):**
```
SubscribeDevice(int deviceId)     → Groups.AddToGroupAsync(..., "device-{id}")
UnsubscribeDevice(int deviceId)   → Groups.RemoveFromGroupAsync(...)
SubscribeSession(int sessionId)   → Groups.AddToGroupAsync(..., "session-{id}")
UnsubscribeSession(int sessionId) → Groups.RemoveFromGroupAsync(...)
```

**Server → Client events:**
```
ReceiveReading  → ReadingDto  — sent every 100ms per channel to device group AND session group
ReceiveAlert    → AlertDto    — sent to device group when threshold is breached (after cooldown)
```

**Note:** `DeviceStatusChanged` is mentioned in the README but is NOT currently implemented in the actual hub code. The README is slightly ahead of reality.

### 2.6 SimulationService Implementation

**File:** `Services/SimulationService.cs`  
**Type:** `BackgroundService` (registered as `IHostedService`)

**Architecture:**
- `SimulationState` (singleton `ConcurrentDictionary<int, ActiveSimulation>`) tracks which devices are actively simulating
- `SimulationService.ExecuteAsync` polls `SimulationState.ActiveDeviceIds` every 500ms
- For each active device, spawns a `RunDeviceLoopAsync` fire-and-forget task

**Known architectural bug in `ExecuteAsync`:**
The main 500ms poll loop spawns a NEW `RunDeviceLoopAsync` task for every active device on every poll tick. This means after 5 seconds, there are potentially 10 concurrent loop tasks per device. Each loop correctly exits when `TryGetSession` returns false (i.e., when stop is called), but in the interim there are multiple concurrent generators for the same device. This does not break correctness (all loops exit on stop) but wastes CPU and produces slightly-higher-than-expected reading rates. **Fix needed for production.**

**Per-device loop (`RunDeviceLoopAsync`):**
```
Determines DeviceProfile (Normal or Alerting) from AlertingDeviceIds static set
Loop every 100ms:
  - Generate ECG sample
  - Generate SpO2 sample
  - Generate Pressure sample
  - For each sample: add to batch, broadcast via SignalR (device group + session group)
  - Call MaybeRaiseAlertAsync for threshold check
  - Every 10 ticks: flush batch to DB, update Device.LastSeen
```

**`MaybeRaiseAlertAsync` logic:**
1. Check `WaveformGenerator.CheckThreshold(channel, value)` — returns null if within bounds
2. Check `_lastAlertTime` cooldown: if the same `(deviceId, channel)` breached less than 30 seconds ago, return (prevents alert storms)
3. Set cooldown timestamp
4. **Always broadcast `ReceiveAlert` via SignalR to device group** (decoupled from DB write — this is critical for the Device Monitor banner to work reliably)
5. Check DB for existing unacknowledged alert with same device+channel: if duplicate, skip DB write
6. If not duplicate: save `Alert` record, update `Device.Status = Alert`

**Readings batch size:** 10 readings (1 second worth at 10Hz) written per DB round-trip.

### 2.7 WaveformGenerator

**File:** `Services/WaveformGenerator.cs`  
**Type:** Pure static class — no I/O, fully deterministic given elapsed time + RNG seed.

**DeviceProfile enum:**
- `Normal` — all channels stay within safe thresholds, no alerts generated
- `Alerting` — SpO₂ dips and pressure spikes designed to breach thresholds

**ECG waveform** (identical for both profiles):
- Baseline wander: 0.05 * sin(2π * 0.05 * t)
- P-wave: 0.15 * sin(2π * 1.2 * t)
- R-peak spike: Gaussian centred at 0.1s within each 833ms cycle (peak ~1.8 mV)
- T-wave: Gaussian centred at 0.45s within each 833ms cycle
- Gaussian noise: ±0.04 mV
- **Max value: ~2.19 mV — safely below 2.5 mV alert threshold**

**SpO₂ waveform:**
- Baseline: 97% with ±2% slow drift and ±0.3% noise
- Normal profile: no desaturation event → stays 95–99%
- Alerting profile: desaturation event every 20 seconds, lasting 6 seconds, dipping to ~86% (triggers both Warning at <90% and Critical at ≤85%)

**Pressure waveform:**
- Baseline: 120 mmHg
- Respiration coupling: ±3 mmHg at 0.25 Hz (same for both profiles)
- Normal profile: slow wave ±5 mmHg → range 112–128 mmHg (under 130 threshold)
- Alerting profile: slow wave ±15 mmHg → range 105–139 mmHg (breaches 130 mmHg threshold on each peak, every ~15 seconds)
- ±1 mmHg noise

**Alert thresholds:**

| Channel | Warning | Critical |
|---|---|---|
| ECG | < −1.5 mV or > 2.5 mV | — |
| SpO₂ | < 90% | ≤ 85% |
| Pressure | > 130 mmHg | < 60 mmHg |

Note: Pressure HIGH was lowered from 140 → 130 mmHg specifically to make alerts visible during short demo runs.

### 2.8 Which Devices Alert

```csharp
private static readonly HashSet<int> AlertingDeviceIds = [2, 4];
```

Device IDs match seed-insertion order (auto-increment starting at 1):

| ID | Serial | Model | Profile | Alert behaviour |
|---|---|---|---|---|
| 1 | `SN-ECG-001` | CardioTrack 3000 | Normal | No alerts, ECG/SpO₂/Pressure all within bounds |
| **2** | **`SN-SPO-002`** | **PulseOx Pro 200** | **Alerting** | SpO₂ Warning + Critical every 20s; Pressure Warning every ~15s |
| 3 | `SN-BP-003` | PressureMate 500 | Normal | No alerts |
| **4** | **`SN-MULTI-004`** | **VitalStation 1000** | **Alerting** | SpO₂ Warning + Critical every 20s; Pressure Warning every ~15s |
| 5 | `SN-ECG-005` | CardioTrack 3000 | Normal | No alerts |

**Alert cooldown:** 30 seconds per `(deviceId, channel)` pair. So on device 2 or 4:
- ~t=3s: first SpO₂ Warning
- ~t=5s: first SpO₂ Critical
- ~t=35s (next cooldown window): next SpO₂ alerts
- ~t=15s: first Pressure Warning
- ~t=45s: next Pressure Warning

### 2.9 Known Backend Bugs

1. **Task-spawning bug in `ExecuteAsync`:** Main 500ms poll spawns a new `RunDeviceLoopAsync` task on every tick for every active device. After N seconds, there are N/0.5 = 2N concurrent loops per device. All exit on stop, but the duplication is wasteful and could affect reading rates at very long simulation runs. **Fix:** Track running tasks per device and skip spawning if one is already running.

2. **`_lastAlertTime` not reset between sessions:** The in-memory alert cooldown dictionary persists across simulation restarts within the same server process. If you stop and immediately restart simulation on the same device, the 30-second cooldown from the previous run may still be active. **Fix:** Clear entries for a device in `SimulationState.TryStop`, or key the cooldown by `(deviceId, sessionId, channel)`.

3. **`DeviceStatusChanged` SignalR event in README but not in code:** The README documents a `DeviceStatusChanged` server→client event that doesn't exist in `TelemetryHub.cs` or `SimulationService.cs`. The device status is updated in the DB but not pushed via SignalR. Flutter refreshes it by invalidating `devicesProvider` after start/stop.

4. **No patient-ID validation in simulation start:** `SimulateStart` uses `request?.PatientId ?? 0`, defaulting to the first patient if none provided. This means all simulations for any device get linked to patient #1 unless a patientId is explicitly passed.

### 2.10 Remaining Backend Work

- [ ] Fix the task-spawning duplication bug in `ExecuteAsync`
- [ ] Add `DeviceStatusChanged` SignalR event (broadcast when device status changes)
- [ ] Add patient-ID selection UI hook (currently defaults to patient #1)
- [ ] Add token refresh endpoint (`POST /api/auth/refresh`)
- [ ] Add pagination metadata headers to list endpoints (total count, page info)
- [ ] Add soft-delete for devices (currently hard delete)
- [ ] Consider moving `AlertingDeviceIds` to configuration/database rather than hardcoded

---

## 3. Flutter Status

### 3.1 Technologies

| Package | Version | Purpose |
|---|---|---|
| `flutter_riverpod` | ^2.6.1 | State management |
| `dio` | ^5.8.0+1 | HTTP client |
| `signalr_netcore` | ^1.3.6 | SignalR WebSocket client |
| `fl_chart` | ^0.71.0 | Live and history charts |
| `go_router` | ^15.1.2 | Declarative navigation |
| `shared_preferences` | ^2.5.3 | JWT persistence across browser refresh |
| `intl` | ^0.20.2 | Date formatting |
| `sqflite` | ^2.4.2 | Offline cache (stub only — not implemented) |
| `cupertino_icons` | ^1.0.8 | iOS-style icons |

**Flutter SDK:** `^3.12.0`  
**Dart SDK:** same constraint  
**Targets:** Chrome (primary), Android, macOS desktop

### 3.2 Folder Structure

```
frontend/lib/
├── main.dart                          # App entry point, ProviderScope, theme
│
├── core/
│   ├── api/
│   │   ├── api_client.dart            # Dio instance provider + ApiException
│   │   └── signalr_service.dart       # HubConnection wrapper
│   ├── config.dart                    # ApiConfig (baseUrl + all endpoint strings)
│   ├── models/
│   │   ├── auth_models.dart           # LoginRequest, LoginResponse, AuthUser
│   │   ├── device_models.dart         # DeviceModel
│   │   ├── patient_models.dart        # PatientModel
│   │   ├── reading_models.dart        # ReadingDto, AlertDto
│   │   └── session_models.dart        # SessionModel (duration/format helpers)
│   ├── providers/
│   │   ├── auth_provider.dart         # AuthNotifier, AuthState, SharedPrefs persistence
│   │   ├── alerts_provider.dart       # alertsProvider, unacknowledgedCountProvider
│   │   ├── devices_provider.dart      # devicesProvider (FutureProvider)
│   │   ├── history_provider.dart      # sessions list, filters, selected session, readings
│   │   ├── monitor_provider.dart      # MonitorNotifier (SignalR + chart state + alerts)
│   │   └── patients_provider.dart     # patientsProvider, patientSearchProvider
│   ├── router.dart                    # GoRouter config + auth guard
│   ├── storage/
│   │   └── local_cache.dart           # STUB — empty, not implemented
│   └── theme/
│       └── app_theme.dart             # AppTheme (light/dark), ClinicalColors constants
│
├── features/
│   ├── alerts/
│   │   └── alerts_screen.dart         # Full alerts list with filter tabs, acknowledge
│   ├── auth/
│   │   └── login_screen.dart          # Login form, wired to authNotifierProvider
│   ├── dashboard/
│   │   └── dashboard_screen.dart      # Device grid, KPI row, alert banner
│   ├── device_monitor/
│   │   └── device_monitor_screen.dart # Live charts, channel toggles, start/stop
│   ├── history/
│   │   └── history_screen.dart        # Session list + playback charts
│   └── patients/
│       └── patients_screen.dart       # Patient list, search, add/edit bottom sheet
│
└── shared/
    └── widgets/
        └── app_shell.dart             # NavigationRail (wide) / NavigationBar (mobile)
                                       # Includes alert count badge on Alerts tab
```

### 3.3 Config

**File:** `lib/core/config.dart`
```dart
class ApiConfig {
  static const baseUrl             = 'http://localhost:5216';
  static const loginEndpoint       = '/api/auth/login';
  static const devicesEndpoint     = '/api/devices';
  static const patientsEndpoint    = '/api/patients';
  static const sessionsEndpoint    = '/api/sessions';
  static const readingsEndpoint    = '/api/readings';
  static const alertsEndpoint      = '/api/alerts';
  static const telemetryHubEndpoint = '/hubs/telemetry';
}
```

**Important:** When testing on Android physical device or Docker-based API, change `baseUrl` from `localhost` to your machine's LAN IP address (e.g., `192.168.x.x`).

### 3.4 Implemented Screens

#### Login Screen (`/login`)
- Username + password text fields
- Calls `POST /api/auth/login`
- On success: stores JWT + user info in `SharedPreferences`, navigates to Dashboard
- On failure: inline error message
- Token survives browser refresh (restored from `SharedPreferences` on app start)
- Expired tokens are discarded silently on restore

#### Dashboard Screen (`/`)
- Watches `devicesProvider` (FutureProvider)
- Shows `SliverGrid` of device cards (max 300px wide, 160px tall)
- Each card shows: status dot + status text, model name, serial number, last-seen time
- Colour coding: green=Online, grey=Offline, amber=Maintenance, red=Alert
- Alert banner at top when any device is in Alert state
- KPI row: Online / Offline / Alert counts
- Tap any card → navigates to `/devices/{id}` (Device Monitor)
- Refresh button in AppBar

#### Device Monitor Screen (`/devices/:id`)
- `MonitorNotifier` (StateNotifier.family keyed by deviceId)
- On init: creates `SignalRService`, connects WebSocket, subscribes to device group
- **Alert banners** at top of screen — show in real time via `ReceiveAlert` events
  - Auto-dismiss after 5s (Warning) or 8s (Critical)
  - Manual dismiss with ✕ button
  - Up to 5 banners stacked
- **Connection status bar** — shows connecting/error states
- **Channel toggle chips** — ECG / SpO₂ / Pressure (at least one always visible)
- **Live LineCharts** (one per visible channel, `fl_chart` `LineChart`)
  - 300-point rolling window (30 seconds at 10Hz)
  - X-axis: elapsed seconds; Y-axis: fixed physiological range
  - No animation (duration: Duration.zero) for real-time accuracy
  - Fill below line (10% opacity channel colour)
- **Stats row** — Min / Avg / Max per channel (exponential moving average for Avg)
- **Start/Stop Simulation button** (bottom action bar)
  - Start: POST `/api/devices/{id}/simulate {"action":"start"}` → gets sessionId → subscribes to session group
  - Stop: POST `/api/devices/{id}/simulate {"action":"stop"}` → clears chart buffers → invalidates `devicesProvider`
  - Loading spinner while API call in progress
  - Both operations invalidate `devicesProvider` so dashboard refreshes
- **LIVE badge** in AppBar when simulation is running
- **Session ID** shown in bottom bar while active

#### Patients Screen (`/patients`)
- Searchable list via `GET /api/patients?search=`
- Real-time search (updates as user types)
- Clear search button
- Patient cards: avatar chip, name, MRN, DOB (formatted "dd MMM yyyy")
- **Tap patient row** → Edit Patient bottom sheet
  - Pre-populated with current name + DOB
  - MRN is read-only (API does not support MRN updates)
  - Date picker for DOB
  - Calls `PUT /api/patients/{id}`
  - Refreshes patient list on save
- **Add Patient FAB** → Add Patient bottom sheet
  - Fields: Full Name, MRN, Date of Birth
  - Date picker for DOB
  - Calls `POST /api/patients`
  - Shows error if MRN already exists (409 Conflict from API)
  - Refreshes list on save

#### Alerts Screen (`/alerts`)
- Three filter tabs: **Active** (unacknowledged) / **Acknowledged** / **All**
- Calls `GET /api/alerts?acknowledged=false|true` depending on tab
- Pull-to-refresh
- Alert cards with:
  - Left coloured stripe (red=Critical, amber=Warning, blue=Info)
  - Severity chip (CRITICAL / WARNING / INFO)
  - Device serial number
  - Alert message
  - Timestamp (local time, "dd MMM yyyy HH:mm:ss")
  - ✓ Acknowledge button (shown only for unacknowledged alerts)
    - Calls `POST /api/alerts/{id}/acknowledge`
    - Refreshes list + badge count on success
- Empty state per tab
- Error state with retry button
- Alert count badge on Alerts nav item (watches `unacknowledgedCountProvider`)

#### History Screen (`/history`)
- **Two-panel layout on wide screens** (≥720px): session list on left (360px), playback on right
- **Single-screen on narrow**: session list → tap → playback (back button returns to list)

**Session list panel:**
- Device filter dropdown (populated from unique device serials in loaded sessions)
- Date range picker button (shows active filter chip when set; tap ✕ to clear)
- Session cards showing: device serial, patient name, start time, duration, Active/Completed badge
- Selected session highlighted with primary border
- Pull-to-refresh
- Empty states for "no sessions" and "no sessions matching filters"

**Session playback panel:**
- Session header: device serial, patient name, start time, duration, session ID badge
- Channel toggle chips (ECG / SpO₂ / Pressure)
- Calls `GET /api/readings/{sessionId}?pageSize=3000`
- Groups readings by channel
- `LineChart` per visible channel:
  - X-axis: elapsed seconds from session start
  - X-axis label: "seconds"; tick marks every max(10, totalDuration/5) seconds
  - Y-axis: same fixed physiological ranges as live monitor
  - Point count shown in top-right ("N pts")
  - No animation
- Stats row: Min / Avg / Max per channel
- Loading spinner while readings load
- Empty state if no readings recorded

### 3.5 Navigation

**Router:** GoRouter `routerProvider` (Riverpod `Provider<GoRouter>`)

```
/login          → LoginScreen        (no shell)
/               → DashboardScreen    (inside AppShell)
/devices/:id    → DeviceMonitorScreen (inside AppShell, param: deviceId as int)
/patients       → PatientsScreen     (inside AppShell)
/history        → HistoryScreen      (inside AppShell)
/alerts         → AlertsScreen       (inside AppShell)
```

**Auth guard:** `GoRouter.redirect` reads `authNotifierProvider`. Unauthenticated users are redirected to `/login`. Authenticated users on `/login` are redirected to `/`. `_RouterNotifier` bridges `authNotifierProvider` → `refreshListenable`.

**AppShell layout:**
- `NavigationRail` when screen width ≥ 720px (desktop/tablet)
- `NavigationBar` when screen width < 720px (mobile)
- Alert badge count shown on Alerts nav item using `Badge` widget
- Username + role displayed in NavigationRail leading section
- Sign out in trailing position (NavigationRail) or popup menu (mobile)

### 3.6 Providers and Services

**`AuthNotifier` / `authNotifierProvider`**
- `StateNotifierProvider<AuthNotifier, AuthState>`
- Persists JWT to `SharedPreferences` — survives browser refresh/app restart
- Restores session on app start; discards expired tokens silently
- `AuthState.isAuthenticated` checks `user != null && !user.isExpired`
- `logout()` clears SharedPreferences and resets state

**`apiClientProvider`**
- `Provider<Dio>` — watches `authNotifierProvider` to rebuild when token changes
- Sets `Authorization: Bearer <token>` header automatically
- Intercepts 401 responses → calls `authNotifierProvider.logout()`
- Base URL: `ApiConfig.baseUrl`; timeouts: 10s connect, 15s receive

**`devicesProvider`**
- `FutureProvider<List<DeviceModel>>`
- `GET /api/devices` — no filter
- Invalidated by `DevicesRefresh` extension (`ref.invalidate(devicesProvider)`)
- Also invalidated by `MonitorNotifier` after simulation start/stop

**`patientsProvider`** + **`patientSearchProvider`**
- `FutureProvider<List<PatientModel>>` watching `patientSearchProvider` (a `StateProvider<String>`)
- Calls `GET /api/patients?search=<query>` — rebuilds whenever search text changes
- Add/edit done directly from screen using `apiClientProvider`, then `ref.invalidate(patientsProvider)`

**`alertsProvider`** + **`alertFilterProvider`** + **`unacknowledgedCountProvider`**
- `alertFilterProvider`: `StateProvider<String>` with values `'active'`/`'acknowledged'`/`'all'`
- `alertsProvider`: `FutureProvider<List<AlertDto>>` watching `alertFilterProvider`
- `unacknowledgedCountProvider`: `FutureProvider<int>` — always fetches `?acknowledged=false`, returns list length (used for badge)
- Acknowledge action done directly from screen using `apiClientProvider`

**`MonitorNotifier`** / **`monitorProvider`**
- `StateNotifierProvider.family<MonitorNotifier, MonitorState, int>` keyed by `deviceId`
- Owns and manages `SignalRService` lifecycle
- On init: connect SignalR → subscribe device group → start 80ms UI timer
- `_pendingSpots` / `_pendingStats`: mutable buffers; UI timer flushes them to state at ~12fps
- `_onReading`: updates buffers, sets `_dirty = true`
- `_onAlert`: updates `state.alerts`, starts auto-dismiss timer (5s or 8s)
- `startSimulation()`: POST → subscribe session group → clear buffers → invalidate `devicesProvider`
- `stopSimulation()`: POST → unsubscribe session → clear buffers → reset state → invalidate `devicesProvider`
- `dismissAlert(index)`: removes alert by index
- `toggleChannel(channel)`: maintains `visibleChannels` set (min 1)

**History providers** (all in `history_provider.dart`):
- `allSessionsProvider`: `FutureProvider<List<SessionModel>>` — `GET /api/sessions` all sessions
- `sessionDeviceFilterProvider`: `StateProvider<String?>` — device serial filter
- `sessionDateRangeProvider`: `StateProvider<DateTimeRange?>` — date range filter
- `filteredSessionsProvider`: `Provider<AsyncValue<List<SessionModel>>>` — derived, client-side filter
- `sessionDeviceOptionsProvider`: `Provider<List<String>>` — unique device serials for dropdown
- `selectedSessionIdProvider`: `StateProvider<int?>` — which session is selected for playback
- `selectedSessionProvider`: `Provider<SessionModel?>` — convenience lookup by ID
- `historyReadingsProvider`: `FutureProvider<Map<String, List<ReadingDto>>>` — grouped by channel, `GET /api/readings/{id}?pageSize=3000`

### 3.7 SignalR Integration

**`SignalRService`** (`lib/core/api/signalr_service.dart`):
- Wraps `HubConnection` from `signalr_netcore`
- One instance per `MonitorNotifier` (not a singleton — created per Device Monitor screen)
- Connection options: WebSockets transport, `skipNegotiation: true`, automatic reconnect with delays `[0, 2000, 5000, 10000]`
- JWT passed via `accessTokenFactory: () async => token`
- Two broadcast `StreamController`s: `_readingController` and `_alertController`
- `ReceiveReading` handler: parses args[0] as `Map<String, dynamic>` → `ReadingDto.fromJson` → adds to `_readingController`
- `ReceiveAlert` handler: same pattern → `AlertDto.fromJson` → adds to `_alertController`
- Exception handling: both handlers have `try/catch (_) {}` — **silent failure if parsing fails**
- `subscribeDevice`, `unsubscribeDevice`, `subscribeSession`, `unsubscribeSession`: invoke hub methods via `_invoke` (also silently ignores errors)
- `dispose()`: stops connection + closes both stream controllers

**Current SignalR status:** Fully working for readings (charts update at ~10Hz). Alerts decoupled from DB duplicate check (fixed bug where alerts were missed on second simulation run). Auto-reconnect configured but `onReconnected` callback for re-subscribing groups is NOT implemented — if the connection drops and reconnects, the client will need to manually re-subscribe.

### 3.8 Known Frontend Bugs / Limitations

1. **`sqflite` offline cache is an empty stub.** `local_cache.dart` contains only a `TODO` comment. The offline cache was not implemented. `sqflite` also does not work on Flutter web — would need `sqflite_common_ffi` for desktop or `hive`/`shared_preferences` for web.

2. **No JWT auto-refresh.** The JWT expires after 8 hours. When it expires, `apiClientProvider` intercepts the 401 and calls `logout()`, redirecting to the login screen. There is no background token refresh mechanism.

3. **SignalR reconnect does not re-subscribe groups.** If the WebSocket drops mid-session and `withAutomaticReconnect` re-establishes it, the client is back in the hub but NOT in any device/session groups. Readings and alerts stop arriving. User must navigate away and back to re-init.

4. **History screen loads maximum 3000 readings per session** (one `pageSize=3000` request). Longer sessions (>5 minutes at 10Hz per channel = 9000 readings) will show only the first ~33 seconds worth. A paged load-more mechanism is needed for long sessions.

5. **Alert badge count is fetched separately from the alerts list.** `unacknowledgedCountProvider` makes its own API call. No real-time badge update — the badge only updates on navigation or when the Alerts screen is opened and an acknowledge action is performed.

6. **Patient → session linking not shown in Device Monitor.** When starting a simulation from Device Monitor, the API defaults to patient #1. There is no patient picker UI.

7. **Unused import warning in dashboard_screen.dart:** `import '../../core/router.dart'` is unused (pre-existing, harmless).

8. **`withAlpha` used in dashboard for KPI chips** — minor: uses the older `withAlpha` instead of `withValues(alpha:)`. Cosmetic only, not a bug.

### 3.9 Remaining Frontend Work

- [ ] **Patient picker in Device Monitor** — dropdown or dialog to select which patient to link to the new simulation session
- [ ] **Patient detail view** — show a patient's full session history when tapping from Patients screen
- [ ] **SignalR reconnect group re-subscription** — add `onReconnected` callback in `SignalRService` to re-call `subscribeDevice` and `subscribeSession`
- [ ] **History pagination** — load more button or infinite scroll for sessions with >3000 readings
- [ ] **Real-time badge update** — hook `unacknowledgedCountProvider` to SignalR `ReceiveAlert` events so badge increments without API call
- [ ] **Offline cache** — implement `local_cache.dart` using `hive` (web-compatible) or `sqflite_common_ffi` (desktop)
- [ ] **Export to CSV** — from History playback view, export readings as CSV (`dart:io` / `path_provider`)
- [ ] **Export to PDF** — from History playback view, export chart + stats as PDF (`pdf` package, add to `pubspec.yaml`)
- [ ] **JWT auto-refresh** — call `/api/auth/refresh` (backend endpoint also needs adding) before token expiry

---

## 4. Testing Status

### 4.1 Verified Working

The following have been manually verified to work end-to-end:

- **Backend starts cleanly** from both `dotnet run` (port 5216) and `docker compose up` (port 5000)
- **Database auto-migrates** on first startup; seed data inserted if tables are empty
- **Swagger UI** accessible at `/swagger` with JWT auth scheme configured
- **Login** (`admin`/`Admin@123`, `clinician`/`Clinician@123`, `tech`/`Tech@123`) returns valid JWT
- **JWT persists** across browser refresh (SharedPreferences)
- **Dashboard** loads all 5 devices, shows status chips and KPI row
- **Start Simulation** on any device: charts begin updating within 1 second, LIVE badge appears
- **Stop Simulation**: charts clear immediately, Start button returns, device refreshes to Offline on dashboard
- **Live charts**: ECG/SpO₂/Pressure all update at ~10Hz in Device Monitor
- **Alert banners** in Device Monitor: appear within ~20 seconds for devices 2 and 4, auto-dismiss after 5–8s
- **Alerts screen**: Active tab shows alerts, Acknowledged tab shows acknowledged, filter tabs switch correctly
- **Alert acknowledge**: tap ✓ on alert card → moves to Acknowledged tab, badge count decrements
- **Alert badge** on Alerts nav item: shows unacknowledged count
- **Patients screen**: list loads, search by name/MRN filters correctly
- **Add Patient**: bottom sheet with form, POST to API, list refreshes
- **Edit Patient**: tap patient card, bottom sheet pre-populated, PUT to API, list refreshes
- **History screen**: session list loads (all sessions), device filter dropdown works, date range filter works
- **History playback**: tap session → charts render for all 3 channels, stats row correct
- **Navigation** between all tabs works on both wide (NavigationRail) and narrow (NavigationBar) layouts
- **Auth guard**: navigating to any route while logged out redirects to login
- **Logout**: clears session, redirects to login, subsequent API calls fail with 401

### 4.2 Not Yet Verified / Known Gaps

- **Physical Android device**: Only tested in Chrome web mode. `localhost` URL works in Chrome but not on physical Android — would need machine's LAN IP in `config.dart`.
- **Docker full-stack**: `docker compose up --build` has not been re-verified after latest code changes. Should work given the API builds cleanly and the Flutter app is separate.
- **Long simulation runs** (>5 minutes): The multiple-task-spawning bug may cause degraded performance.
- **SignalR reconnect**: Network interruption during simulation has not been tested.
- **History playback with long sessions** (>3000 readings): Only tested with short (<2 min) sessions.
- **Role-based access**: The UI does not gate actions by role (all users see all buttons). Role enforcement is server-side only. Not tested for edge cases.
- **Patient MRN conflict on Add Patient**: 409 Conflict response is surfaced in a SnackBar — behaviour is correct per code but not fully tested.
- **macOS desktop build**: Not tested. Should work as Flutter supports macOS.

---

## 5. Exact Assignment Requirements — Completed

Based on the assignment PDF previously provided:

- ✅ ASP.NET Core 8 backend
- ✅ Entity Framework Core code-first with SQL Server
- ✅ JWT authentication (login, protected routes, role-based)
- ✅ BCrypt password hashing
- ✅ Device management CRUD (GET/POST/PUT/DELETE `/api/devices`)
- ✅ Patient management CRUD (GET/POST/PUT `/api/patients`)
- ✅ Session management (start/stop/list/get)
- ✅ Readings ingest (batch) + query with time range, channel, pagination
- ✅ Alert generation with severity levels (Info/Warning/Critical)
- ✅ Alert acknowledgement
- ✅ SignalR TelemetryHub with device + session group subscriptions
- ✅ Real-time readings broadcast via `ReceiveReading`
- ✅ Real-time alerts broadcast via `ReceiveAlert`
- ✅ Simulation service: ECG, SpO₂, Pressure synthetic waveforms
- ✅ Per-device simulation profile (Normal vs Alerting)
- ✅ Alert cooldown (30s per channel per device)
- ✅ Docker compose (SQL Server + API, one-command startup)
- ✅ Swagger/OpenAPI with JWT Bearer scheme
- ✅ Seed data (users, devices, patients)
- ✅ Flutter app targeting Chrome/Android/macOS
- ✅ Riverpod state management
- ✅ Login screen with JWT auth
- ✅ Dashboard with device grid + status chips + alert banner
- ✅ Device Monitor with live streaming charts
- ✅ Channel toggles on Device Monitor
- ✅ Live Min/Max/Avg stats
- ✅ Start/Stop Simulation button in Device Monitor
- ✅ Alert banners in Device Monitor (real-time, auto-dismiss)
- ✅ Patients screen (list + search)
- ✅ Add patient dialog
- ✅ Edit patient bottom sheet
- ✅ Alerts screen with severity colours
- ✅ Acknowledge action in Alerts screen
- ✅ Filter tabs (Active/Acknowledged/All) in Alerts screen
- ✅ Alert count badge in navigation
- ✅ History screen (session list + playback charts)
- ✅ Session filter by device and date range
- ✅ History readings via `GET /api/readings/{sessionId}`
- ✅ Responsive layout (NavigationRail ≥720px, NavigationBar mobile)
- ✅ JWT persistence across browser refresh
- ✅ Pull-to-refresh on all list screens
- ✅ README with backend setup, Docker instructions, seed credentials

---

## 6. Exact Assignment Requirements — Still Incomplete

- ❌ **Patient → session linking in Device Monitor** — no patient picker when starting simulation; always uses patient #1
- ❌ **Patient detail view** — patient cards don't show session history; only edit is available
- ❌ **Export to CSV** from History screen
- ❌ **Export to PDF** from History screen
- ❌ **Offline cache / sqflite** — `local_cache.dart` is a stub
- ❌ **JWT token refresh** — 8h expiry, no auto-refresh (user must re-login)
- ❌ **Architecture diagram** in repo (ASCII/image diagram not added to README or as a separate file)
- ❌ **Screen-recorded demo video** — not recorded
- ❌ **Flutter setup instructions in README** — README covers backend only; no Flutter `pub get` / `flutter run` instructions
- ❌ **SignalR reconnect group re-subscription** — `onReconnected` callback not implemented
- ❌ **History pagination** — 3000 reading cap; no load-more for long sessions
- ❌ **`DeviceStatusChanged` SignalR event** — documented in README but not implemented in code

---

## 7. Device Simulation Behaviour (Complete Reference)

### Which devices alert

Start simulation via Device Monitor or Swagger `POST /api/devices/{id}/simulate {"action":"start"}`.

| Device ID | Serial Number | Model | Alert Profile | ECG | SpO₂ | Pressure |
|---|---|---|---|---|---|---|
| 1 | `SN-ECG-001` | CardioTrack 3000 | **Normal** | No alert | No alert | No alert |
| **2** | **`SN-SPO-002`** | **PulseOx Pro 200** | **Alerting** | No alert | **Warning + Critical** | **Warning** |
| 3 | `SN-BP-003` | PressureMate 500 | **Normal** | No alert | No alert | No alert |
| **4** | **`SN-MULTI-004`** | **VitalStation 1000** | **Alerting** | **Warning + Critical** | **Warning** |
| 5 | `SN-ECG-005` | CardioTrack 3000 | **Normal** | No alert | No alert | No alert |

### Alert timing for Alerting devices

**SpO₂ (device 2 and 4):**
- Desaturation event cycles every 20 seconds
- Event duration: 6 seconds
- At peak dip (t≈3s into cycle): SpO₂ ≈ 86% → triggers `SpO2 low: 88.x% (threshold 90.0%)` Warning first, then at deepest point `SpO2 critically low: 85.x% (threshold 85.0%)` Critical
- Next event: 20 seconds later (if cooldown has expired — 30s cooldown means you see at most 1 alert per 30s)
- Expected: first alert within 3–20 seconds of simulation start

**Pressure (device 2 and 4):**
- Slow 30-second oscillation, ±15 mmHg around 120 mmHg
- Peak: ~135 mmHg, breaches 130 mmHg threshold
- Trigger: `Blood pressure high: 135.x mmHg (threshold 130.0 mmHg)` Warning
- Expected: first alert within 0–15 seconds (depending on starting phase of wave)

**ECG (all devices):**
- Max value ~2.19 mV under normal conditions — safely below 2.5 mV threshold
- ECG alerts will NOT fire under normal simulation
- Could fire if noise pushes value above 2.5 mV — very rare

### Alert thresholds (exact values in code)

```
ECG Low:           -1.5 mV
ECG High:           2.5 mV
SpO2 Warning:      <90.0 %
SpO2 Critical:     ≤85.0 %
Pressure High:    >130.0 mmHg   ← lowered from 140 for demo visibility
Pressure Low:      <60.0 mmHg
```

### Alert cooldown and duplicate logic

- **Cooldown:** 30 seconds per `(deviceId, channel)` pair (in-memory `_lastAlertTime` dictionary in `SimulationService`)
- **SignalR broadcast:** happens IMMEDIATELY when cooldown expires, regardless of DB state
- **DB write:** skipped if an existing unacknowledged alert already exists for this `(deviceId, channel message)`
- **Effect:** After acknowledging alerts in the Alerts screen, a new DB record will be created on the next threshold breach. The Device Monitor banner always shows (broadcast decoupled from DB write).

---

## 8. Final Submission Checklist

### ✅ Already done

- [x] `docker-compose.yml` — one-command startup (`docker compose up --build`)
- [x] `Dockerfile` for API — multi-stage build
- [x] `README.md` — backend quickstart, seed credentials, EF migrations guide, API endpoint table, SignalR reference
- [x] Swagger UI — accessible at `/swagger` with JWT Bearer auth scheme in UI
- [x] All API endpoints documented in Swagger with XML comments + response types

### ❌ Still needed for submission

- [ ] **Architecture diagram** — add ASCII or image diagram to README (or `/docs/architecture.png`)
  - Suggested: Flutter App ↔ HTTP/REST → ASP.NET Core 8 ↔ EF Core → SQL Server 2022; Flutter App ↔ SignalR WebSocket → TelemetryHub → SimulationService
- [ ] **Flutter setup instructions in README** — add section:
  ```bash
  cd frontend
  flutter pub get
  flutter run -d chrome          # web
  flutter run -d <android-id>    # Android
  ```
  - Note to change `ApiConfig.baseUrl` for physical device testing
- [ ] **Export functionality** — CSV and/or PDF from History screen
- [ ] **Screen-recorded demo video** — record: login → dashboard → start simulation on device 2 → show live charts + alert banners → navigate to Alerts screen → acknowledge → navigate to History → play back past session
- [ ] **Postman collection** (optional, Swagger covers this but a `.json` collection is good to include)
- [ ] **Known issues / limitations section** in README

---

## 9. Next Recommended Phase

### Priority order for remaining work:

**Phase 6A — Patient-session linking (1–2 hours)**
- Add patient picker to Device Monitor start-simulation flow
- Show a `DropdownButton` or `showModalBottomSheet` patient picker that calls `GET /api/patients`, lets user select, then passes `patientId` in the simulate start body
- This is a gap in the core data model linkage

**Phase 6B — Export (2–3 hours)**
- Add CSV export to History playback (dart:io / `path_provider` for mobile, `universal_html`/`web_download` for Chrome web)
- Optionally add PDF with `pdf` package (add to `pubspec.yaml`)
- Export button in History playback AppBar or bottom action bar

**Phase 6C — Architecture diagram + README polish (30 min)**
- Add diagram to README
- Add Flutter run instructions
- Add known issues section

**Phase 6D — Demo video (30 min)**
- Record golden path: start → live monitoring → alert fires → history playback

**Phase 7 (polish, if time allows):**
- SignalR reconnect re-subscription
- History pagination
- JWT auto-refresh
- Fix SimulationService task-spawning bug

---

## 10. How to Run the Project Right Now

### Backend (Option A — Docker, recommended)
```bash
cd /Users/manojt/Desktop/ClinicalDeviceManagementSystem
docker compose up --build
# API: http://localhost:5000
# Swagger: http://localhost:5000/swagger
```

### Backend (Option B — local dotnet)
```bash
# Start SQL Server via Docker only
docker compose up sqlserver -d

# Run API locally
cd backend/ClinicalDeviceManagement.Api
/usr/local/share/dotnet/dotnet run
# API: http://localhost:5216 (check console for exact port)
# Swagger: http://localhost:5216/swagger
```

### Flutter frontend
```bash
# Flutter binary location on this machine:
/Users/manojt/Downloads/develop/flutter/bin/flutter

cd /Users/manojt/Desktop/ClinicalDeviceManagementSystem/frontend
/Users/manojt/Downloads/develop/flutter/bin/flutter pub get
/Users/manojt/Downloads/develop/flutter/bin/flutter run -d chrome

# If running against Docker API (port 5000), update config.dart:
# static const baseUrl = 'http://localhost:5000';
# If running against dotnet run (port 5216), keep:
# static const baseUrl = 'http://localhost:5216';
```

### Quick demo script
1. Open browser at Flutter web app
2. Login: `admin` / `Admin@123`
3. Dashboard shows 5 devices
4. Tap **SN-SPO-002** (device 2 — PulseOx Pro 200)
5. Press **Start Simulation**
6. Charts start updating; within 20 seconds, red/amber alert banners appear
7. Navigate to **Alerts** tab — see alerts with severity colours
8. Tap ✓ to acknowledge an alert — it moves to Acknowledged tab
9. Navigate to **History** tab — tap a past session (from a previous simulation run) — charts render historical data
10. Navigate to **Patients** tab — search for "Alex" — tap patient row to edit
11. Tap **Add Patient** FAB — fill form — save
12. Back in Device Monitor — press **Stop Simulation** — charts clear, device shows Offline on Dashboard

---

*End of handoff document — 2026-06-01*
