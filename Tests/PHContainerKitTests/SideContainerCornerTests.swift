#if canImport(UIKit)
import UIKit
import XCTest
@testable import PHContainerKit

final class SideContainerCornerTests: XCTestCase {
  @MainActor
  func testFixedCornersKeepExistingRoundedEdgesAndClampNegativeRadius() {
    let container = makeContainer()
    container.cornerRadius = 24
    container.loadViewIfNeeded()
    XCTAssertFalse(container.usesConcentricCorners)
    assertCorners(container, radii: ContainerCornerRadii(uniform: 24))
    XCTAssertFalse(container.view.clipsToBounds)
    container.cornerRadius = -10
    XCTAssertEqual(container.cornerRadius, 0)
    assertCorners(container, radii: ContainerCornerRadii(uniform: 0))
    XCTAssertFalse(container.mainViewController.view.clipsToBounds)
  }

  @MainActor
  func testConcentricCornersFallBackUntilAttachedAndWhenDisabled() {
    let container = makeContainer()
    container.cornerRadius = 18
    container.usesConcentricCorners = true
    container.loadViewIfNeeded()
    container.view.layoutIfNeeded()
    assertCorners(container, radii: ContainerCornerRadii(uniform: 18))
    container.usesConcentricCorners = false
    assertCorners(container, radii: ContainerCornerRadii(uniform: 18))
  }

  @MainActor
  func testUnevenCornersFollowContainerGeometryAndStayStableDuringAnimations() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("Concentric corners require iOS 26") }
    for style in [SideContainerViewController.TransitionStyle.twitter, .drawer] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
      let host = UIViewController()
      window.rootViewController = host
      let container = makeContainer()
      container.style = style
      container.drawerWidth = 0.8
      container.cornerRadius = 16
      container.usesConcentricCorners = true
      host.addChild(container)
      host.view.addSubview(container.view)
      container.view.frame = host.view.bounds
      container.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      container.didMove(toParent: host)
      window.isHidden = false
      defer { window.isHidden = true }

      let first = ContainerCornerRadii(topLeft: 12, topRight: 28, bottomLeft: 36, bottomRight: 52)
      setCorners(first, on: host.view)
      window.layoutIfNeeded()
      container.view.layoutIfNeeded()
      assertCorners(container, radii: first)
      XCTAssertFalse(container.view.clipsToBounds, "The container must not clip moving panels")

      // A geometry change can occur without changing the container's size.
      let second = ContainerCornerRadii(topLeft: 48, topRight: 20, bottomLeft: 32, bottomRight: 8)
      setCorners(second, on: host.view)
      window.layoutIfNeeded()
      container.view.layoutIfNeeded()
      assertCorners(container, radii: second)

      container.animationDuration = 0.08
      let width = container.view.bounds.width * container.drawerWidth
      for destination in [ContainerTabLocation.left, .center, .right, .center] {
        switch destination {
        case .left: container.showLeftController()
        case .center: container.showMainController()
        case .right: container.showRightController()
        }
        assertCorners(container, radii: second)
        XCTAssertEqual(container.tabLocation, destination)
        XCTAssertEqual(container.mainViewController.view.isUserInteractionEnabled, destination == .center)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
        assertCorners(container, radii: second)
        let expectedMainX: CGFloat = destination == .left ? width : destination == .right ? -width * 0.25 : 0
        XCTAssertEqual(container.mainViewController.view.transform.tx, expectedMainX, accuracy: 0.01)
        XCTAssertEqual(container.rightViewController.view.transform.tx, destination == .right ? -width : 0, accuracy: 0.01)
      }

      // Resizing an open panel must retain its destination and corner mapping.
      container.showLeftController()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
      container.view.frame = CGRect(x: 0, y: 0, width: 320, height: 600)
      container.view.layoutIfNeeded()
      XCTAssertEqual(container.tabLocation, .left)
      XCTAssertEqual(container.mainViewController.view.transform.tx, 320 * container.drawerWidth, accuracy: 0.01)
      let resizedRadii = try XCTUnwrap((container.view as? CornerResolvingView)?.resolvedRadii)
      assertCorners(container, radii: resizedRadii)
      XCTAssertFalse(container.mainViewController.view.isUserInteractionEnabled)
      container.showMainController()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))

      container.usesConcentricCorners = false
      assertCorners(container, radii: ContainerCornerRadii(uniform: 16))
      container.usesConcentricCorners = true
      container.view.layoutIfNeeded()
      assertCorners(container, radii: try XCTUnwrap((container.view as? CornerResolvingView)?.resolvedRadii))
      container.view.removeFromSuperview()
      container.view.layoutIfNeeded()
      assertCorners(container, radii: ContainerCornerRadii(uniform: 16))
    }
  }

  @MainActor
  private func makeContainer() -> SideContainerViewController {
    SideContainerViewController(leftViewController: UIViewController(), mainViewController: UIViewController(), rightViewController: UIViewController())
  }

  @available(iOS 26.0, *)
  @MainActor
  private func setCorners(_ radii: ContainerCornerRadii, on view: UIView) {
    view.cornerConfiguration = .corners(
      topLeftRadius: .fixed(radii.topLeft), topRightRadius: .fixed(radii.topRight),
      bottomLeftRadius: .fixed(radii.bottomLeft), bottomRightRadius: .fixed(radii.bottomRight)
    )
  }

  @MainActor
  private func assertCorners(_ container: SideContainerViewController, radii: ContainerCornerRadii, file: StaticString = #filePath, line: UInt = #line) {
    let panels: [(UIView, CACornerMask)] = [
      (container.leftViewController.view, [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]),
      (container.mainViewController.view, [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]),
      (container.rightViewController.view, [.layerMinXMinYCorner, .layerMinXMaxYCorner])
    ]
    for (panel, mask) in panels {
      XCTAssertEqual(panel.layer.maskedCorners, mask, file: file, line: line)
      if #available(iOS 26.0, *) {
        let corners: [(UIRectCorner, CACornerMask, CGFloat)] = [
          (.topLeft, .layerMinXMinYCorner, radii.topLeft), (.topRight, .layerMaxXMinYCorner, radii.topRight),
          (.bottomLeft, .layerMinXMaxYCorner, radii.bottomLeft), (.bottomRight, .layerMaxXMaxYCorner, radii.bottomRight)
        ]
        for (corner, layerCorner, radius) in corners {
          XCTAssertEqual(panel.effectiveRadius(corner: corner), mask.contains(layerCorner) ? radius : 0, accuracy: 0.01, file: file, line: line)
        }
      } else {
        XCTAssertEqual(panel.layer.cornerRadius, radii.maximum, accuracy: 0.01, file: file, line: line)
      }
    }
  }
}
#endif
