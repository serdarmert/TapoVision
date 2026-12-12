# TapoVision

A Windows desktop RTSP camera monitoring suite built with Flutter and `media_kit`, designed for TP-Link Tapo and other standard RTSP IP cameras.

## Features

- **Reliable RTSP Live Streaming** — Powered by `media_kit` (`libmpv`) with TCP RTSP transport, 15-second connection timeout, and automatic reconnect on prolonged buffering or unexpected stream drops.
- **Live Status & Diagnostics** — Real-time stream status badge (`LIVE`, `CONNECTING`, `BUFFERING`, `RECONNECTING`, `OFFLINE`), error overlays with credential redaction, and live decoded resolution readout.
- **Local Recording & Snapshots**
  - Lossless `.mkv` stream recording (`libmpv` `stream-record`) saved to `Videos\TapoVision\` with a live `REC MM:SS` timer badge.
  - One-click PNG snapshots saved to `Pictures\TapoVision\` with an **Open folder** action.
- **Camera Management**
  - Add, edit, remove, and drag-to-reorder cameras in the sidebar.
  - Supports IPv4, hostnames, IPv6, custom RTSP ports, and one-click **HD (`stream1`) / SD (`stream2`)** switching.
  - Credentials are stored securely via `flutter_secure_storage` (Windows Credential Manager) and never written to plaintext preferences.
- **Desktop Ergonomics**
  - Persists window size/position, last selected camera, mute state, and volume level across restarts.
  - Pin window always-on-top, collapsible sidebar, double-click fullscreen focus mode, and fast clean shutdown.
  - Offline-safe native Windows typography (no internet access required on LAN-only monitoring PCs).

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `↑` / `↓` | Switch camera |
| `M` | Mute / Unmute |
| `S` | Save PNG snapshot |
| `V` | Start / Stop `.mkv` recording |
| `R` | Reconnect active stream |
| `B` | Toggle camera sidebar |
| `P` | Pin window always-on-top |
| `F11` / Double-click | Toggle fullscreen |
| `Esc` | Exit fullscreen |
| `F1` | Show keyboard shortcuts |

## Tapo Camera Setup

1. Open the **TP-Link Tapo** mobile app and select your camera.
2. Go to **Device Settings → Advanced Settings → Camera Account** and create a local username and password.
3. Note your camera's local IP address (from **Device Info** or your router).
4. In TapoVision, click **+** and enter the camera name, IP address, port (`554` by default), stream quality (`stream1` for HD or `stream2` for low bandwidth), and your Camera Account credentials.

## Getting Started

### Prerequisites

- Windows 10/11
- [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/desktop) (Dart SDK `>=3.9.0 <4.0.0`)
- Visual Studio with **Desktop development with C++** workload

### Run & Test

```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

### Build Release

```powershell
flutter build windows --release
```

## Project Structure

```text
tapovision/
├── lib/
│   ├── controllers/   # CameraController state management
│   ├── models/        # CameraModel & RTSP URL/host normalization
│   ├── screens/       # SplashScreen, DashboardScreen
│   ├── services/      # RtspService, WindowService, RecordingService, SnapshotService
│   ├── storage/       # CameraStorage (SharedPreferences + FlutterSecureStorage)
│   ├── theme/         # Dark Material 3 theme & color tokens
│   └── widgets/       # Sidebar, tiles, stream viewer, control bar, dialogs
├── test/              # Unit & widget tests
└── windows/           # Windows desktop runner
```
