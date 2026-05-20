---
planStatus:
  planId: plan-crosscam-xcode-setup
  title: "CrossCam – Xcode CLI Workflow Setup"
  status: draft
  planType: system-design
  priority: high
  owner: randhir
  stakeholders: []
  tags: [ios, xcode, tooling]
  created: "2026-03-08"
  updated: "2026-03-08T06:00:00.000Z"
  progress: 0
---

# CrossCam – Xcode CLI Workflow Setup

## Goal

Enable Claude Code to create, configure, build, and test the CrossCam iOS project entirely from the command line — no manual Xcode GUI steps required.

## Approach: XcodeGen + xcodebuild

### Step 1: Install XcodeGen

```bash
brew install xcodegen
```

One-time setup. XcodeGen reads a `project.yml` file and generates a complete `.xcodeproj`.

### Step 2: Project Structure

```
CrossCam/
├── project.yml              # XcodeGen project definition
├── CrossCam/
│   ├── CrossCamApp.swift
│   ├── RecordingEngine.swift
│   ├── SegmentManager.swift
│   ├── CameraPreviewView.swift
│   ├── MainRecordingView.swift
│   ├── RecordButtonView.swift
│   ├── Info.plist
│   └── CrossCam.entitlements
└── CrossCam.xcodeproj/      # Generated (gitignored)
```

### Step 3: project.yml

The YAML file defines:
- Target name, platform (iOS 17+), Swift sources
- Info.plist path and privacy usage descriptions
- Background modes entitlement (audio)
- Frameworks: AVFoundation, CoreLocation, Photos, AudioToolbox
- Build settings (portrait only, Swift 6, etc.)

### Step 4: CLI Workflow

```bash
# Generate Xcode project
cd CrossCam && xcodegen generate

# Build for simulator
xcodebuild -project CrossCam.xcodeproj \
  -scheme CrossCam \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  build

# Build for device (requires signing)
xcodebuild -project CrossCam.xcodeproj \
  -scheme CrossCam \
  -destination 'generic/platform=iOS' \
  -allowProvisioningUpdates \
  build
```

### Step 5: Entitlements File

Create `CrossCam.entitlements` with background audio mode.

## What This Enables

- **I edit Swift files + project.yml** → regenerate → build → catch errors
- **Full feedback loop** without opening Xcode
- **You open the generated .xcodeproj in Xcode** whenever you want to run on device or use Xcode features
- **Both workflows coexist** — XcodeGen regeneration is non-destructive

## Alternative Considered: Tuist

Tuist is more powerful but heavier. XcodeGen is simpler, widely adopted, and sufficient for this project.
