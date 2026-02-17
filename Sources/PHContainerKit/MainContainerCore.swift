public protocol MainContainerRouting: AnyObject {
  func showLeftController()
  func showRightController()
  func showMainController()
}

public enum ContainerTabLocation: Equatable {
  case left
  case center
  case right
}

public struct AppearanceTransition: Equatable {
  public let from: ContainerTabLocation
  public let to: ContainerTabLocation
  
  public init(from: ContainerTabLocation, to: ContainerTabLocation) {
    self.from = from
    self.to = to
  }
}

public struct MainContainerLifecycleMachine {
  public private(set) var currentTab: ContainerTabLocation
  public private(set) var activeTransition: AppearanceTransition?
  
  public init(currentTab: ContainerTabLocation = .center) {
    self.currentTab = currentTab
    self.activeTransition = nil
  }
  
  public mutating func beginTransition(to destination: ContainerTabLocation) -> AppearanceTransition? {
    guard activeTransition == nil else { return nil }
    guard destination != currentTab else { return nil }
    
    let transition = AppearanceTransition(from: currentTab, to: destination)
    activeTransition = transition
    return transition
  }
  
  @discardableResult
  public mutating func finishTransition() -> AppearanceTransition? {
    guard let transition = activeTransition else { return nil }
    currentTab = transition.to
    activeTransition = nil
    return transition
  }
  
  @discardableResult
  public mutating func cancelTransition() -> AppearanceTransition? {
    let transition = activeTransition
    activeTransition = nil
    return transition
  }
}

public enum MainContainerGestureDecider {
  public static func targetTab(
    currentTab: ContainerTabLocation,
    translationX: Double,
    velocityX: Double,
    drawerWidth: Double,
    velocityThreshold: Double = 500
  ) -> ContainerTabLocation {
    guard drawerWidth > 0 else { return currentTab }
    
    if abs(velocityX) > velocityThreshold {
      switch currentTab {
      case .left:
        return translationX > 0 ? .left : .center
      case .center:
        return translationX > 0 ? .left : .right
      case .right:
        return translationX > 0 ? .center : .right
      }
    }
    
    if abs(translationX) >= drawerWidth / 2 {
      switch currentTab {
      case .left:
        return translationX > 0 ? .left : .center
      case .center:
        return translationX > 0 ? .left : .right
      case .right:
        return translationX > 0 ? .center : .right
      }
    }
    
    return currentTab
  }
}
