import XCTest
@testable import PHContainerKit

final class MainContainerCoreTests: XCTestCase {
  func testBeginTransitionCreatesPair() {
    var machine = MainContainerLifecycleMachine(currentTab: .center)
    
    let transition = machine.beginTransition(to: .left)
    
    XCTAssertEqual(transition, AppearanceTransition(from: .center, to: .left))
    XCTAssertEqual(machine.activeTransition, transition)
    XCTAssertEqual(machine.currentTab, .center)
  }
  
  func testFinishTransitionUpdatesCurrentTab() {
    var machine = MainContainerLifecycleMachine(currentTab: .center)
    _ = machine.beginTransition(to: .right)
    
    let ended = machine.finishTransition()
    
    XCTAssertEqual(ended, AppearanceTransition(from: .center, to: .right))
    XCTAssertEqual(machine.currentTab, .right)
    XCTAssertNil(machine.activeTransition)
  }
  
  func testBeginTransitionIgnoresSameDestination() {
    var machine = MainContainerLifecycleMachine(currentTab: .left)
    
    let transition = machine.beginTransition(to: .left)
    
    XCTAssertNil(transition)
    XCTAssertEqual(machine.currentTab, .left)
    XCTAssertNil(machine.activeTransition)
  }
  
  func testGestureDecisionPrefersVelocity() {
    let target = MainContainerGestureDecider.targetTab(
      currentTab: .center,
      translationX: 20,
      velocityX: 900,
      drawerWidth: 300
    )
    
    XCTAssertEqual(target, .left)
  }
  
  func testGestureDecisionUsesDistanceWhenVelocityIsLow() {
    let target = MainContainerGestureDecider.targetTab(
      currentTab: .center,
      translationX: -180,
      velocityX: -200,
      drawerWidth: 300
    )
    
    XCTAssertEqual(target, .right)
  }
  
  func testGestureDecisionKeepsCurrentTabWhenUnderThreshold() {
    let target = MainContainerGestureDecider.targetTab(
      currentTab: .right,
      translationX: 100,
      velocityX: 120,
      drawerWidth: 300
    )
    
    XCTAssertEqual(target, .right)
  }
}
