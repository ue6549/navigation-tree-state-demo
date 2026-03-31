import UIKit
import Combine

final class MainContainerVC: UIViewController {

    // MARK: - Dependencies

    private let controller: NavStateController
    private let navControllerPool = NavControllerPool()

    // MARK: - UI Regions

    private let topSectionContainer = UIView()
    private let contentContainer = UIView()
    private let bottomBarView = BottomTabBarView()

    private lazy var topTabControlView: TopTabControlView = {
        let view = TopTabControlView()
        view.controller = controller
        return view
    }()

    // MARK: - State tracking

    private var currentNavController: UINavigationController?
    private var activeContextId: UUID?
    private var cancellables = Set<AnyCancellable>()
    private var scrollObservation: NSKeyValueObservation?
    private var contextRootVCs: [UUID: UIViewController] = [:]
    // Calibrated scroll base: adjusts effective offset so the top section stays at the
    // saved collapse amount even when a freshly-switched tab has a different contentOffset.
    private var scrollBaseOffset: CGFloat = 0

    // MARK: - Init

    init(controller: NavStateController) {
        self.controller = controller
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupLayout()
        bindState()
        configureInitialState()
    }

    // MARK: - Layout

    private func setupLayout() {
        view.backgroundColor = .systemBackground

        topSectionContainer.clipsToBounds = true
        topSectionContainer.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        bottomBarView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(topSectionContainer)
        view.addSubview(contentContainer)
        view.addSubview(bottomBarView)

        // topSectionContainer has NO explicit height — it is driven entirely by
        // topTabControlView.heightConstraint. This is the fix for issue #1:
        // scroll-driven height changes in TopTabControlView now flow up to the
        // container and cause contentContainer to resize accordingly.
        NSLayoutConstraint.activate([
            topSectionContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topSectionContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topSectionContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            contentContainer.topAnchor.constraint(equalTo: topSectionContainer.bottomAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: bottomBarView.topAnchor),

            bottomBarView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBarView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBarView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bottomBarView.heightAnchor.constraint(equalToConstant: 49 + view.safeAreaInsets.bottom)
        ])

        topTabControlView.translatesAutoresizingMaskIntoConstraints = false
        topSectionContainer.addSubview(topTabControlView)
        NSLayoutConstraint.activate([
            topTabControlView.topAnchor.constraint(equalTo: topSectionContainer.topAnchor),
            topTabControlView.leadingAnchor.constraint(equalTo: topSectionContainer.leadingAnchor),
            topTabControlView.trailingAnchor.constraint(equalTo: topSectionContainer.trailingAnchor),
            topTabControlView.bottomAnchor.constraint(equalTo: topSectionContainer.bottomAnchor)
        ])

        topTabControlView.onTabSelected = { [weak self] index in
            self?.controller.switchTopTab(to: index)
        }
        bottomBarView.onTabSelected = { [weak self] index in
            self?.controller.switchBottomTab(to: index)
        }

        // Floating debug button — always on top, bottom-right above the tab bar
        let debugBtn = UIButton(type: .system)
        debugBtn.setImage(UIImage(systemName: "list.bullet.rectangle"), for: .normal)
        debugBtn.tintColor = UIColor(white: 1, alpha: 0.85)
        debugBtn.backgroundColor = UIColor(white: 0, alpha: 0.55)
        debugBtn.layer.cornerRadius = 18
        debugBtn.layer.borderWidth = 0.5
        debugBtn.layer.borderColor = UIColor(white: 1, alpha: 0.15).cgColor
        debugBtn.translatesAutoresizingMaskIntoConstraints = false
        debugBtn.addTarget(self, action: #selector(showDebugState), for: .touchUpInside)
        view.addSubview(debugBtn)

        NSLayoutConstraint.activate([
            debugBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            debugBtn.bottomAnchor.constraint(equalTo: bottomBarView.topAnchor, constant: -12),
            debugBtn.widthAnchor.constraint(equalToConstant: 36),
            debugBtn.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        for constraint in bottomBarView.constraints where constraint.firstAttribute == .height {
            constraint.constant = 49 + view.safeAreaInsets.bottom
        }
    }

    // MARK: - Initial state

    private func configureInitialState() {
        let state = controller.state
        guard !state.topTabs.isEmpty else { return }

        topTabControlView.configure(tabs: state.topTabs, activeIndex: state.activeTopTabIndex)

        let context = state.activeContext
        let navControllers = navControllerPool.createPool(for: context) { [weak self] tab in
            self?.makeRootVC(for: tab.routeKey) ?? UIViewController()
        }
        contextRootVCs[context.id] = navControllers.first?.viewControllers.first
        activeContextId = context.id

        let activeNav = navControllers[safe: state.activeBottomTabIndex] ?? navControllers[0]
        swapNavController(to: activeNav, animated: false)
        bottomBarView.configure(tabs: state.resolvedBottomTabs, selectedIndex: state.activeBottomTabIndex)
        setTopSectionVisible(state.shouldShowTopSection, animated: false)
    }

    // MARK: - State binding
    // Note: shouldShowTopSectionPublisher is intentionally NOT bound here.
    // Top section visibility is managed explicitly in each handler so animated
    // vs instant can be chosen per-interaction (push/pop = animated, tab switch = instant).

    private func bindState() {
        controller.resolvedBottomTabsPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncBottomBar() }
            .store(in: &cancellables)

        controller.activeBottomTabIndexPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] index in self?.didSwitchBottomTab(to: index) }
            .store(in: &cancellables)

        controller.activeTopTabPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] tab in self?.didSwitchTopTab(to: tab) }
            .store(in: &cancellables)

        controller.navigationEvents
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in self?.handleNavEvent(event) }
            .store(in: &cancellables)
    }

    // MARK: - Nav event handling

    private func handleNavEvent(_ event: NavStateController.NavEvent) {
        switch event {
        case .push(let routeKey, _, let bottomBarOverride):
            handlePush(routeKey: routeKey, hasContextOverride: bottomBarOverride != nil)
        case .pop:
            currentNavController?.popViewController(animated: true)
        case .popContext:
            handlePopContext()
        }
    }

    private func handlePush(routeKey: String, hasContextOverride: Bool) {
        if hasContextOverride {
            // New context: create nav controllers, pushed page is root of first nav controller.
            let newContext = controller.state.activeContext
            let navControllers = navControllerPool.createPool(for: newContext) { [weak self] tab in
                self?.makePageHostVC(for: tab.routeKey) ?? UIViewController()
            }
            contextRootVCs[newContext.id] = navControllers.first?.viewControllers.first
            activeContextId = newContext.id

            // Add edge-pan gesture and back button to each nav controller's root VC.
            // (UINavigationController won't show a back button on root VCs.)
            for nav in navControllers {
                if let rootVC = nav.viewControllers.first {
                    addContextBoundaryGesture(to: rootVC, contextId: newContext.id)
                    addContextBackButton(to: rootVC)
                }
            }

            let activeNav = navControllers[safe: newContext.activeTabIndex] ?? navControllers[0]

            // Animate top section hide alongside the push transition
            setTopSectionVisible(false, animated: true)
            swapNavController(to: activeNav, animated: true, direction: .push)
            syncBottomBar()
        } else {
            // Simple push within current context — UINavigationController handles animation.
            // Top section show/hide handled by UINavigationControllerDelegate.
            let vc = makePageHostVC(for: routeKey)
            currentNavController?.pushViewController(vc, animated: true)
        }
    }

    private func handlePopContext() {
        guard let oldContextId = activeContextId else { return }
        let state = controller.state

        navControllerPool.destroyPool(for: oldContextId)
        contextRootVCs.removeValue(forKey: oldContextId)

        let newContext = state.activeContext
        activeContextId = newContext.id

        guard let pool = navControllerPool.pool(for: newContext.id) else {
            configureInitialState()
            return
        }

        let activeNav = pool[safe: newContext.activeTabIndex] ?? pool[0]

        // Show top section animated alongside the pop-back transition
        setTopSectionVisible(state.shouldShowTopSection, animated: true)
        swapNavController(to: activeNav, animated: true, direction: .pop)
        syncBottomBar()
    }

    // MARK: - Bottom tab switch

    private func didSwitchBottomTab(to index: Int) {
        let state = controller.state
        guard let contextId = activeContextId,
              let pool = navControllerPool.pool(for: contextId),
              let nav = pool[safe: index] else { return }

        swapNavController(to: nav, animated: false)
        bottomBarView.updateSelectedIndex(index)
        // Instant show/hide per spec
        setTopSectionVisible(state.shouldShowTopSection, animated: false)
        rewireScrollObservation()
    }

    // MARK: - Top tab switch

    private func didSwitchTopTab(to tab: TopTabItem) {
        let state = controller.state

        // Update tab selection, subtitle text, and per-tab wave accent colour.
        // Height/collapse state is NOT reset — swapNavController drives that via rewireScrollObservation.
        topTabControlView.updateSelectedTab(state.activeTopTabIndex)

        let newContext = state.activeContext
        activeContextId = newContext.id

        if navControllerPool.pool(for: newContext.id) == nil {
            let navControllers = navControllerPool.createPool(for: newContext) { [weak self] tabItem in
                self?.makeRootVC(for: tabItem.routeKey) ?? UIViewController()
            }
            contextRootVCs[newContext.id] = navControllers.first?.viewControllers.first
        }

        guard let pool = navControllerPool.pool(for: newContext.id) else { return }
        let activeNav = pool[safe: newContext.activeTabIndex] ?? pool[0]
        swapNavController(to: activeNav, animated: false)
        syncBottomBar()
        setTopSectionVisible(state.shouldShowTopSection, animated: false)
    }

    // MARK: - Nav controller swap

    private enum SwapDirection { case push, pop }

    /// Swaps the active UINavigationController.
    /// For instant swaps (tab switches, initial load), `animated = false`.
    /// For context pushes/pops, `animated = true` with the correct direction for a
    /// push-style slide animation matching UINavigationController's default feel.
    private func swapNavController(to newNav: UINavigationController,
                                   animated: Bool,
                                   direction: SwapDirection = .push) {
        let old = currentNavController
        addChild(newNav)

        if animated, let old = old, contentContainer.bounds.width > 0 {
            let w = contentContainer.bounds.width
            // New view slides in from the right (push) or left (pop)
            let startX: CGFloat = direction == .push ? w : -w
            // Old view slides out to the left (push) or right (pop)
            let endX: CGFloat   = direction == .push ? -(w / 3) : w

            // Use frame-based animation so we avoid Auto Layout fighting during the transition
            newNav.view.frame = contentContainer.bounds.offsetBy(dx: startX, dy: 0)
            newNav.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            newNav.view.translatesAutoresizingMaskIntoConstraints = true
            contentContainer.addSubview(newNav.view)

            UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut]) {
                newNav.view.frame = self.contentContainer.bounds
                old.view.frame = self.contentContainer.bounds.offsetBy(dx: endX, dy: 0)
            } completion: { [weak self] _ in
                guard let self else { return }
                old.willMove(toParent: nil)
                old.view.removeFromSuperview()
                old.removeFromParent()

                // Switch back to Auto Layout for the now-settled new view
                newNav.view.autoresizingMask = []
                newNav.view.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                    newNav.view.topAnchor.constraint(equalTo: self.contentContainer.topAnchor),
                    newNav.view.leadingAnchor.constraint(equalTo: self.contentContainer.leadingAnchor),
                    newNav.view.trailingAnchor.constraint(equalTo: self.contentContainer.trailingAnchor),
                    newNav.view.bottomAnchor.constraint(equalTo: self.contentContainer.bottomAnchor)
                ])
                newNav.didMove(toParent: self)
                newNav.delegate = self
                self.currentNavController = newNav
                self.rewireScrollObservation()
            }
        } else {
            if let old = old {
                old.willMove(toParent: nil)
                old.view.removeFromSuperview()
                old.removeFromParent()
            }
            newNav.view.translatesAutoresizingMaskIntoConstraints = false
            contentContainer.addSubview(newNav.view)
            NSLayoutConstraint.activate([
                newNav.view.topAnchor.constraint(equalTo: contentContainer.topAnchor),
                newNav.view.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
                newNav.view.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
                newNav.view.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor)
            ])
            newNav.didMove(toParent: self)
            newNav.delegate = self
            currentNavController = newNav
            rewireScrollObservation()
        }
    }

    // MARK: - Bottom bar sync

    private func syncBottomBar() {
        let state = controller.state
        bottomBarView.updateTabs(state.resolvedBottomTabs, selectedIndex: state.activeBottomTabIndex)
    }

    // MARK: - Top section visibility

    /// Show or hide the top section by updating topTabControlView.heightConstraint.
    /// The topSectionContainer has no independent height constraint — it sizes to match
    /// topTabControlView, so this single update cascades to resize contentContainer too.
    func setTopSectionVisible(_ visible: Bool, animated: Bool) {
        let targetHeight: CGFloat
        if visible {
            let collapseAmount = controller.savedTopSectionCollapse()
            let h = TopTabControlView.expandedHeight - (36 * collapseAmount)
            targetHeight = max(h, TopTabControlView.collapsedHeight)
        } else {
            targetHeight = 0
        }

        topTabControlView.setHeight(targetHeight)

        if animated {
            UIView.animate(withDuration: 0.25) { self.view.layoutIfNeeded() }
        } else {
            view.layoutIfNeeded()
        }
    }

    // MARK: - Scroll observation

    private func rewireScrollObservation() {
        scrollObservation?.invalidate()
        scrollObservation = nil

        guard controller.state.shouldShowTopSection,
              let scrollable = currentNavController?.topViewController as? ScrollObservable,
              let scrollView = scrollable.observableScrollView else { return }

        // Per-tab behaviour: drive the header from the tab's own scroll view position.
        // Pooled scroll views retain their offsets between switches, so returning to a
        // previously visited tab naturally restores its collapsed state.
        topTabControlView.updateForScrollOffset(max(0, scrollView.contentOffset.y))
        scrollBaseOffset = 0

        scrollObservation = scrollView.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
            guard let self else { return }
            self.topTabControlView.updateForScrollOffset(sv.contentOffset.y - self.scrollBaseOffset)
        }
    }

    // MARK: - Context boundary gesture (swipe-back from override root)

    private func addContextBoundaryGesture(to vc: UIViewController, contextId: UUID) {
        let gesture = UIScreenEdgePanGestureRecognizer(
            target: self, action: #selector(handleContextBoundaryPan(_:)))
        gesture.edges = .left
        objc_setAssociatedObject(gesture, &AssocKeys.contextId, contextId,
                                 .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        vc.view.addGestureRecognizer(gesture)
    }

    @objc private func handleContextBoundaryPan(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let velocity = gesture.velocity(in: gesture.view)
        if velocity.x > 200 {
            controller.popBottomBarContext()
        }
    }

    // MARK: - Context back button (issue #4 fix)
    // Root VCs of override contexts have no previous VC in the stack, so UINavigationController
    // won't show a back button. We add one manually that pops the whole context.

    private func addContextBackButton(to vc: UIViewController) {
        let btn = UIBarButtonItem(
            image: UIImage(systemName: "chevron.left"),
            style: .plain,
            target: self,
            action: #selector(contextBackButtonTapped)
        )
        vc.navigationItem.leftBarButtonItem = btn
    }

    @objc private func contextBackButtonTapped() {
        controller.popBottomBarContext()
    }

    @objc private func showDebugState() {
        let vc = NavDebugViewController(controller: controller)
        if let sheet = vc.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = false     // we draw our own handle
            sheet.preferredCornerRadius = 16
        }
        present(vc, animated: true)
    }

    // MARK: - VC factories

    private func makeRootVC(for routeKey: String) -> RootPageVC {
        RootPageVC(routeKey: routeKey, controller: controller)
    }

    private func makePageHostVC(for routeKey: String) -> PageHostVC {
        PageHostVC(routeKey: routeKey, controller: controller)
    }

}

// MARK: - UINavigationControllerDelegate

extension MainContainerVC: UINavigationControllerDelegate {

    func navigationController(_ navigationController: UINavigationController,
                              willShow viewController: UIViewController, animated: Bool) {
        // This fires for regular pushes/pops within an existing nav controller.
        // Context-override transitions are handled separately in handlePush/handlePopContext.
        let isShowingRoot = navigationController.viewControllers.first == viewController
        let shouldShowTop = isShowingRoot && controller.state.isAtRoot && controller.state.activeBottomTabIndex == 0

        guard let coordinator = navigationController.transitionCoordinator else {
            setTopSectionVisible(shouldShowTop, animated: false)
            return
        }

        coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self else { return }
            let hc = self.topTabControlView.heightConstraint
            if shouldShowTop {
                let amount = self.controller.savedTopSectionCollapse()
                let h = TopTabControlView.expandedHeight - (36 * amount)
                hc?.constant = max(h, TopTabControlView.collapsedHeight)
            } else {
                hc?.constant = 0
            }
            self.view.layoutIfNeeded()
        }, completion: { [weak self] context in
            guard let self else { return }
            if context.isCancelled {
                self.setTopSectionVisible(self.controller.state.shouldShowTopSection, animated: false)
            }
        })

        coordinator.notifyWhenInteractionChanges { [weak self] context in
            guard let self, context.isCancelled else { return }
            self.setTopSectionVisible(self.controller.state.shouldShowTopSection, animated: false)
        }
    }

    func navigationController(_ navigationController: UINavigationController,
                              didShow viewController: UIViewController, animated: Bool) {
        rewireScrollObservation()
    }
}

// MARK: - Helpers

private enum AssocKeys {
    static var contextId: UInt8 = 0
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
