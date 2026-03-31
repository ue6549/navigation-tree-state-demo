# Contextual bottom bar navigation — plan & POC spec (final)

## 1. Problem statement

The app has a home screen with 4 top tabs (fully custom control, data-driven from
API response). Each top tab loads a different root page with its own bottom bar
configuration. When users push deeper, some screens override the bottom bar with
entirely new tabs. Top tabs only appear at the root level when the first bottom tab
is active.

Each bottom tab owns its own `UINavigationController` with an independent back stack.
When the bottom bar changes due to a push override, a new set of nav controllers is
created. Popping restores the previous set with preserved stacks.

**Production stack**: UIKit + React Native. The state layer is pure Swift + Combine
(no UIKit imports) so it ports to SwiftUI or bridges to RN cleanly.

---

## 2. Container architecture

### 2.1 The UITabBarController analogy

The architecture mirrors a `UITabBarController` with two key differences:
- There is a **top bar** (the top tab control) in addition to the bottom bar.
- Both bars are custom views, not system tab bars.
- The top bar hides on push (like `hidesBottomBarWhenPushed`, but at the top).
- The bottom bar's tabs change contextually based on navigation depth.

```
┌─────────────────────────────────────┐
│ MainContainerVC                     │
│                                     │
│ ┌─────────────────────────────────┐ │
│ │ TopTabControlView               │ │  ← Visible ONLY when:
│ │ [Feed] [Shop] [Messages] [Prof] │ │     activeBottomTab == 0 AND isAtRoot
│ │ "Trending in Feed"              │ │  ← Title text changes per top tab
│ └─────────────────────────────────┘ │
│                                     │
│ ┌─────────────────────────────────┐ │
│ │ Content area                    │ │  ← Resizes when top section hides/shows
│ │                                 │ │
│ │   Active UINavigationController │ │  ← Swapped on bottom tab change
│ │   ┌───────────────────────────┐ │ │
│ │   │ Current page VC           │ │ │
│ │   │ (scrollable content)      │ │ │
│ │   └───────────────────────────┘ │ │
│ │                                 │ │
│ └─────────────────────────────────┘ │
│                                     │
│ ┌─────────────────────────────────┐ │
│ │ BottomTabBarView                │ │  ← Custom. Tabs change contextually.
│ │ [Home] [Explore] [Alerts]       │ │
│ └─────────────────────────────────┘ │
│                                     │
└─────────────────────────────────────┘
```

### 2.2 Top section visibility rules

The top tab control is visible when ALL of these are true:
- The current bottom tab index is 0 (the first/home tab)
- The nav controller for bottom tab 0 is at its root VC (nothing pushed)

It hides when:
- User pushes to L2/L3 → animated hide, in sync with push transition
- User switches to bottom tab 1, 2, or 3 → instant hide (no animation)

It shows when:
- User pops back to L1 on bottom tab 0 → animated show, in sync with pop
- User switches back to bottom tab 0 at root → instant show

On show, it preserves its collapsed/expanded state from before it was hidden.

### 2.3 Top section hide/show animation on push/pop

Uses `UINavigationController`'s transition coordinator to run in sync:

```swift
// In MainContainerVC, as UINavigationControllerDelegate:
func navigationController(_ nav: UINavigationController,
                          willShow vc: UIViewController, animated: Bool) {
    let showingRoot = (vc == nav.viewControllers.first)
    let shouldShowTopSection = showingRoot && isFirstBottomTab

    guard let coordinator = nav.transitionCoordinator else {
        setTopSectionVisible(shouldShowTopSection, animated: false)
        return
    }

    coordinator.animate(alongsideTransition: { _ in
        self.setTopSectionVisible(shouldShowTopSection, animated: true)
    }, completion: { context in
        if context.isCancelled {
            // Swipe-back was cancelled, restore previous state
            self.setTopSectionVisible(!shouldShowTopSection, animated: false)
        }
    })
}
```

`setTopSectionVisible` animates the top section's height constraint:
- Visible: height = current collapse state (expanded ~80pt or collapsed ~44pt)
- Hidden: height = 0
- Content area's top constraint adjusts automatically via Auto Layout

### 2.4 Full view controller hierarchy

```
UIWindow
└── MainContainerVC
    ├── topSectionContainer (UIView)
    │   └── TopTabControlView (custom UIView)
    │       ├── Tab buttons row (same data across root pages)
    │       └── Title label (changes per top tab selection)
    │
    ├── contentContainer (UIView)
    │   └── Currently visible UINavigationController (child VC)
    │       ├── L1: RootPageVC (navBar hidden)
    │       ├── L2: DetailPageVC (navBar visible, back button)
    │       └── L3: SubDetailPageVC (navBar visible, back button)
    │
    └── BottomTabBarView (custom UIView)
```

---

## 3. Navigation model

### 3.1 Bottom bar context stack

Each top tab maintains a stack of "bottom bar contexts." The stack represents
the nesting of bottom bar overrides:

```
Top tab "Feed":
  Context stack:
  ┌─────────────────────────────────────────────────────┐
  │ [0] Root context: tabs = [Home, Explore, Alerts]    │  ← always present
  │     Home NavCtrl: [RootPageVC]                      │
  │     Explore NavCtrl: [ExploreRootVC]                │
  │     Alerts NavCtrl: [AlertsRootVC]                  │
  │                                                     │
  │ [1] L2 override: tabs = [Overview, Reviews]         │  ← pushed when entering L2
  │     Overview NavCtrl: [OverviewVC]                  │
  │     Reviews NavCtrl: [ReviewsVC]                    │
  │                                                     │
  │ [2] L3 override: tabs = [Summary, Payment, Confirm] │  ← pushed when entering L3
  │     Summary NavCtrl: [SummaryVC]                    │
  │     Payment NavCtrl: [PaymentVC]                    │
  │     Confirm NavCtrl: [ConfirmVC]                    │
  └─────────────────────────────────────────────────────┘
```

The active bottom bar is always the top of this stack. Popping a context
restores the previous one with all nav stacks preserved.

### 3.2 Navigation flows

**Push to L2 (with bottom bar override):**
1. Controller receives `pushPage(routeKey:, bottomBarOverride: [Overview, Reviews])`
2. New `BottomBarContext` is pushed onto the context stack
3. `MainContainerVC` receives state change via Combine
4. Creates new `UINavigationController`s for Overview and Reviews
5. Sets the pushed page as root of the first new nav controller
6. Stashes current nav controller set
7. Swaps visible nav controller to the new one
8. Updates `BottomTabBarView` with new tabs (crossfade)
9. Animates top section to hidden (via transition coordinator)
10. Standard `UINavigationBar` appears on L2

**Pop from L2 back to L1:**
1. User taps back or swipes back
2. `UINavigationControllerDelegate` detects pop past context boundary
3. Controller receives `popBottomBarContext()`
4. Top context removed from stack, root context is now active
5. `MainContainerVC` destroys L2's nav controllers
6. Restores stashed root nav controllers
7. Swaps visible nav controller back
8. Updates `BottomTabBarView` with root tabs (crossfade)
9. Animates top section to visible (if bottom tab 0 is active)
10. `UINavigationBar` disappears on root

**Switch bottom tab (within same context):**
1. Controller receives `switchBottomTab(to: 2)`
2. `MainContainerVC` swaps visible nav controller to tab 2's nav controller
3. Child VC containment dance (remove old, add new)
4. If switching away from tab 0 at root: instant-hide top section
5. If switching to tab 0 at root: instant-show top section
6. Tab 2's nav stack is preserved (could be 1+ VCs deep)

**Switch top tab:**
1. Controller receives `switchTopTab(to: 1)` (e.g. Feed → Shop)
2. Entire bottom bar context stack changes to Shop's context stack
3. `MainContainerVC` swaps all nav controllers to Shop's set
4. Updates `BottomTabBarView` with Shop's tabs
5. Updates `TopTabControlView` title text to Shop's title
6. Top section selected tab indicator updates

### 3.3 Swipe-back across context boundaries

When the user swipes back on the root VC of an override context (e.g. the root
of the [Overview, Reviews] context), this needs to pop the entire context.

Detection: in `UINavigationControllerDelegate`, check if the VC being popped
is the root of the current context's first nav controller. If so, trigger
`popBottomBarContext()`.

Cancellation: if the swipe-back is cancelled (user lifts finger before
completing), the transition coordinator's completion block fires with
`isCancelled = true`. Restore the context that was about to be popped.

---

## 4. State model

### 4.1 Core types

```swift
// --- Pure Swift, no UIKit imports ---

/// A single bottom tab definition
struct BottomTabItem: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let iconName: String       // SF Symbol name
    let routeKey: String       // what content this tab shows
}

/// Top tab definition — fully custom appearance
struct TopTabItem: Identifiable, Codable {
    let id: String
    let title: String          // tab button label
    let subtitle: String       // title text shown below tabs (different per root page)
    let iconName: String       // SF Symbol, unselected state
    let selectedIconName: String  // SF Symbol, selected state
    let selectedColor: String  // hex, background when selected
    let unselectedColor: String // hex, background when unselected
}

/// A bottom bar context — a set of tabs at a given navigation depth
struct BottomBarContext: Identifiable {
    let id: UUID = UUID()
    let tabs: [BottomTabItem]
    var activeTabIndex: Int = 0
    let sourceRouteKey: String?  // the route that created this context (nil for root)
}

/// Root app navigation state
struct AppNavigationState {
    var topTabs: [TopTabItem] = []
    var activeTopTabIndex: Int = 0

    /// Per top tab: a stack of bottom bar contexts
    /// Key: top tab id. Value: array of contexts (index 0 = root).
    var contextStacks: [String: [BottomBarContext]] = [:]

    // --- Derived ---

    var activeTopTab: TopTabItem {
        topTabs[activeTopTabIndex]
    }

    var currentContextStack: [BottomBarContext] {
        get { contextStacks[activeTopTab.id] ?? [] }
        set { contextStacks[activeTopTab.id] = newValue }
    }

    var activeContext: BottomBarContext {
        get { currentContextStack.last! }
        set { contextStacks[activeTopTab.id]![currentContextStack.count - 1] = newValue }
    }

    var resolvedBottomTabs: [BottomTabItem] {
        activeContext.tabs
    }

    var activeBottomTabIndex: Int {
        get { activeContext.activeTabIndex }
        set { activeContext.activeTabIndex = newValue }
    }

    var contextDepth: Int {
        currentContextStack.count
    }

    var isAtRoot: Bool {
        contextDepth == 1
    }

    var shouldShowTopSection: Bool {
        isAtRoot && activeBottomTabIndex == 0
    }
}
```

### 4.2 Controller

```swift
import Combine

final class NavStateController {

    @Published private(set) var state = AppNavigationState()

    // --- Convenience publishers ---

    var resolvedBottomTabsPublisher: AnyPublisher<[BottomTabItem], Never> {
        $state.map(\.resolvedBottomTabs)
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    var activeBottomTabIndexPublisher: AnyPublisher<Int, Never> {
        $state.map(\.activeBottomTabIndex)
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    var shouldShowTopSectionPublisher: AnyPublisher<Bool, Never> {
        $state.map(\.shouldShowTopSection)
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    var activeTopTabPublisher: AnyPublisher<TopTabItem, Never> {
        $state.map(\.activeTopTab)
            .removeDuplicates(by: { $0.id == $1.id })
            .eraseToAnyPublisher()
    }

    // --- Navigation events (consumed by MainContainerVC) ---

    enum NavEvent {
        case push(routeKey: String, params: [String: String],
                  bottomBarOverride: [BottomTabItem]?)
        case pop
        case popContext  // pop an entire bottom bar context
    }

    private let navEventSubject = PassthroughSubject<NavEvent, Never>()

    var navigationEvents: AnyPublisher<NavEvent, Never> {
        navEventSubject.eraseToAnyPublisher()
    }

    // --- Top tab actions ---

    func switchTopTab(to index: Int) {
        state.activeTopTabIndex = index
    }

    // --- Bottom tab actions ---

    func switchBottomTab(to index: Int) {
        state.activeContext.activeTabIndex = index
    }

    // --- Push ---

    /// Push a page. If bottomBarOverride is provided, a new context is created.
    func pushPage(routeKey: String,
                  params: [String: String] = [:],
                  bottomBarOverride: [BottomTabItem]? = nil) {

        if let tabs = bottomBarOverride {
            let newContext = BottomBarContext(
                tabs: tabs,
                activeTabIndex: 0,
                sourceRouteKey: routeKey
            )
            state.currentContextStack.append(newContext)
        }

        navEventSubject.send(.push(
            routeKey: routeKey,
            params: params,
            bottomBarOverride: bottomBarOverride
        ))
    }

    // --- Pop ---

    /// Pop within the current nav controller (no context change)
    func popPage() {
        navEventSubject.send(.pop)
    }

    /// Pop an entire bottom bar context (called when popping past override boundary)
    func popBottomBarContext() {
        guard state.currentContextStack.count > 1 else { return }
        state.currentContextStack.removeLast()
        navEventSubject.send(.popContext)
    }

    // --- Scroll state ---

    /// Stored collapse state for the top section (0.0 = expanded, 1.0 = collapsed)
    private var topSectionCollapseAmount: CGFloat = 0.0

    func saveTopSectionCollapse(_ amount: CGFloat) {
        topSectionCollapseAmount = amount
    }

    func savedTopSectionCollapse() -> CGFloat {
        topSectionCollapseAmount
    }

    // --- Init from API ---

    func configure(from response: HomePageResponse) {
        state.topTabs = response.tabs.map { tab in
            TopTabItem(
                id: tab.key,
                title: tab.title,
                subtitle: tab.subtitle,
                iconName: tab.icon,
                selectedIconName: tab.selectedIcon,
                selectedColor: tab.selectedColor,
                unselectedColor: tab.unselectedColor
            )
        }

        state.contextStacks = Dictionary(uniqueKeysWithValues:
            response.tabs.map { tab in
                let bottomTabs = tab.bottomBar.map {
                    BottomTabItem(id: $0.id, title: $0.title,
                                  iconName: $0.icon, routeKey: $0.routeKey)
                }
                let rootContext = BottomBarContext(
                    tabs: bottomTabs,
                    activeTabIndex: 0,
                    sourceRouteKey: nil
                )
                return (tab.key, [rootContext])
            }
        )

        state.activeTopTabIndex = 0
    }
}
```

### 4.3 API response model

```swift
struct HomePageResponse: Decodable {
    let tabs: [TabConfig]

    struct TabConfig: Decodable {
        let key: String
        let title: String
        let subtitle: String         // title text shown below top tabs
        let icon: String
        let selectedIcon: String
        let selectedColor: String    // hex
        let unselectedColor: String  // hex
        let bottomBar: [BottomBarItem]
    }

    struct BottomBarItem: Decodable {
        let id: String
        let title: String
        let icon: String
        let routeKey: String
    }
}
```

---

## 5. UIKit layer

### 5.1 MainContainerVC

Root view controller. Owns the three sections and orchestrates everything.

**Layout (Auto Layout):**
```
view
├── topSectionContainer (UIView)
│   ├── topConstraint: top → safeArea.top
│   ├── heightConstraint: animated between 0 and expandedHeight
│   └── contains TopTabControlView
│
├── contentContainer (UIView)
│   ├── topConstraint: top → topSectionContainer.bottom
│   ├── bottomConstraint: bottom → bottomBarView.top
│   └── hosts active UINavigationController as child VC
│
└── bottomBarView (BottomTabBarView)
    ├── bottomConstraint: bottom → view.bottom
    ├── height: 49pt + safeAreaInsets.bottom
    └── rebuilds buttons when resolvedBottomTabs changes
```

**Responsibilities:**
- Subscribes to `NavStateController.$state` and `.navigationEvents` via Combine
- Manages `NavControllerPool` (see 5.2) for creating/stashing/restoring nav controllers
- Performs child VC containment dance when swapping nav controllers
- Acts as `UINavigationControllerDelegate` for all nav controllers to:
  - Detect push/pop and animate top section in sync
  - Detect swipe-back across context boundaries
  - Handle swipe-back cancellation
- Drives top section hide/show:
  - On push/pop: animated via transition coordinator (section 2.3)
  - On bottom tab switch away from tab 0: instant
  - On bottom tab switch to tab 0 at root: instant
- Wires scroll observation from active root VC to TopTabControlView

**Scroll coordination:**
- Defines a protocol: `ScrollObservable`
  ```swift
  protocol ScrollObservable: UIViewController {
      var observableScrollView: UIScrollView? { get }
  }
  ```
- Root page VCs conform to this protocol
- When the visible VC changes, MainContainerVC grabs `.observableScrollView`
  and observes its `contentOffset` via KVO (or scroll delegate forwarding)
- Feeds offset to `TopTabControlView.updateForScrollOffset(_:)`
- Only observes when top section is visible (bottom tab 0, root level)

### 5.2 NavControllerPool

Manages creation, storage, and retrieval of `UINavigationController` sets.

```swift
final class NavControllerPool {

    /// One set of nav controllers per BottomBarContext id
    private var pools: [UUID: [UINavigationController]] = [:]

    /// Create nav controllers for a new context
    func createPool(for context: BottomBarContext,
                    rootVCFactory: (BottomTabItem) -> UIViewController)
                    -> [UINavigationController] {
        let navControllers = context.tabs.map { tab in
            let rootVC = rootVCFactory(tab)
            let nav = UINavigationController(rootViewController: rootVC)
            nav.isNavigationBarHidden = (context.sourceRouteKey == nil)
            // Root context hides nav bar (top section is visible instead)
            // Override contexts show nav bar
            return nav
        }
        pools[context.id] = navControllers
        return navControllers
    }

    /// Get nav controllers for a context
    func pool(for contextId: UUID) -> [UINavigationController]? {
        pools[contextId]
    }

    /// Get the active nav controller (for current context + bottom tab index)
    func activeNavController(contextId: UUID,
                             tabIndex: Int) -> UINavigationController? {
        pools[contextId]?[tabIndex]
    }

    /// Destroy a context's nav controllers
    func destroyPool(for contextId: UUID) {
        pools.removeValue(forKey: contextId)
    }
}
```

### 5.3 TopTabControlView

Fully custom `UIView`. Not `UISegmentedControl`.

**Structure:**
```
TopTabControlView
├── tabsStackView (UIStackView, horizontal, distribution: fillEqually)
│   ├── TabItemView 0
│   │   ├── backgroundView (UIView, pill shape, cornerRadius = height/2)
│   │   ├── iconView (UIImageView, SF Symbol)
│   │   └── titleLabel (UILabel)
│   ├── TabItemView 1
│   ├── TabItemView 2
│   └── TabItemView 3
│
└── subtitleLabel (UILabel, 18pt → 8pt on scroll)
```

**TabItemView states:**
- Selected: `backgroundView.backgroundColor` = tab's `selectedColor`,
  `iconView.image` = `selectedIconName`, `titleLabel` alpha = 1.0
- Unselected: `backgroundView.backgroundColor` = tab's `unselectedColor` (or clear),
  `iconView.image` = `iconName`, `titleLabel` alpha = 0.6

**Scroll-responsive behavior:**
```swift
/// collapseAmount: 0.0 = fully expanded, 1.0 = fully collapsed
func updateForScrollOffset(_ offset: CGFloat) {
    let threshold: CGFloat = 60  // points of scroll before fully collapsed
    let amount = min(1.0, max(0.0, offset / threshold))

    // Interpolate total height: 80pt → 44pt
    heightConstraint.constant = 80 - (36 * amount)

    // Interpolate subtitle font: 18pt → 8pt
    let fontSize = 18 - (10 * amount)
    subtitleLabel.font = .systemFont(ofSize: fontSize, weight: .semibold)

    // Tab item size: full → compact
    tabsStackView.spacing = 12 - (4 * amount)

    // Report to controller for preservation
    controller?.saveTopSectionCollapse(amount)
}
```

Expanded at scroll offset 0. Collapsed once scrolled past 60pt. Sticky after.
Re-expands when scrolled back toward 0.

**Configuration:**
```swift
func configure(tabs: [TopTabItem], activeIndex: Int) { ... }
func updateSelectedTab(_ index: Int) { ... }
func updateSubtitle(_ text: String) { ... }
func restoreCollapseState(_ amount: CGFloat) { ... }
```

### 5.4 BottomTabBarView

Custom `UIView`. Height: 49pt + safe area bottom inset.

**Structure:**
```
BottomTabBarView
├── separator (UIView, 0.5pt height, systemGray4)
├── tabsStackView (UIStackView, horizontal, distribution: fillEqually)
│   ├── BottomTabButton 0
│   │   ├── iconView (UIImageView, SF Symbol, 24pt)
│   │   └── titleLabel (UILabel, 10pt)
│   ├── BottomTabButton 1
│   └── ...
└── padding for safe area
```

**Active state:** icon + label tinted with `tintColor`. Inactive: `secondaryLabel` color.

**Tab change animation:** when `resolvedBottomTabs` changes (different tabs, not just
selection change), crossfade the entire button row:
```swift
UIView.transition(with: tabsStackView, duration: 0.25,
                  options: .transitionCrossDissolve) {
    self.rebuildButtons(from: newTabs)
}
```

**Tap handling:** each button calls `controller.switchBottomTab(to: index)`.

### 5.5 RootPageVC

Root page for any bottom tab at root level. Scrollable content with widgets.

```swift
class RootPageVC: UIViewController, ScrollObservable {
    let scrollView = UIScrollView()
    let stackView = UIStackView()  // vertical, inside scrollView
    let routeKey: String

    var observableScrollView: UIScrollView? { scrollView }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.isNavigationBarHidden = true
        setupScrollView()
        buildWidgets(from: PageTemplateRegistry.template(for: routeKey))
    }
}
```

Widgets are added as arranged subviews of the stack view. Each widget type
(`StatBannerView`, `ImageGridView`, `CardListView`, `SectionHeaderView`)
is a self-contained `UIView` subclass.

Tappable elements (image grid cells, card list rows) call
`controller.pushPage(routeKey:bottomBarOverride:)`.

### 5.6 PageHostVC

Generic page for L2 and L3. Same as RootPageVC but:
- `navigationController?.isNavigationBarHidden = false`
- Has a standard back button
- No `TopTabControlView` (that's in MainContainerVC)
- Still conforms to `ScrollObservable` (for future use)

### 5.7 UINavigationControllerDelegate — context boundary detection

```swift
// In MainContainerVC:
func navigationController(_ nav: UINavigationController,
                          didShow vc: UIViewController, animated: Bool) {
    // Check if we just popped to the root of the current context
    // by checking if the current nav controller's stack is now empty
    // except for the root VC that we set up when creating the context.
    //
    // If the nav controller was at its root and a pop happened,
    // that means the user popped past the context boundary.

    let currentContext = controller.state.activeContext
    let pool = navControllerPool.pool(for: currentContext.id)

    // If the VC that just showed is the root of the current context's
    // first nav controller, AND we were previously deeper, then the
    // user popped back from an override context.
    //
    // More robust: track the "entry VC" for each context and detect
    // when it's been popped off.
}

// Swipe-back cancellation handling:
func navigationController(_ nav: UINavigationController,
                          willShow vc: UIViewController, animated: Bool) {
    guard let coordinator = nav.transitionCoordinator else { return }

    coordinator.notifyWhenInteractionChanges { context in
        if context.isCancelled {
            // Swipe-back was cancelled — restore state
            // Re-show top section if we were about to hide it, etc.
        }
    }
}
```

---

## 6. Scroll coordination detail

### 6.1 Flow

```
RootPageVC.scrollViewDidScroll
    ↓
MainContainerVC (as scroll observer)
    ↓
TopTabControlView.updateForScrollOffset(_:)
    ↓
Height constraint + font size + spacing interpolation
    ↓
controller.saveTopSectionCollapse(amount)
```

### 6.2 Re-wiring on VC change

Every time the visible VC changes (bottom tab switch, push, pop, top tab switch),
MainContainerVC must:

1. Stop observing the old scroll view (remove KVO observer or delegate)
2. Check if top section should be visible
3. If yes: grab new VC's `observableScrollView`, start observing
4. Restore collapse state from `controller.savedTopSectionCollapse()`
5. If no: stop observing (nothing to drive)

### 6.3 KVO approach

```swift
private var scrollObservation: NSKeyValueObservation?

private func wireScrollObservation(to vc: UIViewController?) {
    scrollObservation?.invalidate()
    scrollObservation = nil

    guard let scrollable = vc as? ScrollObservable,
          let scrollView = scrollable.observableScrollView else { return }

    scrollObservation = scrollView.observe(\.contentOffset, options: [.new]) {
        [weak self] scrollView, _ in
        self?.topTabControlView.updateForScrollOffset(scrollView.contentOffset.y)
    }
}
```

---

## 7. Mock data

### 7.1 Top tabs (from API)

| Key | Title | Subtitle | Icon | Selected icon | Selected color | Unselected color |
|---|---|---|---|---|---|---|
| `feed` | Feed | Trending in Feed | `antenna.radiowaves.left.and.right` | `antenna.radiowaves.left.and.right.circle.fill` | `#FF6B35` | `#E8E8E8` |
| `shop` | Shop | Featured Products | `bag` | `bag.fill` | `#4ECDC4` | `#E8E8E8` |
| `messages` | Messages | Your Conversations | `bubble.left` | `bubble.left.fill` | `#7B68EE` | `#E8E8E8` |
| `profile` | Profile | Your Activity | `person.circle` | `person.circle.fill` | `#FF1744` | `#E8E8E8` |

### 7.2 Bottom tabs per top tab (root context)

**Feed:**
| ID | Title | Icon | Route key |
|---|---|---|---|
| `feed_home` | Home | `house` | `feed_home` |
| `feed_explore` | Explore | `safari` | `feed_explore` |
| `feed_alerts` | Alerts | `bell` | `feed_alerts` |

**Shop:**
| ID | Title | Icon | Route key |
|---|---|---|---|
| `shop_browse` | Browse | `square.grid.2x2` | `shop_browse` |
| `shop_cart` | Cart | `cart` | `shop_cart` |
| `shop_orders` | Orders | `shippingbox` | `shop_orders` |

**Messages:**
| ID | Title | Icon | Route key |
|---|---|---|---|
| `msg_inbox` | Inbox | `tray` | `msg_inbox` |
| `msg_sent` | Sent | `paperplane` | `msg_sent` |

**Profile:**
| ID | Title | Icon | Route key |
|---|---|---|---|
| `profile_info` | Info | `info.circle` | `profile_info` |
| `profile_activity` | Activity | `chart.bar` | `profile_activity` |
| `profile_settings` | Settings | `gearshape` | `profile_settings` |

### 7.3 L2 bottom bar overrides

Pushing from Feed → Home (or Feed → Explore):
| ID | Title | Icon | Route key |
|---|---|---|---|
| `detail_overview` | Overview | `doc.text` | `detail_overview` |
| `detail_reviews` | Reviews | `star.bubble` | `detail_reviews` |

Pushing from Shop → Browse:
| ID | Title | Icon | Route key |
|---|---|---|---|
| `product_details` | Details | `info.circle` | `product_details` |
| `product_similar` | Similar | `square.grid.2x2` | `product_similar` |

### 7.4 L3 bottom bar overrides

Pushing from any L2 page:
| ID | Title | Icon | Route key |
|---|---|---|---|
| `checkout_summary` | Summary | `list.clipboard` | `checkout_summary` |
| `checkout_payment` | Payment | `creditcard` | `checkout_payment` |
| `checkout_confirm` | Confirm | `checkmark.seal` | `checkout_confirm` |

### 7.5 Page content templates

Widget types:
- **StatBannerView**: horizontal 2-3 stat cards (80pt height).
  Each card: cornerRadius 12, `systemGray6` bg, large number (28pt semibold) + caption (13pt secondary).
- **ImageGridView**: 2-column grid via `UICollectionView` with `UICollectionViewCompositionalLayout`.
  12pt spacing. Cells: colored square (from palette) + centered SF Symbol (white, 32pt) + title (13pt).
  Cells tappable — trigger push navigation.
- **CardListView**: vertical `UIStackView`, 8pt spacing.
  Rows: 48pt colored square (cornerRadius 8) + title (16pt) + subtitle (13pt secondary).
  Optional `chevron.right` trailing. Rows tappable — trigger push navigation.
- **SectionHeaderView**: `UILabel`, bold 16pt, `secondaryLabel` color, 16pt top margin.

Image placeholder palette (cycle):
`#FFB5BA`, `#B5D8FF`, `#C4F0C5`, `#FFE0B5`, `#D4B5FF`, `#B5F0EE`, `#FFB5E8`, `#E8E8B5`

SF Symbols for placeholders:
`photo`, `bag`, `envelope`, `person.circle`, `star`, `heart`, `cart`, `bell`,
`gift`, `tag`, `bookmark`, `flame`

Page templates:

| Route key | Widgets |
|---|---|
| `feed_home` | StatBanner(3) → Section("Trending") → ImageGrid(8, tappable→`detail_overview`) |
| `feed_explore` | ImageGrid(12, tappable→`detail_overview`) |
| `feed_alerts` | CardList(10, bell icons, tappable→`detail_overview`) |
| `shop_browse` | StatBanner(2) → Section("Featured") → ImageGrid(6, tappable→`product_details`) |
| `shop_cart` | CardList(4) → StatBanner(1, "Total") |
| `shop_orders` | Section("Past orders") → CardList(8) |
| `msg_inbox` | CardList(12, envelope icons) |
| `msg_sent` | CardList(6, muted colors) |
| `profile_info` | StatBanner(3) → Section("About") → CardList(4) |
| `profile_activity` | Section("Recent") → ImageGrid(8) |
| `profile_settings` | CardList(6, chevrons) |
| `detail_overview` | Large colored rect (hero 200pt) → StatBanner(2) → CardList(6, tappable→`checkout_summary`) |
| `detail_reviews` | StatBanner(1, "4.5 avg") → CardList(8, star icons, tappable→`checkout_summary`) |
| `product_details` | Large colored rect (hero) → Section("Specs") → CardList(4, tappable→`checkout_summary`) |
| `product_similar` | ImageGrid(8, tappable→`checkout_summary`) |
| `checkout_summary` | CardList(4, product rows) → StatBanner(1, "Total: $129") |
| `checkout_payment` | CardList(3, payment method rows with chevrons) |
| `checkout_confirm` | StatBanner(1, "Order #4821") → CardList(2, address + delivery) |

### 7.6 Navigation triggers

| Source page | Tappable element | Pushes to | Bottom bar override |
|---|---|---|---|
| `feed_home` | ImageGrid cell | `detail_overview` | [Overview, Reviews] |
| `feed_explore` | ImageGrid cell | `detail_overview` | [Overview, Reviews] |
| `feed_alerts` | CardList row | `detail_overview` | [Overview, Reviews] |
| `shop_browse` | ImageGrid cell | `product_details` | [Details, Similar] |
| `detail_overview` | CardList row | `checkout_summary` | [Summary, Payment, Confirm] |
| `detail_reviews` | CardList row | `checkout_summary` | [Summary, Payment, Confirm] |
| `product_details` | CardList row | `checkout_summary` | [Summary, Payment, Confirm] |
| `product_similar` | ImageGrid cell | `checkout_summary` | [Summary, Payment, Confirm] |

---

## 8. File structure

```
NavPOC/
├── App/
│   ├── AppDelegate.swift
│   └── SceneDelegate.swift              // Creates MainContainerVC, inits controller
│
├── Navigation/
│   ├── Models/
│   │   ├── AppNavigationState.swift     // All value types (section 4.1)
│   │   └── HomePageResponse.swift       // API response model (section 4.3)
│   │
│   ├── NavStateController.swift         // Controller (section 4.2)
│   │
│   └── UIKit/
│       ├── MainContainerVC.swift        // Root container (section 5.1)
│       ├── NavControllerPool.swift      // Nav controller management (section 5.2)
│       ├── TopTabControlView.swift      // Custom top tabs (section 5.3)
│       ├── BottomTabBarView.swift       // Custom bottom bar (section 5.4)
│       ├── RootPageVC.swift             // Root pages (section 5.5)
│       ├── PageHostVC.swift             // L2/L3 pages (section 5.6)
│       └── ScrollObservable.swift       // Protocol (section 5.1)
│
├── Widgets/
│   ├── StatBannerView.swift
│   ├── ImageGridView.swift
│   ├── CardListView.swift
│   └── SectionHeaderView.swift
│
├── MockData/
│   ├── MockHomePageResponse.swift       // Static API response
│   ├── PageTemplateRegistry.swift       // routeKey → widget layout + nav triggers
│   └── MockWidgetData.swift             // Fake titles, numbers, colors, palette
│
├── Debug/
│   └── DebugStateOverlay.swift          // Floating panel (shake to toggle)
│                                        // Shows: top tab, context stack depth,
│                                        // all context tabs, active bottom tab,
│                                        // nav stack depth, top section state
│
└── Info.plist
```

---

## 9. Claude Code prompt

Save this document as `nav-poc-spec.md`, then use:

---

```
Read the file `nav-poc-spec.md`. It is the complete architecture spec for a
contextual bottom bar navigation POC in UIKit.

Build every file listed in section 8. Follow sections 2-7 exactly.

ARCHITECTURE (section 2):
- MainContainerVC owns three regions: TopTabControlView (top), content area
  (middle), BottomTabBarView (bottom). All managed via Auto Layout.
- The top section is OUTSIDE the navigation controllers. It lives in
  MainContainerVC directly.
- Content area hosts one UINavigationController at a time as a child VC.
- Each bottom tab owns its own UINavigationController.
- When a push overrides the bottom bar, NEW UINavigationControllers are created
  for the new tabs. The old set is stashed in NavControllerPool.
- Pop past an override boundary destroys the current set and restores the stashed.

TOP SECTION (sections 2.2, 2.3, 5.3):
- TopTabControlView is fully custom. NOT UISegmentedControl.
- Each tab item: pill-shaped background (cornerRadius = height/2), SF Symbol icon,
  title label. Per-tab colors for selected/unselected. Different SF Symbol for
  selected state.
- Below the tabs: a subtitle label that changes per top tab selection.
- Scroll-responsive: expanded (80pt) → collapsed (44pt) when scrolled past 60pt.
  Subtitle font interpolates 18pt → 8pt. Re-expands when scrolled back to top.
- Visible ONLY when activeBottomTabIndex == 0 AND isAtRoot.
- On push to L2: animated hide via transition coordinator (animate height to 0
  alongside the push transition). On pop to L1: animated show.
- On bottom tab switch away from 0: instant hide. Back to 0 at root: instant show.
- Preserves collapse state across hide/show cycles.
- Swipe-back cancellation: if user starts swiping back from L2 to L1 but cancels,
  the top section show animation is reversed via coordinator.notifyWhenInteractionChanges.

BOTTOM BAR (sections 5.2, 5.4):
- BottomTabBarView: custom UIView. 49pt + safeArea. SF Symbols 24pt + labels 10pt.
- Active tab: tinted. Inactive: secondaryLabel color.
- When tabs change (override): crossfade transition on the button row.
- NavControllerPool: creates, stores, retrieves, destroys UINavigationController
  arrays keyed by BottomBarContext UUID.

SCROLL COORDINATION (section 6):
- ScrollObservable protocol: VCs expose their UIScrollView.
- MainContainerVC uses KVO on contentOffset to drive TopTabControlView.
- Re-wires observation on every visible VC change.
- Only active when top section is visible.

STATE LAYER (section 4):
- NavStateController: pure Swift + Combine. No UIKit imports.
- AppNavigationState has contextStacks: [String: [BottomBarContext]]
  One stack per top tab. Each entry is a set of bottom tabs.
- NavEvent is a PassthroughSubject for push/pop/popContext events.
- shouldShowTopSection is a derived property.

PAGES (sections 5.5, 5.6):
- RootPageVC: UIScrollView + UIStackView. Conforms to ScrollObservable.
  Nav bar hidden. Widgets from PageTemplateRegistry.
- PageHostVC: same but nav bar visible with back button.
  Standard UINavigationBar, system back button.
- Swipe-back gesture works everywhere — it comes free from UINavigationController.
- For swipe-back across context boundaries: UINavigationControllerDelegate detects
  when the root VC of an override context is popped and calls popBottomBarContext().

WIDGETS (section 7.5):
- StatBannerView: horizontal UIStackView, fillEqually. Cards with cornerRadius 12,
  systemGray6, large number (28pt semibold) + caption (13pt secondary). Height 80pt.
- ImageGridView: UICollectionView with UICollectionViewCompositionalLayout. 2-column,
  12pt spacing. Cells: colored square (palette) + centered SF Symbol (white 32pt) +
  title below (13pt). Tappable via delegate callback.
- CardListView: vertical UIStackView, 8pt spacing. Each row: 48pt colored square
  (cornerRadius 8) + title (16pt) + subtitle (13pt) + optional chevron.right.
  Tappable via tap gesture on each row.
- SectionHeaderView: UILabel, bold 16pt, secondaryLabel, 16pt top margin.
- Use the palette from section 7.5 for placeholder colors.

MOCK DATA (section 7):
- MockHomePageResponse: 4 top tabs with full appearance data from section 7.1.
  Each has its bottom tabs from section 7.2.
- PageTemplateRegistry: maps routeKey → array of widget configs.
  Use section 7.5 for layouts and section 7.6 for navigation triggers.
  Tappable widgets should call controller.pushPage with the correct routeKey
  and bottomBarOverride from the triggers table.
- MockWidgetData: fake stat numbers, card titles/subtitles, image grid titles.
  Use varied but plausible content (e.g. "Summer Collection", "Order #4821").

DEBUG:
- DebugStateOverlay: floating UIView, draggable via UIPanGestureRecognizer.
  Semi-transparent dark bg, monospace font, shows: active top tab key,
  context stack depth and all context tab names, active bottom tab index,
  visible nav controller's stack depth, top section visible/collapsed state.
  Toggle via shake gesture (motionEnded in MainContainerVC).

GENERAL:
- Target iOS 15+. Pure UIKit. Combine for state.
- Auto Layout anchors for all layout. No frames.
- SF Symbols for all icons.
- 3 navigation levels: root → detail → sub-detail.
  Both L2 and L3 override the bottom bar with different tabs.
```

---

## 10. React Native mapping notes

The same architecture applies. Key mappings:

| UIKit concept | React Native equivalent |
|---|---|
| `MainContainerVC` | Root `<View>` with flex layout: top section + content + bottom bar |
| `TopTabControlView` | Custom `<Animated.View>` with `useAnimatedStyle` (Reanimated) |
| Scroll coordination | `useAnimatedScrollHandler` on the content `FlatList/ScrollView`. Shared value drives top section height via `useAnimatedStyle`. |
| `UINavigationController` | `react-navigation` native stack per bottom tab |
| `NavControllerPool` | Conditional rendering of stacks: active stack is mounted, stashed stacks stay mounted but hidden (`display: none` or unmounted with state preserved in context) |
| `BottomTabBarView` | Custom `<View>` row of `<TouchableOpacity>` buttons |
| Transition coordinator sync | `react-navigation` header height animated value, or `onTransitionStart`/`onTransitionEnd` from `@react-navigation/native-stack` |
| KVO on contentOffset | `onScroll` with `Animated.event` or `useAnimatedScrollHandler` |
| Child VC containment | React's component tree handles this naturally — swap which stack navigator is rendered |
| Context stashing | Keep all nav stacks in a parent component's state. Toggle visibility. Navigation state preserved by `react-navigation` automatically. |

Key difference: in RN, you don't need the explicit stash/restore mechanism.
All bottom tab stacks can be rendered simultaneously (but only one visible).
`react-navigation` preserves each stack's state as long as the navigator
stays mounted. Use `display: 'none'` on inactive stacks or manage visibility
via absolute positioning.

The state model (`NavStateController`) should be implemented as a Zustand or
Redux store — same shape, same derived values, same methods. The Combine
publishers become store selectors.

---

## 11. Key design decisions

**Why the top section is outside the nav controllers:**
Putting it inside means it exists in one VC, disappears on push (VC slides away),
and needs to be recreated or shared across VCs. Outside means one instance,
controlled show/hide, and no duplication. The `UITabBarController` pattern proves
this works — Apple does the same thing with the bottom bar.

**Why each bottom tab owns a UINavigationController:**
Independent back stacks. The user can be 2 levels deep in "Explore," switch to
"Alerts," browse around, switch back — "Explore" is still 2 levels deep. This
is standard iOS tab behavior.

**Why a context stack instead of flat state:**
Nested overrides. L1 has tabs [A,B,C]. L2 overrides to [D,E]. L3 overrides to
[F,G,H]. Popping from L3 must restore [D,E] exactly. A stack of contexts makes
this automatic — pop the top, previous is there. No reconstruction needed.

**Why scroll coordination via KVO instead of delegate forwarding:**
Only one object can be a `UIScrollView`'s delegate. The page VC might need to
be the delegate for its own layout purposes (e.g., collection view). KVO lets
MainContainerVC observe without stealing the delegate.

**Why NavEvent as a separate PassthroughSubject:**
State changes (via `@Published state`) tell MainContainerVC *what* the state is.
NavEvents tell it *what to do* (push this route, pop). The state change updates
the bottom bar and top section. The nav event triggers the actual nav controller
push/pop. These are two different concerns and separating them avoids ordering issues.

**Why instant hide/show on bottom tab switch but animated on push/pop:**
Bottom tab switches should feel like tab switches — immediate content swap.
Push/pop should feel like navigation — smooth spatial transition. Mixing these
up (animated tab switch, instant push) would feel wrong.
