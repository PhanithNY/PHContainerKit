#if canImport(UIKit)
import UIKit

struct ContainerCornerRadii: Equatable {
  let topLeft: CGFloat
  let topRight: CGFloat
  let bottomLeft: CGFloat
  let bottomRight: CGFloat

  init(topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
    self.topLeft = topLeft
    self.topRight = topRight
    self.bottomLeft = bottomLeft
    self.bottomRight = bottomRight
  }

  init(uniform radius: CGFloat) {
    self.init(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius)
  }

  var maximum: CGFloat { max(topLeft, topRight, bottomLeft, bottomRight) }
}

/// Resolves corners on the stationary container so translating a child does not
/// change its rounding. This view never clips the sliding panels.
final class CornerResolvingView: UIView {
  var radiiDidChange: (() -> Void)?
  private(set) var resolvedRadii: ContainerCornerRadii?
  var usesConcentricCorners = false {
    didSet {
      guard usesConcentricCorners != oldValue else { return }
      if #available(iOS 26.0, *) {
        cornerConfiguration = usesConcentricCorners
          ? .corners(radius: .containerConcentric())
          : .corners(radius: .fixed(0))
      }
      if !usesConcentricCorners { resolvedRadii = nil }
      setNeedsLayout()
    }
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let radii: ContainerCornerRadii?
    if #available(iOS 26.0, *), usesConcentricCorners, window != nil {
      // Reading each corner in layoutSubviews also lets UIKit invalidate this
      // view when the effective corner geometry changes without a size change.
      radii = ContainerCornerRadii(
        topLeft: effectiveRadius(corner: .topLeft),
        topRight: effectiveRadius(corner: .topRight),
        bottomLeft: effectiveRadius(corner: .bottomLeft),
        bottomRight: effectiveRadius(corner: .bottomRight)
      )
    } else {
      radii = nil
    }
    guard radii != resolvedRadii else { return }
    resolvedRadii = radii
    radiiDidChange?()
  }
}
#endif
