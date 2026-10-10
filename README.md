# PHContainerKit

`PHContainerKit` is a lightweight Swift package for side-container navigation logic.

It provides:
- Routing commands (`left`, `right`, `main`)
- Reusable UIKit container controller
- Deterministic lifecycle/gesture decision helpers

## Public API

- `SideContainerViewController`: ready-to-use `UIViewController` container for left/main/right controllers.
- `MainContainerRouting`: protocol for external navigation commands (`showLeftController`, `showRightController`, `showMainController`).
- `ContainerTabLocation`: current location (`left`, `center`, `right`).
- `MainContainerLifecycleMachine`: deterministic transition state machine.
- `MainContainerGestureDecider`: gesture translation/velocity target decision helper.

## Installation

### Xcode (Local Package)
1. Open your app project in Xcode.
2. Go to `File` -> `Add Package Dependencies...`
3. Choose `Add Local...`
4. Select `/Users/suykorng/Developer/iBoard/PHContainerKit`

### Swift Package Manager
```swift
dependencies: [
  .package(path: "../PHContainerKit")
]
```

## Usage

### 1) Create Container
```swift
import UIKit
import PHContainerKit

let leftVC = StatsViewController()
let mainVC = HomeViewController()
let rightVC = SettingsViewController()

let left = UINavigationController(rootViewController: leftVC)
let main = UINavigationController(rootViewController: mainVC)
let right = UINavigationController(rootViewController: rightVC)

let root = SideContainerViewController(
  leftViewController: left,
  mainViewController: main,
  rightViewController: right
)

root.cornerRadius = 16
root.drawerWidth = 0.9
root.animationDuration = 0.45

leftVC.containerRouter = root
mainVC.containerRouter = root
rightVC.containerRouter = root

window.rootViewController = root
window.makeKeyAndVisible()
```

### 2) Use Routing In Child Controller
```swift
import PHContainerKit

final class HomeViewController: UIViewController {
  weak var containerRouter: MainContainerRouting?

  @objc private func showLeft() {
    containerRouter?.showLeftController()
  }
}
```

### 3) Configuration

`SideContainerViewController` supports:
- `cornerRadius`: fixed radius for left/main/right controller views (also the fallback on older systems).
- `usesConcentricCorners`: opt in to independent, window-concentric corners on iOS 26+. Defaults to `false` for compatibility. The stationary container resolves all four radii, and the panels keep those radii while sliding. Their existing rounded-edge selection is preserved. iOS 12–25 continues to use `cornerRadius`.

- `drawerWidth`: side panel width ratio (`0.4...1.0`).
- `animationDuration`, `animationOptions`, `dampingAnimation`.
- `setPanEnabled(_:)` to enable/disable pan gesture handling.

Panel content retains its horizontal safe-area padding during interactive dragging and completion animations. The container compensates only the padding lost as a panel moves away from a window edge, retaining the child's existing additional insets. Resizing uses untransformed bounds and centers so previously translated panels return to the correct position.

```swift
root.cornerRadius = 16 // Fallback on older systems.
root.usesConcentricCorners = true
```

### 4) Lifecycle Helper (Optional)
```swift
import PHContainerKit

var machine = MainContainerLifecycleMachine(currentTab: .center)
let transition = machine.beginTransition(to: .left)   // from center -> left
_ = machine.finishTransition()                        // currentTab becomes .left
```

### 5) Gesture Helper (Optional)
```swift
import PHContainerKit

let target = MainContainerGestureDecider.targetTab(
  currentTab: .center,
  translationX: -180,
  velocityX: -200,
  drawerWidth: 300
)
// target == .right
```

## Validation

Run package tests:

```bash
cd PHContainerKit
swift test
```

On iOS 27.1 and later, navigation content also follows the panel's horizontal safe area when system occlusions change during a transition. This preserves content sizing on iPhone Duo without changing top/bottom insets or caller-supplied padding. Content compensation is removed when the panel detaches.
