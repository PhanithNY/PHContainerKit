# PHContainerKit

## What This Is

A lightweight Swift package providing side-container (drawer) navigation logic for iOS/macOS apps. It handles left/main/right panel routing, lifecycle transitions, and gesture-based navigation decisions.

## Project Structure

```
PHContainerKit/
├── Package.swift                          # SPM manifest (Swift 5.10, iOS 12+, macOS 13+)
├── Sources/PHContainerKit/
│   └── MainContainerCore.swift            # All core types (protocol, enums, structs)
└── Tests/PHContainerKitTests/
    └── MainContainerCoreTests.swift        # XCTest suite
```

## Build & Test

```bash
swift build    # Build the package
swift test     # Run all tests
```

No external dependencies. Uses only Swift standard library and Foundation.

## Public API

| Type | Purpose |
|------|---------|
| `MainContainerRouting` | Protocol — navigation commands (`showLeftController`, `showRightController`, `showMainController`) |
| `ContainerTabLocation` | Enum — `.left`, `.center`, `.right` |
| `AppearanceTransition` | Struct — represents a from/to tab transition |
| `MainContainerLifecycleMachine` | Struct — deterministic state machine for tab transitions (`beginTransition`, `finishTransition`, `cancelTransition`) |
| `MainContainerGestureDecider` | Enum (namespace) — static helper to resolve gesture translation/velocity into a target tab |

## Architecture Notes

- **No UIKit in this target.** The core logic is pure Swift with no UI framework imports. A `SideContainerViewController` (UIKit container) is planned/exists in consuming apps but is not part of this package yet.
- `MainContainerLifecycleMachine` is a **value type** (struct). It uses `mutating` functions — callers must use `var`, not `let`.
- `MainContainerGestureDecider` uses an **enum with no cases** as a namespace for static methods.
- Transitions are guarded: `beginTransition` returns `nil` if a transition is already active or the destination equals the current tab.

## Conventions

- All public types live in `Sources/PHContainerKit/`. Add new files to this directory.
- Tests go in `Tests/PHContainerKitTests/`.
- Keep the package dependency-free. Do not add external dependencies without explicit approval.
- Target Swift 5.10. Use `Equatable` conformance on public types for testability.
- Run `swift test` to validate changes before committing.
