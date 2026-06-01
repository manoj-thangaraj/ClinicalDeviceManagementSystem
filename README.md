# Clinical Device Management System

Full-stack clinical device management: **Flutter** frontend · **ASP.NET Core 8** backend · **SQL Server** · **SignalR** real-time telemetry · **Docker** one-command startup.

> **All data is synthetic. No real patient information is used at any stage.**

---

## Table of Contents

1. [Architecture](#architecture)
2. [Quick Start — Docker (recommended)](#quick-start--docker-recommended)
3. [Quick Start — Local Development](#quick-start--local-development)
4. [Flutter Frontend Setup](#flutter-frontend-setup)
5. [Seed Credentials](#seed-credentials)
6. [Demo Walkthrough](#demo-walkthrough)
7. [API Reference](#api-reference)
8. [SignalR Hub Reference](#signalr-hub-reference)
9. [EF Core Migrations](#ef-core-migrations)
10. [Known Limitations](#known-limitations)

---

## Architecture

### ASCII Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                        Flutter App                               │
│         (Chrome Web · Android · macOS Desktop)                   │
│                                                                  │
│  Login  │  Dashboard  │  Device Monitor  │  Patients  │  History │
│         │             │   Alerts Screen  │            │  Export  │
└────┬────┴──────┬───────┴──────────────────┴────────────┴─────────┘
     │           │
     │  HTTP/REST (JWT Bearer)          SignalR WebSocket
     │  dio + Riverpod                  signalr_netcore
     │                                  ws://localhost:5000/hubs/telemetry
     ▼                                  ▼
┌────────────────────────────────────────────────────────────────┐
│                   ASP.NET Core 8 Web API                        │
│                                                                  │
│  ┌──────────────┐  ┌─────────────────┐  ┌──────────────────┐   │
│  │ AuthController│  │DevicesController│  │ TelemetryHub     │   │
│  │ JWT HS256    │  │PatientsCtrl     │  │ (SignalR)         │   │
│  │ BCrypt hashes│  │SessionsCtrl     │  │ /hubs/telemetry   │   │
│  │ 8 h expiry   │  │ReadingsCtrl     │  │ device-{id} group │   │
│  └──────────────┘  │AlertsCtrl       │  │ session-{id} group│   │
│                    └─────────────────┘  └────────┬─────────┘   │
│                                                   │             │
│  ┌────────────────────────────────────────────────▼──────────┐  │
│  │               SimulationService (BackgroundService)        │  │
│  │  • ECG waveform  (sine + Gaussian R-peaks, 10 Hz)         │  │
│  │  • SpO₂ waveform (baseline 97 %, desaturation events)     │  │
│  │  • Pressure waveform (120 mmHg ± respiration coupling)    │  │
│  │  • Threshold alerting with 30 s cooldown per channel      │  │
│  │  • Writes to Readings table; broadcasts via SignalR        │  │
│  └───────────────────────────────────────────────────────────┘  │
│                                                                  │
│  Entity Framework Core 8 (code-first, SQL Server provider)      │
└────────────────────────┬───────────────────────────────────────┘
                         │ EF Core / TCP 1433
                         ▼
              ┌──────────────────────┐
              │   SQL Server 2022    │
              │                      │
              │  Devices   Patients  │
              │  Sessions  Readings  │
              │  Alerts    Users     │
              └──────────────────────┘

              Both services run in Docker containers
              orchestrated by docker-compose.yml
```

### Mermaid Diagram

```mermaid
flowchart TD
    subgraph Flutter["Flutter App (Chrome / Android / macOS)"]
        UI[Screens: Login · Dashboard · Device Monitor\nPatients · Alerts · History & Export]
        Riverpod[Riverpod State Management]
        Dio[Dio HTTP Client]
        SignalRClient[signalr_netcore WebSocket Client]
        UI --> Riverpod
        Riverpod --> Dio
        Riverpod --> SignalRClient
    end

    subgraph Backend["ASP.NET Core 8 Web API"]
        Auth[JWT Auth\nHS256 · BCrypt · 8 h expiry]
        Controllers[REST Controllers\nDevices · Patients · Sessions\nReadings · Alerts]
        Hub[TelemetryHub\nSignalR\n/hubs/telemetry]
        Sim[SimulationService\nBackgroundService\nECG · SpO₂ · Pressure\n10 Hz · Alert Thresholds]
        EF[Entity Framework Core 8\nCode-First Migrations]
        Auth --> Controllers
        Controllers --> EF
        Hub --> EF
        Sim --> Hub
        Sim --> EF
    end

    subgraph Docker["Docker Compose"]
        API[clinical_api\nlocalhost:5000]
        DB[(clinical_sqlserver\nSQL Server 2022\nlocalhost:1433)]
    end

    Dio -- "HTTP/REST\nAuthorization: Bearer JWT" --> API
    SignalRClient -- "WebSocket\n?access_token=JWT" --> API
    API --> DB
```

### Architecture Summary

| Layer | Technology | Role |
|---|---|---|
| **Frontend** | Flutter 3.x · Riverpod · fl_chart | Cross-platform UI: web, Android, macOS |
| **HTTP client** | dio + Riverpod FutureProvider | REST calls with JWT injection and 401 auto-logout |
| **Real-time client** | signalr_netcore | WebSocket subscriber for live telemetry and alerts |
| **API** | ASP.NET Core 8 Web API | REST endpoints, JWT auth, SignalR hub host |
| **Auth** | JWT HS256 + BCrypt.Net | Stateless token auth; passwords hashed with BCrypt |
| **Real-time server** | SignalR TelemetryHub | Device and session group pub/sub |
| **Simulation** | C# BackgroundService | Synthetic ECG/SpO₂/Pressure at 10 Hz; threshold alerting |
| **ORM** | Entity Framework Core 8 | Code-first schema; one migration (`InitialCreate`) |
| **Database** | SQL Server 2022 | All persistent state: devices, patients, sessions, readings, alerts |
| **Infrastructure** | Docker + docker-compose | Single-command startup; SQL Server health-checked before API |

---

## Quick Start — Docker (recommended)

**Prerequisites:** Docker Desktop installed and running.

```bash
# Clone / unzip the project
cd ClinicalDeviceManagementSystem

# Build and start API + SQL Server (first run takes ~90 s to pull images)
docker compose up --build

# API is ready when you see:
#   Now listening on: http://[::]:8080
```

| Service | URL |
|---|---|
| REST API | http://localhost:5000 |
| Swagger UI | http://localhost:5000/swagger |
| SQL Server | localhost:1433 (sa / ClinDev@2024!) |

The database is created and seeded automatically on first startup. To reset:

```bash
docker compose down -v   # removes the sqlserver_data volume
docker compose up --build
```

---

## Quick Start — Local Development

**Prerequisites:** .NET 8 SDK, Docker Desktop (for SQL Server only).

```bash
# 1. Start SQL Server container only
docker compose up sqlserver -d

# 2. Navigate to the API project
cd backend/ClinicalDeviceManagement.Api

# 3. Restore packages and run
dotnet restore
dotnet run
```

The API starts on **http://localhost:5216** (check console for the exact port).  
Swagger UI: `http://localhost:5216/swagger`

> If you change the port, update `ApiConfig.baseUrl` in `frontend/lib/core/config.dart` before running the Flutter app.

---

## Flutter Frontend Setup

**Prerequisites:** Flutter SDK 3.x (`flutter --version` to verify).

> Flutter binary on this machine: `/Users/manojt/Downloads/develop/flutter/bin/flutter`

### Install dependencies

```bash
cd frontend
flutter pub get
```

### Run on Chrome (primary target)

```bash
flutter run -d chrome
```

The app opens at `http://localhost:<port>`. Make sure the backend is running first.

### Run on Android

```bash
# List connected devices
flutter devices

# Run on a specific device ID
flutter run -d <device-id>
```

> **Important for physical Android devices:** `localhost` does not resolve to your development machine. Edit `frontend/lib/core/config.dart` and change `baseUrl` to your machine's LAN IP:
> ```dart
> static const baseUrl = 'http://192.168.x.x:5000';   // Docker
> // or
> static const baseUrl = 'http://192.168.x.x:5216';   // dotnet run
> ```

### Run on macOS Desktop

```bash
flutter run -d macos
```

### Build for web (production)

```bash
flutter build web
# Output in frontend/build/web/
```

---

## Seed Credentials

Created automatically on first database startup.

| Username | Password | Role | Permissions |
|---|---|---|---|
| `admin` | `Admin@123` | Admin | Full access: all CRUD + delete devices |
| `clinician` | `Clinician@123` | Clinician | Add/edit patients, start simulations |
| `tech` | `Tech@123` | Tech | Create/update devices, start simulations |

All roles can: view devices, patients, sessions, readings, alerts; start/stop simulations.

### Seed devices

| ID | Serial | Model | Alert Profile |
|---|---|---|---|
| 1 | SN-ECG-001 | CardioTrack 3000 | Normal — no alerts |
| **2** | **SN-SPO-002** | **PulseOx Pro 200** | **Alerting — SpO₂ + Pressure alerts** |
| 3 | SN-BP-003 | PressureMate 500 | Normal — no alerts |
| **4** | **SN-MULTI-004** | **VitalStation 1000** | **Alerting — SpO₂ + Pressure alerts** |
| 5 | SN-ECG-005 | CardioTrack 3000 | Normal — no alerts |

### Seed patients

| ID | Name | MRN |
|---|---|---|
| 1 | Alex Morgan | MRN-10001 |
| 2 | Jordan Taylor | MRN-10002 |
| 3 | Casey Rivera | MRN-10003 |
| 4 | Riley Chen | MRN-10004 |
| 5 | Dana Williams | MRN-10005 |

---

## Demo Walkthrough

### Full end-to-end flow

**Step 1 — Start the system**

```bash
docker compose up --build        # backend
cd frontend && flutter run -d chrome   # frontend
```

**Step 2 — Log in**

Open the Flutter web app. Log in with `admin` / `Admin@123`. You are redirected to the Dashboard.

**Step 3 — Dashboard**

- Five device cards are displayed in a grid.
- Each card shows a colour-coded status dot: green = Online, grey = Offline, amber = Maintenance, red = Alert.
- The KPI row shows counts per status.

**Step 4 — Start live monitoring (Device Monitor)**

1. Tap the **SN-SPO-002** card (PulseOx Pro 200 — alerting device).
2. Press **Start Simulation**.
3. A patient picker bottom sheet opens — select any patient.
4. Charts for ECG, SpO₂, and Pressure begin updating at ~10 Hz.
5. The **LIVE** badge appears in the AppBar.
6. Within 3–20 seconds, an amber or red alert banner appears at the top of the screen (SpO₂ drops below threshold on device 2).

**Step 5 — Observe alerts**

- Alert banners auto-dismiss after 5 s (Warning) or 8 s (Critical).
- Navigate to the **Alerts** tab — unacknowledged alerts appear in the Active tab.
- Tap the ✓ button on any alert to acknowledge it. It moves to the Acknowledged tab.
- The alert count badge on the Alerts nav item decrements.

**Step 6 — Stop simulation**

Press **Stop Simulation** in Device Monitor. Charts clear immediately, the device shows Offline on the Dashboard.

**Step 7 — History & Playback**

1. Navigate to the **History** tab.
2. The completed session appears in the list.
3. Tap the session — the right panel renders historical ECG, SpO₂, and Pressure charts.
4. Use the channel toggle chips to show/hide individual channels.
5. The Min/Avg/Max stats row is shown below each chart.

**Step 8 — Export**

With a session selected in History:
- Click **📊** (table icon) to download a CSV file with all readings data.
- Click **📄** (PDF icon) to download a PDF with session summary, stats table, and waveform charts.

**Step 9 — Patient Management**

Navigate to **Patients**.
- Search by name or MRN.
- Tap a patient row to edit name or date of birth.
- Tap **+** (FAB) to add a new patient.

---

## API Reference

All endpoints except `/api/auth/login` require `Authorization: Bearer <token>`.

### Authentication

| Method | Endpoint | Body | Response |
|---|---|---|---|
| POST | `/api/auth/login` | `{"username":"","password":""}` | `{token, username, role, expiresAt}` |

### Devices

| Method | Endpoint | Roles | Notes |
|---|---|---|---|
| GET | `/api/devices` | Any | `?status=Online\|Offline\|Alert\|Maintenance` |
| GET | `/api/devices/{id}` | Any | Single device |
| POST | `/api/devices` | Admin, Tech | Create device |
| PUT | `/api/devices/{id}` | Admin, Tech | Update device |
| DELETE | `/api/devices/{id}` | Admin | Delete device |
| GET | `/api/devices/{id}/health` | Any | Latest reading per channel |
| POST | `/api/devices/{id}/simulate` | Admin, Tech, Clinician | `{"action":"start","patientId":N}` or `{"action":"stop"}` |

### Patients

| Method | Endpoint | Roles | Notes |
|---|---|---|---|
| GET | `/api/patients` | Any | `?search=` filters name or MRN |
| GET | `/api/patients/{id}` | Any | Single patient |
| POST | `/api/patients` | Admin, Clinician | Create patient |
| PUT | `/api/patients/{id}` | Admin, Clinician | Update name/DOB (MRN immutable) |

### Sessions

| Method | Endpoint | Notes |
|---|---|---|
| GET | `/api/sessions` | `?deviceId=&patientId=&active=true\|false` |
| GET | `/api/sessions/{id}` | Single session |
| POST | `/api/sessions/start` | `{"deviceId":N,"patientId":N}` |
| POST | `/api/sessions/{id}/stop` | Closes session |

### Readings

| Method | Endpoint | Notes |
|---|---|---|
| POST | `/api/readings/batch` | `{sessionId, readings:[{timestamp,channel,value,unit}]}` |
| GET | `/api/readings/{sessionId}` | `?from=&to=&channel=&page=1&pageSize=1000` |

### Alerts

| Method | Endpoint | Notes |
|---|---|---|
| GET | `/api/alerts` | `?acknowledged=true\|false&deviceId=` |
| POST | `/api/alerts/{id}/acknowledge` | Marks alert acknowledged |

---

## SignalR Hub Reference

**URL:** `/hubs/telemetry`  
**Auth:** JWT passed as query parameter: `?access_token=<token>`  
**Transport:** WebSockets (with automatic reconnect: 0 s → 2 s → 5 s → 10 s delays)

### Client → Server (invoke)

| Method | Parameters | Effect |
|---|---|---|
| `SubscribeDevice` | `deviceId: int` | Join `device-{id}` group — receives readings + alerts |
| `UnsubscribeDevice` | `deviceId: int` | Leave `device-{id}` group |
| `SubscribeSession` | `sessionId: int` | Join `session-{id}` group — receives readings only |
| `UnsubscribeSession` | `sessionId: int` | Leave `session-{id}` group |

### Server → Client (listen)

| Event | Payload | Trigger |
|---|---|---|
| `ReceiveReading` | `{readingId, sessionId, timestamp, channel, value, unit}` | Every ~100 ms per channel during simulation |
| `ReceiveAlert` | `{alertId, deviceId, severity, message, createdAt, acknowledged}` | Threshold breach (30 s cooldown per device+channel) |

### Alert thresholds

| Channel | Warning | Critical |
|---|---|---|
| ECG | < −1.5 mV or > 2.5 mV | — |
| SpO₂ | < 90 % | ≤ 85 % |
| Pressure | > 130 mmHg | < 60 mmHg |

---

## EF Core Migrations

```bash
export PATH="$PATH:/usr/local/share/dotnet:$HOME/.dotnet/tools"
cd backend/ClinicalDeviceManagement.Api

# Create a new migration
dotnet ef migrations add <MigrationName>

# Apply to database
dotnet ef database update

# Revert last migration
dotnet ef migrations remove
```

The initial migration `20260601061340_InitialCreate` creates all six tables and indexes. The database is migrated and seeded automatically at API startup via `Program.cs`.

---

## Known Limitations

These are known gaps that do not affect core functionality for the demo.

| Area | Limitation | Impact |
|---|---|---|
| **JWT refresh** | Tokens expire after 8 hours. The app intercepts 401 and redirects to login — no background refresh. | User must re-login after 8 h; not an issue during a demo. |
| **Offline cache** | `sqflite` is imported but the cache layer (`local_cache.dart`) is a stub. | No offline support; all data requires network. |
| **SignalR reconnect** | If the WebSocket drops mid-session and auto-reconnect fires, the client re-joins the hub but not its device/session groups. | Readings stop until user navigates away and back. Rare in normal use. |
| **History pagination** | History playback loads a maximum of 3,000 readings per session in one request. | Sessions longer than ~5 minutes (at 10 Hz per channel = 9,000+ readings) show only the first ~33 seconds of data per channel. |
| **Simulation task leak** | The `SimulationService.ExecuteAsync` poll loop spawns a new `RunDeviceLoopAsync` task every 500 ms per active device. All tasks exit on stop, but there are multiple concurrent generators during a long simulation. | Slightly elevated CPU; no data corruption; does not affect short demos. |
| **Alert cooldown persistence** | The in-memory alert cooldown dictionary is not cleared between simulation restarts within the same server process. | If you stop and immediately restart simulation, the first alert may be delayed by up to 30 s. |
| **Patient detail view** | Tapping a patient in the Patients screen opens the edit sheet, not a session history view. | Patient-to-session history is accessible via the History screen's session list (filter by device). |
| **Role gating in UI** | Role-based restrictions (Admin/Clinician/Tech) are enforced server-side only. The Flutter UI shows all buttons to all roles; the API returns 403 if the role is insufficient. | Cosmetic only; security is enforced at the API layer. |
| **macOS / Android** | The app is primarily tested on Chrome. macOS desktop and Android should work but have not been verified end-to-end. Physical Android requires changing `baseUrl` in `config.dart` to the machine's LAN IP. | Chrome is the submission target; other platforms are bonus. |
| **Export on non-web** | CSV and PDF export use `dart:html` Blob downloads, which is web-only. Running on Android or macOS shows an unsupported error. | Export is web-only by design per assignment scope. |
