# CrossCam — Claude Instructions

## Testing (Mandatory)

Every code change must include tests. No exceptions.

### Rules
- **Bug fix** → add a regression test that would have caught it before the fix.
- **New feature** → add unit tests for logic + UI tests for any new screen or flow.
- **Refactor** → ensure existing tests still pass; add tests for any new behavior.

### Test targets
| Target | Type | Run on |
|--------|------|--------|
| `CrossCamTests` | XCTest unit | Simulator |
| `CrossCamUITests` | XCTest UI | Simulator |

### What to test
- `SegmentManager` — all state transitions (begin, finalize, rotate, prune, deleteAll)
- `ClipRecord` — model initialization, field values, ID uniqueness
- `RecordingEngine` state machine — use `@Published` property observation where AVFoundation can't be mocked
- UI flows — tab navigation, picker state, any new screen added

### What NOT to test
- AVCaptureSession internals (hardware-only, can't run on simulator)
- AVAssetWriter I/O (integration concern, covered by device testing)

---

## Architecture

**RecordingEngine** is the single source of truth for all AV state.
- All writer state accessed exclusively on `writerQueue` (serial).
- All `@Published` mutations on `MainActor`.
- `captureSession` is a `let` — configure it once via `sessionConfigured` guard.

**SegmentManager** is writerQueue-only. No internal locking. Callers own the queue contract.

**No concurrent queues** owned by the app — only `sessionQueue` (serial) and `writerQueue` (serial).

---

## Known Issue Tracking

Issues are tagged inline as `// ISSUE-NNN` comments.
When fixing a bug, tag it and add a corresponding regression test referencing the same tag.

---

## Dependency Rules

- No third-party dependencies.
- AVFoundation, SwiftData, PhotosKit, ActivityKit, CoreLocation, MapKit only.
- All infrastructure on-device — no network calls except reverse geocoding (CLGeocoder).
