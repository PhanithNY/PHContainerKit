#if canImport(UIKit)
import UIKit
import XCTest
@testable import PHContainerKit

private final class TestPanGesture: UIPanGestureRecognizer {
  var translationX: CGFloat = 0
  var simulatedState: UIGestureRecognizer.State = .changed
  override var state: UIGestureRecognizer.State {
    get { simulatedState }
    set { simulatedState = newValue }
  }
  override func translation(in view: UIView?) -> CGPoint { CGPoint(x: translationX, y: 0) }
  override func velocity(in view: UIView?) -> CGPoint { .zero }
}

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
      XCTAssertEqual(container.mainViewController.view.frame.minX, 320 * container.drawerWidth, accuracy: 0.01)
      XCTAssertEqual(container.leftViewController.view.frame.minX, 0, accuracy: 0.01)
      let resizedRadii = try XCTUnwrap((container.view as? CornerResolvingView)?.resolvedRadii)
      assertCorners(container, radii: resizedRadii)
      XCTAssertFalse(container.mainViewController.view.isUserInteractionEnabled)
      container.showMainController()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
      XCTAssertEqual(container.mainViewController.view.frame, container.view.bounds)
      XCTAssertEqual(container.rightViewController.view.frame.minX, 320 * container.drawerWidth, accuracy: 0.01)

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
  func testInteractiveTranslationsDoNotShrinkChildSafeAreaContent() {
    for concentric in [false, true] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
      let host = UIViewController()
      host.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 60)
      window.rootViewController = host
      let contents = (0..<3).map { _ in makeScrollableContent() }
      let contentInsets = UIEdgeInsets(top: 4, left: 5, bottom: 6, right: 8)
      for content in contents { content.controller.additionalSafeAreaInsets = contentInsets }
      let navigationControllers = contents.map { UINavigationController(rootViewController: $0.controller) }
      let callerInsets = UIEdgeInsets(top: 8, left: 7, bottom: 11, right: 9)
      for navigation in navigationControllers { navigation.additionalSafeAreaInsets = callerInsets }
      let container = SideContainerViewController(leftViewController: navigationControllers[0], mainViewController: navigationControllers[1], rightViewController: navigationControllers[2])
      container.usesConcentricCorners = concentric
      container.animationDuration = 0.08
      host.addChild(container)
      host.view.addSubview(container.view)
      container.view.frame = host.view.bounds
      container.didMove(toParent: host)
      window.isHidden = false
      defer { window.isHidden = true }
      window.layoutIfNeeded()
      container.view.layoutIfNeeded()
      for content in contents { content.controller.view.layoutIfNeeded() }
      let initialWidths = contents.map { $0.box.bounds.width }
      let initialSizes = navigationControllers.map { $0.view.bounds.size }
      let pan = TestPanGesture()

      func assertStableContent(file: StaticString = #filePath, line: UInt = #line) {
        window.layoutIfNeeded()
        for (index, content) in contents.enumerated() {
          content.controller.view.layoutIfNeeded()
          XCTAssertEqual(content.box.bounds.width, initialWidths[index], accuracy: 0.01, file: file, line: line)
          XCTAssertEqual(navigationControllers[index].view.bounds.size, initialSizes[index], file: file, line: line)
          XCTAssertEqual(content.controller.additionalSafeAreaInsets.top, contentInsets.top, file: file, line: line)
          XCTAssertEqual(content.controller.additionalSafeAreaInsets.bottom, contentInsets.bottom, file: file, line: line)
          XCTAssertEqual(navigationControllers[index].additionalSafeAreaInsets.top, callerInsets.top, file: file, line: line)
          XCTAssertEqual(navigationControllers[index].additionalSafeAreaInsets.bottom, callerInsets.bottom, file: file, line: line)
        }
      }

      for translation: CGFloat in [30, 90, 160, 280, 0, -30, -90, -280, 0] {
        pan.translationX = translation
        container.perform(NSSelectorFromString("drawerPanHandler:"), with: pan)
        assertStableContent()
      }
      for destination in [ContainerTabLocation.left, .center, .right, .center] {
        switch destination {
        case .left: container.showLeftController()
        case .center: container.showMainController()
        case .right: container.showRightController()
        }
        for _ in 0..<5 {
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.025))
          assertStableContent()
          for (index, content) in contents.enumerated() {
            if let presentation = content.box.layer.presentation() {
              XCTAssertEqual(presentation.bounds.width, initialWidths[index], accuracy: 0.01)
            }
          }
        }
      }
      pan.translationX = 75
      container.perform(NSSelectorFromString("drawerPanHandler:"), with: pan)
      pan.translationX = 0
      pan.simulatedState = .cancelled
      container.perform(NSSelectorFromString("drawerPanHandler:"), with: pan)
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
      assertStableContent()
      XCTAssertEqual(container.tabLocation, .center)
      XCTAssertEqual(navigationControllers[1].additionalSafeAreaInsets, callerInsets)
      XCTAssertEqual(contents[1].controller.additionalSafeAreaInsets, contentInsets)
      container.view.removeFromSuperview()
      window.layoutIfNeeded()
      for content in contents {
        XCTAssertEqual(content.controller.additionalSafeAreaInsets, contentInsets, "Detach must remove only the container's content compensation")
      }
    }
  }

  @MainActor
  private func makeScrollableContent() -> (controller: UIViewController, box: UIView) {
    let controller = UIViewController()
    let scroll = UIScrollView()
    let content = UIView()
    let box = UIView()
    for view in [scroll, content, box] { view.translatesAutoresizingMaskIntoConstraints = false }
    controller.view.addSubview(scroll)
    scroll.addSubview(content)
    content.addSubview(box)
    NSLayoutConstraint.activate([
      scroll.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
      scroll.topAnchor.constraint(equalTo: controller.view.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
      content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
      content.heightAnchor.constraint(equalToConstant: 1200),
      box.leadingAnchor.constraint(equalTo: content.safeAreaLayoutGuide.leadingAnchor),
      box.trailingAnchor.constraint(equalTo: content.safeAreaLayoutGuide.trailingAnchor),
      box.topAnchor.constraint(equalTo: content.topAnchor),
      box.heightAnchor.constraint(equalToConstant: 44)
    ])
    return (controller, box)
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
