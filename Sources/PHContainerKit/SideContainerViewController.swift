#if canImport(UIKit)
import UIKit

public final class SideContainerViewController: UIViewController, MainContainerRouting {
  public static let didSwitchTabLocationNotificationName = Notification.Name("didSwitchTabLocationNotificationName")
  public static let transformDidChangeNotificationName = Notification.Name(rawValue: String(describing: SideContainerViewController.self))
  
  public enum TransitionStyle {
    case drawer
    case twitter
  }
  
  public var progressHandler: ((CGFloat) -> Void)?
  public var animationOptions: UIView.AnimationOptions = .curveLinear
  public var animationDuration: TimeInterval = 0.5
  public var dampingAnimation: CGFloat = 1
  
  /// Corner radius applied to left, main, and right child view controllers.
  public var cornerRadius: CGFloat = 0 {
    didSet {
      cornerRadius = max(0, cornerRadius)
      applyCornerRadius()
    }
  }
  
  /// Resolves each window corner independently on iOS 26 and later.
  /// Panel radii follow the container, not their animated positions. Earlier
  /// systems (and views not attached to a window) use `cornerRadius`.
  public var usesConcentricCorners: Bool = false {
    didSet { applyCornerRadius() }
  }

  public var allowStatusBarToMove: Bool = true {
    didSet {
      if style == .drawer && allowStatusBarToMove {
        allowStatusBarToMove = false
      }
    }
  }
  
  public var drawerWidth: CGFloat = 1.0 {
    didSet {
      drawerWidth = min(max(drawerWidth, 0.4), 1.0)
      relayoutForCurrentState()
    }
  }
  
  public var style: TransitionStyle = .twitter {
    didSet {
      if style == .drawer {
        allowStatusBarToMove = false
      }
    }
  }
  
  public var transformPercentage: CGFloat = 1 {
    didSet {
      progressHandler?(transformPercentage)
      notificationCenter.post(name: Self.transformDidChangeNotificationName, object: self)
    }
  }
  
  public var tabLocation: ContainerTabLocation = .center {
    didSet {
      if tabLocation == .right && tabLocation != oldValue {
        notificationCenter.post(name: Self.didSwitchTabLocationNotificationName, object: self)
      }
    }
  }
  
  public let rightViewController: UIViewController
  public let leftViewController: UIViewController
  public let mainViewController: UIViewController
  
  private let notificationCenter: NotificationCenter
  private var isAppearanceUpdateBegun = false
  private(set) var panGesture: UIPanGestureRecognizer!
  private(set) var isPanEnabled = true
  private var drawerWidthPoints: CGFloat { view.bounds.width * drawerWidth }
  private let offset: CGFloat = 0.25
  private weak var appearingViewController: UIViewController?
  private weak var disappearingViewController: UIViewController?
  private var lastLaidOutSize: CGSize = .zero
  private var safeAreaCompensations: [ObjectIdentifier: UIEdgeInsets] = [:]
  private struct ContentSafeAreaCompensation {
    weak var controller: UIViewController?
    var insets: UIEdgeInsets
    var observer: ContentSafeAreaObserver
  }
  private var isUpdatingContentSafeAreas = false
  private var contentSafeAreaCompensations: [ObjectIdentifier: ContentSafeAreaCompensation] = [:]
  
  private lazy var transparentView: UIView = {
    let view = UIView()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.6)
    return view
  }()
  
  private lazy var middleTransparentView: UIView = {
    let view = UIView()
    view.backgroundColor = UIColor.black.withAlphaComponent(0.6)
    view.alpha = 0.0
    return view
  }()
  
  public init(
    leftViewController: UIViewController,
    mainViewController: UIViewController,
    rightViewController: UIViewController,
    notificationCenter: NotificationCenter = .default
  ) {
    self.leftViewController = leftViewController
    self.mainViewController = mainViewController
    self.rightViewController = rightViewController
    self.notificationCenter = notificationCenter
    super.init(nibName: nil, bundle: nil)
  }
  
  @available(*, unavailable)
  public required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }
  
  public override func loadView() {
    let containerView = CornerResolvingView()
    containerView.radiiDidChange = { [weak self] in
      self?.applyCornerRadius()
    }
    view = containerView
    configureViewControllers()
    addPan()
  }
  
  public override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    if view.bounds.size != lastLaidOutSize {
      lastLaidOutSize = view.bounds.size
      relayoutForCurrentState()
    }
    updatePanelSafeAreas()
  }
  
  public override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    updatePanelSafeAreas()
  }

  public override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
    super.viewWillTransition(to: size, with: coordinator)
    coordinator.animate { [weak self] _ in
      self?.relayoutForCurrentState()
    }
  }
  
  deinit {
    for compensation in contentSafeAreaCompensations.values {
      restoreContentSafeArea(compensation)
    }
    removeChildController(vc: mainViewController)
    removeChildController(vc: leftViewController)
    removeChildController(vc: rightViewController)
  }
  
  public final func setPanEnabled(_ enable: Bool) {
    isPanEnabled = enable
  }
  
  public final func showLeftController() {
    handleGestureStarted()
    let source = tabLocation
    tabLocation = .left
    beginAppearanceTransitionIfNeeded(from: source, to: tabLocation)
    mainViewController.view.isUserInteractionEnabled = false
    performAnimation(for: .init(translationX: drawerWidthPoints, y: 0))
  }
  
  public final func showRightController() {
    handleGestureStarted()
    let source = tabLocation
    tabLocation = .right
    beginAppearanceTransitionIfNeeded(from: source, to: tabLocation)
    mainViewController.view.isUserInteractionEnabled = false
    performAnimation(for: .init(translationX: -drawerWidthPoints, y: 0))
  }
  
  public final func showMainController() {
    let source = tabLocation
    tabLocation = .center
    beginAppearanceTransitionIfNeeded(from: source, to: tabLocation)
    mainViewController.view.isUserInteractionEnabled = true
    performAnimation(for: .identity)
  }
  
  private func removeChildController(vc: UIViewController) {
    if let compensation = safeAreaCompensations.removeValue(forKey: ObjectIdentifier(vc)) {
      var additional = vc.additionalSafeAreaInsets
      additional.left -= compensation.left
      additional.right -= compensation.right
      vc.additionalSafeAreaInsets = additional
    }
    vc.willMove(toParent: nil)
    vc.view.removeFromSuperview()
    vc.removeFromParent()
  }
  
  private func configureViewControllers() {
    addChild(mainViewController)
    addChild(leftViewController)
    addChild(rightViewController)
    
    applyCornerRadius()
    
    view.addSubview(leftViewController.view)
    view.addSubview(transparentView)
    pinEdges(of: transparentView, to: view)
    
    view.addSubview(mainViewController.view)
    view.addSubview(middleTransparentView)
    pinEdges(of: middleTransparentView, to: view)
    
    view.addSubview(rightViewController.view)
    
    mainViewController.didMove(toParent: self)
    leftViewController.didMove(toParent: self)
    rightViewController.didMove(toParent: self)
  }
  
  private func pinEdges(of subview: UIView, to container: UIView) {
    subview.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      subview.topAnchor.constraint(equalTo: container.topAnchor),
      subview.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      subview.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      subview.bottomAnchor.constraint(equalTo: container.bottomAnchor)
    ])
  }
  
  private func relayoutForCurrentState() {
    let size = view.bounds.size
    guard size.width > 0, size.height > 0 else { return }
    
    let width = drawerWidthPoints
    // A translated view's frame is not a stable layout input. Bounds and center
    // preserve the untransformed geometry while its presentation slides.
    layoutPanel(leftViewController.view, originX: -(offset * width), size: CGSize(width: width, height: size.height))
    layoutPanel(mainViewController.view, originX: 0, size: size)
    layoutPanel(rightViewController.view, originX: width, size: CGSize(width: width, height: size.height))
    
    switch tabLocation {
    case .center:
      mainViewController.view.transform = .identity
      leftViewController.view.transform = .identity
      rightViewController.view.transform = .identity
      transparentView.alpha = 1.0
      middleTransparentView.alpha = 0.0
    case .left:
      mainViewController.view.transform = .init(translationX: width, y: 0)
      leftViewController.view.transform = .init(translationX: offset * width, y: 0)
      rightViewController.view.transform = .identity
      transparentView.alpha = 0.0
      middleTransparentView.alpha = 0.0
    case .right:
      mainViewController.view.transform = .init(translationX: -(offset * width), y: 0)
      leftViewController.view.transform = .identity
      rightViewController.view.transform = .init(translationX: -width, y: 0)
      transparentView.alpha = 1.0
      middleTransparentView.alpha = 1.0
    }
    
    applyCornerRadius()
    updatePanelSafeAreas()
  }

  private func layoutPanel(_ panel: UIView, originX: CGFloat, size: CGSize) {
    var bounds = panel.bounds
    bounds.size = size
    panel.bounds = bounds
    panel.center = CGPoint(x: originX + size.width / 2, y: size.height / 2)
  }

  /// UIKit reduces inherited horizontal safe-area insets as a panel moves away
  /// from a window edge. Replace that lost padding so child content keeps its
  /// layout throughout a drag and its completion animation.
  private func updatePanelSafeAreas() {
    guard let containerView = viewIfLoaded, containerView.bounds.width > 0 else { return }
    let insets = containerView.safeAreaInsets
    for controller in [leftViewController, mainViewController, rightViewController] {
      guard let panel = controller.viewIfLoaded, panel.superview === containerView else { continue }
      let rect = containerView.convert(panel.bounds, from: panel)
      let compensation = UIEdgeInsets(
        top: 0,
        left: min(insets.left, max(0, rect.minX - containerView.bounds.minX)),
        bottom: 0,
        right: min(insets.right, max(0, containerView.bounds.maxX - rect.maxX))
      )
      let key = ObjectIdentifier(controller)
      let previous = safeAreaCompensations[key] ?? .zero
      var additional = controller.additionalSafeAreaInsets
      additional.left += compensation.left - previous.left
      additional.right += compensation.right - previous.right
      safeAreaCompensations[key] = compensation
      if controller.additionalSafeAreaInsets != additional {
        controller.additionalSafeAreaInsets = additional
      }
    }
    updateNavigationContentSafeAreas()
  }

  /// On Duo, UIKit projects the system's horizontal occlusions directly into
  /// navigation content, bypassing the navigation controller's stable insets.
  /// Keep full-width content aligned with its panel's safe area while it slides.
  private func updateNavigationContentSafeAreas() {
    guard #available(iOS 27.1, *), !isUpdatingContentSafeAreas else { return }
    isUpdatingContentSafeAreas = true
    defer { isUpdatingContentSafeAreas = false }
    var retained = Set<ObjectIdentifier>()
    for panelController in [leftViewController, mainViewController, rightViewController] {
      guard let navigation = panelController as? UINavigationController,
            let panel = navigation.viewIfLoaded, panel.window != nil else { continue }
      for controller in navigation.viewControllers {
        guard let content = controller.viewIfLoaded,
              controller.parent === navigation,
              abs(content.bounds.width - panel.bounds.width) < 0.5 else { continue }
        let key = ObjectIdentifier(controller)
        retained.insert(key)
        let previous = contentSafeAreaCompensations[key]?.insets ?? .zero
        var additional = controller.additionalSafeAreaInsets
        let observer: ContentSafeAreaObserver
        if let existing = contentSafeAreaCompensations[key]?.observer {
          observer = existing
        } else {
          observer = ContentSafeAreaObserver(frame: content.bounds)
          observer.isUserInteractionEnabled = false
          observer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
          observer.didChange = { [weak self] in self?.updateNavigationContentSafeAreas() }
          content.insertSubview(observer, at: 0)
        }
        let actual = content.safeAreaInsets
        let desiredLeft = max(0, panel.safeAreaInsets.left + additional.left - previous.left)
        let desiredRight = max(0, panel.safeAreaInsets.right + additional.right - previous.right)
        let compensation = UIEdgeInsets(top: 0,
          left: previous.left + desiredLeft - actual.left,
          bottom: 0, right: previous.right + desiredRight - actual.right)
        additional.left += compensation.left - previous.left
        additional.right += compensation.right - previous.right
        contentSafeAreaCompensations[key] = ContentSafeAreaCompensation(controller: controller, insets: compensation, observer: observer)
        if controller.additionalSafeAreaInsets != additional {
          controller.additionalSafeAreaInsets = additional
        }
      }
    }
    for key in contentSafeAreaCompensations.keys.filter({ !retained.contains($0) }) {
      if let compensation = contentSafeAreaCompensations.removeValue(forKey: key) {
        restoreContentSafeArea(compensation)
      }
    }
  }

  private func restoreContentSafeArea(_ compensation: ContentSafeAreaCompensation) {
    compensation.observer.didChange = nil
    compensation.observer.removeFromSuperview()
    guard let controller = compensation.controller else { return }
    var additional = controller.additionalSafeAreaInsets
    additional.left -= compensation.insets.left
    additional.right -= compensation.insets.right
    controller.additionalSafeAreaInsets = additional
  }
  
  private func addPan() {
    panGesture = UIPanGestureRecognizer(target: self, action: #selector(drawerPanHandler(_:)))
    panGesture.delegate = self
    view.addGestureRecognizer(panGesture)
  }
  
  @objc
  private func drawerPanHandler(_ gesture: UIPanGestureRecognizer) {
    guard isPanEnabled else { return }
    
    switch gesture.state {
    case .began:
      handleGestureStarted()
    case .changed:
      handleDrawerGestureChanged(gesture)
    case .ended, .failed, .cancelled:
      handleGestureEnded(gesture)
    default:
      break
    }
  }
  
  private func handleDrawerGestureChanged(_ gesture: UIPanGestureRecognizer) {
    var x = gesture.translation(in: view).x
    let width = drawerWidthPoints
    
    switch tabLocation {
    case .left:
      x += width
      if x >= width {
        transparentView.alpha = 0.0
        return
      }
    case .center:
      break
    case .right:
      if x <= 0 { return }
      x -= width
    }
    
    transformPercentage = x / max(width, 1)
    let offsetX = transformPercentage * width * offset
    let transform: CGAffineTransform = .init(translationX: x, y: 0)
    
    switch tabLocation {
    case .center:
      if x > 0 {
        mainViewController.view.transform = transform
        middleTransparentView.alpha = 0
      } else {
        mainViewController.view.transform = .init(translationX: offsetX, y: 0)
        middleTransparentView.alpha = abs(transformPercentage)
      }
      transparentView.alpha = 1 - transformPercentage
      leftViewController.view.transform = .init(translationX: offsetX, y: 0)
      rightViewController.view.transform = transform
    case .left:
      mainViewController.view.transform = transform
      leftViewController.view.transform = .init(translationX: offsetX, y: 0)
      transparentView.alpha = 1 - transformPercentage
    case .right:
      mainViewController.view.transform = .init(translationX: offsetX, y: 0)
      rightViewController.view.transform = transform
      middleTransparentView.alpha = abs(transformPercentage)
    }
    updatePanelSafeAreas()
  }
  
  private func handleGestureStarted() {
    UIView.animate(withDuration: 0.25) {
      self.transparentView.alpha = 1.0
    }
  }
  
  private func handleGestureEnded(_ gesture: UIPanGestureRecognizer) {
    let velocityX = gesture.velocity(in: view).x
    let translationX = gesture.translation(in: view).x
    let target = MainContainerGestureDecider.targetTab(
      currentTab: tabLocation,
      translationX: Double(translationX),
      velocityX: Double(velocityX),
      drawerWidth: Double(drawerWidthPoints)
    )
    
    switch target {
    case .left:
      showLeftController()
    case .center:
      showMainController()
    case .right:
      showRightController()
    }
  }
  
  private func performAnimation(for transform: CGAffineTransform) {
    var mainTransform = transform
    let identity: CGAffineTransform = .identity
    let width = drawerWidthPoints
    
    let leftTransform: CGAffineTransform = tabLocation == .left ? .init(translationX: offset * width, y: 0) : identity
    let transparentAlpha: CGFloat = tabLocation == .left ? 0.0 : 1.0
    
    let middleAlpha: CGFloat
    let rightTransform: CGAffineTransform
    if tabLocation == .right {
      rightTransform = .init(translationX: -width, y: 0)
      mainTransform = .init(translationX: -(offset * width), y: 0)
      middleAlpha = 1.0
    } else {
      rightTransform = identity
      middleAlpha = 0.0
    }
    
    UIView.animate(
      withDuration: animationDuration,
      delay: 0.0,
      usingSpringWithDamping: dampingAnimation,
      initialSpringVelocity: 1.0,
      options: animationOptions,
      animations: {
        self.transformPercentage = transform == .identity ? 0 : 1
        self.mainViewController.view.transform = mainTransform
        self.leftViewController.view.transform = leftTransform
        self.rightViewController.view.transform = rightTransform
        self.transparentView.alpha = transparentAlpha
        self.middleTransparentView.alpha = middleAlpha
        self.updatePanelSafeAreas()
      },
      completion: { [unowned self] _ in
        self.finishAppearanceTransitionIfNeeded()
      }
    )
  }
  
  private func applyCornerRadius() {
    let containerView = viewIfLoaded as? CornerResolvingView
    containerView?.usesConcentricCorners = usesConcentricCorners
    let radii = usesConcentricCorners ? containerView?.resolvedRadii : nil
    let radius = max(0, cornerRadius)

    applyCorners(to: leftViewController.view, radii: radii, fallback: radius,
                 corners: [.layerMaxXMinYCorner, .layerMaxXMaxYCorner])
    applyCorners(to: mainViewController.view, radii: radii, fallback: radius,
                 corners: [.layerMinXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner])
    applyCorners(to: rightViewController.view, radii: radii, fallback: radius,
                 corners: [.layerMinXMinYCorner, .layerMinXMaxYCorner])
  }

  private func applyCorners(to panel: UIView, radii: ContainerCornerRadii?, fallback: CGFloat, corners: CACornerMask) {
    let resolved = radii ?? ContainerCornerRadii(uniform: fallback)
    panel.layer.maskedCorners = corners
    if #available(iOS 26.0, *) {
      // Fixed values move with the panel, preserving its shape throughout a pan
      // or spring animation. The stationary container resolves the dynamic radii.
      panel.cornerConfiguration = .corners(
        topLeftRadius: .fixed(corners.contains(.layerMinXMinYCorner) ? resolved.topLeft : 0),
        topRightRadius: .fixed(corners.contains(.layerMaxXMinYCorner) ? resolved.topRight : 0),
        bottomLeftRadius: .fixed(corners.contains(.layerMinXMaxYCorner) ? resolved.bottomLeft : 0),
        bottomRightRadius: .fixed(corners.contains(.layerMaxXMaxYCorner) ? resolved.bottomRight : 0)
      )
    } else {
      panel.layer.cornerRadius = fallback
    }
    panel.clipsToBounds = resolved.maximum > 0
  }

  private func viewController(for tab: ContainerTabLocation) -> UIViewController {
    switch tab {
    case .left:
      return leftViewController
    case .center:
      return mainViewController
    case .right:
      return rightViewController
    }
  }
  
  private func beginAppearanceTransitionIfNeeded(from source: ContainerTabLocation, to destination: ContainerTabLocation) {
    guard source != destination, !isAppearanceUpdateBegun else { return }
    
    let disappearing = viewController(for: source)
    let appearing = viewController(for: destination)
    disappearing.beginAppearanceTransition(false, animated: true)
    appearing.beginAppearanceTransition(true, animated: true)
    disappearingViewController = disappearing
    appearingViewController = appearing
    isAppearanceUpdateBegun = true
  }
  
  private func finishAppearanceTransitionIfNeeded() {
    guard isAppearanceUpdateBegun else { return }
    disappearingViewController?.endAppearanceTransition()
    appearingViewController?.endAppearanceTransition()
    disappearingViewController = nil
    appearingViewController = nil
    isAppearanceUpdateBegun = false
  }
}

extension SideContainerViewController: UIGestureRecognizerDelegate {
  public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    leftViewController.presentedViewController == nil &&
      mainViewController.presentedViewController == nil &&
      rightViewController.presentedViewController == nil
  }
  
  public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
    if gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView {
      return false
    }
    return true
  }
  
  public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
    gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIScreenEdgePanGestureRecognizer
  }
}

private final class ContentSafeAreaObserver: UIView {
  var didChange: (() -> Void)?

  override func didMoveToWindow() {
    super.didMoveToWindow()
    didChange?()
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    didChange?()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    didChange?()
  }
}
#endif
