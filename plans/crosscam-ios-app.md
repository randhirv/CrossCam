---
planStatus:
  planId: plan-crosscam-ios
  title: "CrossCam – Pedestrian Safety Dashcam iOS App"
  status: draft
  planType: feature
  priority: high
  owner: randhir
  stakeholders: []
  tags: [ios, swift, swiftui, avfoundation, safety]
  created: "2026-03-07"
  updated: "2026-03-08T05:48:00.000Z"
  progress: 0
---

# CrossCam – iOS App Implementation Plan

## Overview

A pedestrian safety dashcam app for urban walkers. Always-on rolling video buffer with one-tap recording to preserve footage. Local-only storage, no accounts, no cloud.

---

## Phase 1: Project Scaffolding & Recording Engine (Start Here)

### 1.1 Xcode Project Setup

- Create `CrossCam` Xcode project targeting iOS 17+ (Swift / SwiftUI lifecycle)
- Configure required entitlements & Info.plist keys:
  - **`NSCameraUsageDescription`** — "CrossCam uses the camera to record video for your safety."
  - **`NSMicrophoneUsageDescription`** — "CrossCam records audio alongside video."
  - **`NSLocationWhenInUseUsageDescription`** — "CrossCam captures your location when you tap Record."
  - **`NSPhotoLibraryAddUsageDescription`** — "CrossCam saves recorded clips to your Camera Roll."
  - **Background Modes** (UIBackgroundModes): `audio`, `location` (minimal)
- Set portrait-only orientation lock

#### Files to create:
| File | Purpose |
|------|---------|
| `CrossCamApp.swift` | App entry point |
| `ContentView.swift` | Root view (tab or single-screen router) |

### 1.2 Rolling Buffer Recording Engine

Core class: **`RecordingEngine`** (ObservableObject)

**Architecture:**
- Use `AVCaptureSession` with video + audio inputs
- Output to `AVAssetWriter` in **dual-file rotation** strategy:
  - Two ~70-second segment files writing alternately
  - When segment A reaches ~65s, start segment B, then close A
  - This guarantees at least 60s of lookback at any moment
- Files written to app's `tmp/` directory, auto-cleaned on discard
- Portrait orientation, rear camera, 1080p @ 30fps, AAC audio

**Key properties:**
```
isBuffering: Bool        // true when rolling buffer is active
isRecording: Bool        // true after user taps Record
recordingStartTime: Date?
currentSegmentURLs: [URL]
```

**Key methods:**
```
startBuffer()            // Called on app launch
stopBuffer()             // Called on app termination
startRecording()         // User taps Record — stitch lookback + continue
stopRecording()          // User taps Stop or 10-min max reached
```

**Lookback stitching logic:**
When user taps Record:
1. Identify segment files covering the prior 60 seconds
2. Use `AVMutableComposition` to stitch lookback segments
3. Continue recording forward into same composition output
4. Cap forward recording at 10 minutes
5. Export final clip via `AVAssetExportSession` to Camera Roll

#### Files to create:
| File | Purpose |
|------|---------|
| `RecordingEngine.swift` | Core AVCaptureSession + rolling buffer logic |
| `SegmentManager.swift` | Manages dual-file rotation, cleanup, segment timestamps |

### 1.3 Background Recording

- Register `audio` background mode — keeps AVCaptureSession alive when app is backgrounded
- Handle `scenePhase` changes (`.active` → `.background` → `.active`)
- Resume camera preview when returning to foreground
- Test scenario: incoming phone call during recording must not interrupt capture

### 1.4 Main Screen UI

**Layout:**
- Full-screen live camera preview (`AVCaptureVideoPreviewLayer` wrapped in `UIViewRepresentable`)
- Large circular **Record button** (red, ~80pt) centered at bottom with generous tap target
- During recording: button morphs to **Stop** (square icon, same position)
- "Recording" toast notification on tap (appears briefly at top)
- Elapsed time indicator during active recording

#### Files to create:
| File | Purpose |
|------|---------|
| `CameraPreviewView.swift` | UIViewRepresentable wrapping AVCaptureVideoPreviewLayer |
| `MainRecordingView.swift` | Full-screen camera + Record/Stop button |
| `RecordButtonView.swift` | Animated Record/Stop button component |

### 1.5 Record Tap Actions

On Record tap, trigger simultaneously:
1. **Haptic** — `UIImpactFeedbackGenerator(.heavy)` + `UINotificationFeedbackGenerator(.success)`
2. **System sound** — `AudioServicesPlaySystemSound` (alert tone)
3. **Toast** — SwiftUI overlay "Recording" that auto-dismisses after 2s
4. **GPS snapshot** — Single `CLLocationManager.requestLocation()` call
5. **Reverse geocode** — `CLGeocoder().reverseGeocodeLocation()` → extract intersection/street
6. **Start stitching** lookback + forward recording

---

## Phase 2: Data Layer & Log Screen

### 2.1 Local Database (SwiftData)

**Model: `ClipRecord`**
| Field | Type |
|-------|------|
| `id` | UUID |
| `timestamp` | Date |
| `address` | String (reverse-geocoded) |
| `latitude` | Double |
| `longitude` | Double |
| `duration` | TimeInterval |
| `photoLibraryID` | String (PHAsset localIdentifier) |

#### Files to create:
| File | Purpose |
|------|---------|
| `ClipRecord.swift` | SwiftData model |

### 2.2 Log Screen

**Default: Map view**
- `Map` (MapKit SwiftUI) with `Annotation` pins at each clip location
- Tap pin → show clip details + "Open in Photos" button

**Toggle: List view**
- Sort by: Most Recent (default), Location, Duration
- Each row: timestamp, address, duration, chevron to open in Photos

**Deep-link to Photos:**
- Use `PHAsset` localIdentifier → construct `photos-redirect://` URL or use `PHImageManager` to present

#### Files to create:
| File | Purpose |
|------|---------|
| `LogView.swift` | Container with Map/List toggle |
| `LogMapView.swift` | MapKit annotations |
| `LogListView.swift` | Sortable list |
| `ClipRowView.swift` | Individual clip row component |

---

## Phase 3: Live Activity & Lock Screen Controls

### 3.1 Live Activity

- Create **ActivityKit** widget extension
- Show Record/Stop button on Dynamic Island and Lock Screen
- Display elapsed recording time
- Requires a separate widget extension target in Xcode

#### Files to create:
| File | Purpose |
|------|---------|
| `CrossCamWidgets/` | Widget extension target |
| `RecordingActivity.swift` | ActivityAttributes definition |
| `RecordingLiveActivity.swift` | Live Activity UI |

---

## Phase 4: Polish & Edge Cases

- Handle permission denials gracefully (camera, mic, location, photos)
- Handle storage-full scenarios
- Auto-stop at 10-minute cap with notification
- Clean up temp segment files aggressively
- Test background → foreground transitions
- Test incoming call during recording
- Test low-memory warnings
- App icon & launch screen

---

## iOS Entitlements & Developer Account Requirements

| Requirement | Where to Configure |
|------------|-------------------|
| Camera & Microphone access | Info.plist (usage descriptions) |
| Background Modes: Audio | Xcode → Signing & Capabilities |
| Photo Library Add-only | Info.plist (`NSPhotoLibraryAddUsageDescription`) |
| Location When In Use | Info.plist + entitlement |
| ActivityKit (Live Activities) | Xcode → Signing & Capabilities (widget extension) |
| Push Notifications (for Live Activity updates) | Apple Developer Portal — enable for App ID |

**No special Apple review flags needed** — this doesn't use continuous background location or require HealthKit, etc.

---

## Build Order (Recommended)

```
Phase 1.1  →  Project scaffold + entitlements
Phase 1.2  →  RecordingEngine + SegmentManager (core logic)
Phase 1.3  →  Background recording support
Phase 1.4  →  Main screen UI (preview + button)
Phase 1.5  →  Record tap actions (haptic, sound, GPS, geocode, save)
Phase 2.1  →  SwiftData model
Phase 2.2  →  Log screen (map + list)
Phase 3.1  →  Live Activity (widget extension)
Phase 4    →  Polish & edge cases
```

Each phase is testable independently on a real device.

---

## Key Technical Risks

| Risk | Mitigation |
|------|-----------|
| Rolling buffer memory pressure | Write to disk, not memory; use hardware-accelerated encoding (H.264) |
| Background recording killed by iOS | Audio background mode keeps process alive; test extensively |
| Stitching latency on Record tap | Pre-index segment timestamps; use `AVMutableComposition` (fast, no re-encode) |
| 10-min clip export time | Export async; show progress indicator; use `passthrough` preset when possible |
| Reverse geocode rate limits | Cache result; single call per recording only |

---

## Out of Scope (v1)

- Cloud sync / backup
- User accounts
- Video editing or annotation
- Continuous GPS tracking
- Social sharing features
- Android version
