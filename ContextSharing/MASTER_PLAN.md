# NavPOC — Contextual Bottom Bar Navigation (UIKit)

> **Purpose**: Complete context document for any developer or LLM picking up this project.
> All decisions, architecture, data shapes, and implementation details are captured here.

---

## 1. What This Project Is

A runnable iOS POC demonstrating **contextual bottom bar navigation**: a tab-bar-like container where the bottom bar tabs change dynamically as the user navigates deeper into the app. Built with UIKit + Combine. No third-party libraries.

**Production context**: The architecture is designed for a UIKit + React Native hybrid app. The state layer is pure Swift + Combine (no UIKit imports) so it ports to SwiftUI or bridges to RN cleanly (see section 10 of the original spec).

---

## 2. Problem Statement

The app has:
- A **home screen with 4 top tabs** (data-driven from API)
- Each top tab loads a different root page with **its own bottom bar configuration**
- When users push deeper, some screens **override the bottom bar** with entirely new tabs
- Each bottom tab owns its own `UINavigationController` with an independent back stack
- When the bottom bar changes due to a push override, a new set of nav controllers is created
- Popping restores the previous set with preserved stacks

**Top tabs** appear only at the root level when the first bottom tab is active.

---

## 3. Container Architecture

```
UIWindow
└── MainContainerVC
    ├── topSectionContainer (UIView) — animated 80pt ↔ 0pt
    │   └── TopTabControlView
    │       ├── TabItemViews (pill-shaped, per-tab colors)
    │       └── Subtitle label (scroll-responsive 18pt → 8pt)
    │
    ├── contentContainer (UIView)
    │   └── Active UINavigationController (child VC, swapped on events)
    │
    └── BottomTabBarView (custom 49pt + safeArea)
```

**Key invariant**: The top section and bottom bar live in `MainContainerVC` directly, outside all nav controllers. This matches the `UITabBarController` pattern — one instance, controlled show/hide, no duplication.

---

## 4. Top Section Visibility Rules

The top section (`TopTabControlView`) is visible when ALL of these are true:
- `activeBottomTabIndex == 0`
- The context stack depth is 1 (we're at root, not inside an override)

| Trigger | Animation |
|---|---|
| Push to L2 | Animated hide, in sync with push transition via `transitionCoordinator` |
| Pop back to L1 | Animated show, in sync with pop transition |
| Switch to bottom tab ≠ 0 | Instant hide |
| Switch back to bottom tab 0 at root | Instant show |

Collapse state (expanded 80pt vs scrolled-collapsed 44pt) is preserved across hide/show cycles.

---

## 5. Navigation Model: Context Stack

Each **top tab** maintains a stack of `BottomBarContext` objects. The stack represents nesting of bottom bar overrides:

```
Top tab "Feed":
  [0] Root context:  tabs = [Home, Explore, Alerts]
  [1] L2 override:   tabs = [Overview, Reviews]       ← pushed when entering L2
  [2] L3 override:   tabs = [Summary, Payment, Confirm] ← pushed when entering L3
```

- The active bottom bar is always the **top of this stack**
- Popping a context restores the previous one with all nav stacks preserved
- Each context has its own `UUID` and its own set of `UINavigationController`s in `NavControllerPool`

---

## 6. Navigation Flows

### Push to L2 (with bottom bar override)
1. Controller appends new `BottomBarContext` to `state.currentContextStack`
2. Fires `NavEvent.push(routeKey:, bottomBarOverride:)`
3. `MainContainerVC` creates new nav controllers for the override tabs via `NavControllerPool`
4. Sets the pushed page as root of the first new nav controller
5. Swaps visible nav controller to the new one (child VC containment dance)
6. `BottomTabBarView` crossfades to new tabs
7. Top section animates to hidden via `transitionCoordinator`

### Pop from L2 back to L1
1. User swipes left-edge (custom `UIScreenEdgePanGestureRecognizer` on the override root VC)
2. `controller.popBottomBarContext()` is called on successful swipe
3. Controller removes top context from stack, fires `NavEvent.popContext`
4. `MainContainerVC` destroys L2's nav controllers
5. Swaps back to root nav controllers
6. `BottomTabBarView` crossfades back
7. Top section shows (if bottom tab 0 is active)

### Switch bottom tab (within same context)
1. `controller.switchBottomTab(to:)` updates `state.activeContext.activeTabIndex`
2. `MainContainerVC` swaps visible nav controller
3. Top section shows/hides instantly

### Switch top tab
1. `controller.switchTopTab(to:)` changes `state.activeTopTabIndex`
2. Entire context stack changes to the new top tab's stack
3. `MainContainerVC` swaps all nav controllers

---

## 7. State Model (pure Swift + Combine, no UIKit)

```swift
struct BottomTabItem: Identifiable, Hashable, Codable {
    let id: String; let title: String; let iconName: String; let routeKey: String
}

struct TopTabItem: Identifiable, Codable, Equatable {
    let id: String; let title: String; let subtitle: String
    let iconName: String; let selectedIconName: String
    let selectedColor: String; let unselectedColor: String   // hex strings
}

struct BottomBarContext: Identifiable {
    let id: UUID               // keyed in NavControllerPool
    let tabs: [BottomTabItem]
    var activeTabIndex: Int
    let sourceRouteKey: String?   // nil = root context
}

struct AppNavigationState {
    var topTabs: [TopTabItem]
    var activeTopTabIndex: Int
    var contextStacks: [String: [BottomBarContext]]  // keyed by TopTabItem.id

    // Derived:
    var activeTopTab: TopTabItem
    var currentContextStack: [BottomBarContext]
    var activeContext: BottomBarContext
    var resolvedBottomTabs: [BottomTabItem]
    var activeBottomTabIndex: Int
    var isAtRoot: Bool          // contextStack.count == 1
    var shouldShowTopSection: Bool  // isAtRoot && activeBottomTabIndex == 0
}
```

### NavStateController (Combine)
```swift
final class NavStateController: ObservableObject {
    @Published private(set) var state = AppNavigationState()

    // Convenience publishers (all use removeDuplicates):
    var resolvedBottomTabsPublisher: AnyPublisher<[BottomTabItem], Never>
    var activeBottomTabIndexPublisher: AnyPublisher<Int, Never>
    var shouldShowTopSectionPublisher: AnyPublisher<Bool, Never>
    var activeTopTabPublisher: AnyPublisher<TopTabItem, Never>

    // NavEvent (for UIKit to act on — separate from state changes):
    enum NavEvent { case push(...), pop, popContext }
    var navigationEvents: AnyPublisher<NavEvent, Never>

    // Actions:
    func switchTopTab(to: Int)
    func switchBottomTab(to: Int)
    func pushPage(routeKey:, params:, bottomBarOverride:)
    func popPage()
    func popBottomBarContext()
    func saveTopSectionCollapse(_ amount: CGFloat)
    func configure(from response: HomePageResponse)
}
```

**Why `NavEvent` separate from `@Published state`**: State changes tell `MainContainerVC` *what* the current state is. `NavEvent` tells it *what to do* (push this route, pop). Separating avoids ordering issues.

---

## 8. UIKit Layer

### MainContainerVC
The orchestrator. Subscribes to `NavStateController` via Combine. Responsibilities:
- 3-region Auto Layout (top section, content, bottom bar)
- Child VC containment dance on every nav controller swap
- `UINavigationControllerDelegate` for all nav controllers
  - Animates top section hide/show via `transitionCoordinator`
  - Handles swipe-back cancellation
- Wires KVO scroll observation from active root VC
- Shake gesture → debug overlay

**Child VC containment dance** (required on every swap):
```swift
old.willMove(toParent: nil); old.view.removeFromSuperview(); old.removeFromParent()
addChild(new); contentContainer.addSubview(new.view); /* constrain */ new.didMove(toParent: self)
```

### NavControllerPool
```swift
final class NavControllerPool {
    private var pools: [UUID: [UINavigationController]]

    func createPool(for context: BottomBarContext, rootVCFactory: (BottomTabItem) -> UIViewController) -> [UINavigationController]
    func pool(for contextId: UUID) -> [UINavigationController]?
    func destroyPool(for contextId: UUID)
}
```

### TopTabControlView
- Custom `UIView` (NOT `UISegmentedControl`)
- Each tab: pill-shaped `backgroundView` (`cornerRadius = height/2`), SF Symbol, title label
- Per-tab `selectedColor`/`unselectedColor` (hex strings, different icon per state)
- Subtitle label below tabs, changes per top tab selection
- **Scroll-responsive**: expanded 80pt → collapsed 44pt when scrolled past 60pt
  ```swift
  let amount = min(1.0, max(0.0, offset / 60))
  height = 80 - (36 * amount)
  fontSize = 18 - (10 * amount)   // subtitle label
  ```
- Collapse state preserved via `controller.saveTopSectionCollapse(_:)`

### BottomTabBarView
- Custom `UIView`, 49pt + `safeAreaInsets.bottom`
- SF Symbols 24pt + labels 10pt
- Crossfade entire button row when tabs change:
  ```swift
  UIView.transition(with: tabsStackView, duration: 0.25, options: .transitionCrossDissolve) {
      self.rebuildButtons(from: newTabs)
  }
  ```

### Scroll Coordination
```
RootPageVC.scrollView.contentOffset (KVO) → MainContainerVC → TopTabControlView.updateForScrollOffset(_:)
```
- Uses `NSKeyValueObservation` to avoid stealing scroll delegate
- Re-wired on every visible VC change
- Only active when `shouldShowTopSection == true`

### ScrollObservable Protocol
```swift
protocol ScrollObservable: UIViewController {
    var observableScrollView: UIScrollView? { get }
}
```

### Swipe-back Across Context Boundaries
UINavigationController's built-in swipe-back won't fire at the root VC of an override context (nothing to pop). Solution: `UIScreenEdgePanGestureRecognizer` on the root VC — on successful right swipe (velocity > 200), calls `controller.popBottomBarContext()`.

---

## 9. Page VCs

| VC | Nav bar | Conforms to |
|---|---|---|
| `RootPageVC` | Hidden (top section visible instead) | `ScrollObservable` |
| `PageHostVC` | Visible with system back button | `ScrollObservable` |

Both use `UIScrollView` + `UIStackView` for content. Widgets from `PageTemplateRegistry`.

---

## 10. Widgets

| Widget | Implementation |
|---|---|
| `StatBannerView` | Horizontal `UIStackView`, `fillEqually`. Cards: `systemGray6` bg, `cornerRadius 12`, 80pt height. Number 28pt semibold + caption 13pt secondary. |
| `ImageGridView` | `UICollectionView` + `CompositionalLayout`. 2-column, 12pt spacing. Colored cells + SF Symbol (32pt white) + title (13pt). Tap delegate. |
| `CardListView` | Vertical `UIStackView`, 8pt spacing. Row: 48pt colored square (`cornerRadius 8`) + title 16pt + subtitle 13pt + optional chevron. Tap closure. |
| `SectionHeaderView` | `UILabel`, bold 16pt, `secondaryLabel`, 16pt top margin. |

Color palette (cycle): `#FFB5BA`, `#B5D8FF`, `#C4F0C5`, `#FFE0B5`, `#D4B5FF`, `#B5F0EE`, `#FFB5E8`, `#E8E8B5`

---

## 11. Mock Data

### Top tabs (section 7.1 of original spec)
| Key | Title | Subtitle | Selected color |
|---|---|---|---|
| `feed` | Feed | Trending in Feed | `#FF6B35` |
| `shop` | Shop | Featured Products | `#4ECDC4` |
| `messages` | Messages | Your Conversations | `#7B68EE` |
| `profile` | Profile | Your Activity | `#FF1744` |

### Bottom tabs per top tab (root context, section 7.2)
- **Feed**: `feed_home` (Home/house), `feed_explore` (Explore/safari), `feed_alerts` (Alerts/bell)
- **Shop**: `shop_browse` (Browse/square.grid.2x2), `shop_cart` (Cart/cart), `shop_orders` (Orders/shippingbox)
- **Messages**: `msg_inbox` (Inbox/tray), `msg_sent` (Sent/paperplane)
- **Profile**: `profile_info` (Info/info.circle), `profile_activity` (Activity/chart.bar), `profile_settings` (Settings/gearshape)

### Bottom bar overrides (section 7.3-7.4)
- **L2 detail** (`detail_*`): `[Overview/doc.text, Reviews/star.bubble]`
- **L2 product** (`product_*`): `[Details/info.circle, Similar/square.grid.2x2]`
- **L3 checkout** (`checkout_*`): `[Summary/list.clipboard, Payment/creditcard, Confirm/checkmark.seal]`

### Navigation triggers (section 7.6)
| Source page | Taps → | Pushes to | Bottom bar override |
|---|---|---|---|
| `feed_home`, `feed_explore`, `feed_alerts` | grid/card items | `detail_overview` | Detail tabs |
| `shop_browse` | grid cells | `product_details` | Product tabs |
| `detail_overview`, `detail_reviews`, `product_details`, `product_similar` | card rows | `checkout_summary` | Checkout tabs |

---

## 12. File Structure

```
NavPOC.xcodeproj/               ← Xcode project (generated, iOS 15.0, Swift 5)
NavPOC/
├── App/
│   ├── AppDelegate.swift       ← @main, returns true
│   └── SceneDelegate.swift     ← Creates NavStateController, configures from mock, sets MainContainerVC
├── Navigation/
│   ├── Models/
│   │   ├── AppNavigationState.swift  ← All value types (section 7 above)
│   │   └── HomePageResponse.swift    ← Decodable API response model
│   ├── NavStateController.swift      ← Combine controller (no UIKit)
│   └── UIKit/
│       ├── MainContainerVC.swift     ← Root orchestrator
│       ├── NavControllerPool.swift   ← Pool of UINavigationController sets
│       ├── TopTabControlView.swift   ← Custom top tabs (scroll-responsive)
│       ├── BottomTabBarView.swift    ← Custom bottom bar
│       ├── RootPageVC.swift          ← Root page (nav bar hidden, ScrollObservable)
│       ├── PageHostVC.swift          ← L2/L3 page (nav bar visible)
│       └── ScrollObservable.swift    ← Protocol for scroll observation
├── Widgets/
│   ├── StatBannerView.swift
│   ├── ImageGridView.swift
│   ├── CardListView.swift
│   └── SectionHeaderView.swift
├── MockData/
│   ├── MockHomePageResponse.swift    ← Static HomePageResponse with all 4 top tabs
│   ├── PageTemplateRegistry.swift    ← routeKey → widgets + navigation triggers
│   └── MockWidgetData.swift          ← Fake titles, colors, icons
├── Debug/
│   └── DebugStateOverlay.swift       ← Floating panel, shake to toggle
└── Info.plist
```

---

## 13. Build & Run

```bash
# Build (from project root)
xcodebuild \
  -project NavPOC.xcodeproj \
  -scheme NavPOC \
  -sdk iphonesimulator \
  -destination 'id=<SIMULATOR_UUID>' \
  -configuration Debug \
  build

# Find simulator UUID:
xcrun simctl list devices | grep "iPhone 16"

# Or just open in Xcode:
open NavPOC.xcodeproj
```

**Requirements**: Xcode 14+ on macOS. No external dependencies (no CocoaPods, no SPM packages).

---

## 14. Debug Overlay

Shake the device/simulator → floating dark panel appears showing:
- Active top tab key + title
- Context stack depth + all context tabs
- Active bottom tab index
- Top section visible/hidden state

Drag to reposition. Shake again to dismiss.

---

## 15. Key Design Decisions

**Why top section is outside nav controllers**: One instance, controlled show/hide, no duplication across VCs. Mirrors Apple's `UITabBarController` pattern.

**Why each bottom tab owns a UINavigationController**: Independent back stacks. User can be 2 levels deep in "Explore", switch to "Alerts", come back — "Explore" is still 2 levels deep.

**Why a context stack instead of flat state**: Nested overrides (L1→L2→L3 each have different tabs). Popping automatically restores the previous context's exact tab set without reconstruction.

**Why KVO instead of scroll delegate forwarding**: Only one object can be `UIScrollView`'s delegate. KVO lets `MainContainerVC` observe without stealing the delegate from page VCs.

**Why NavEvent as a separate PassthroughSubject**: State changes (via `@Published`) tell MainContainerVC *what the state is*. NavEvents tell it *what to do*. These are separate concerns — conflating them causes ordering issues.

**Why instant hide/show on bottom tab switch but animated on push/pop**: Tab switches should feel like spatial jumps (immediate). Push/pop should feel like navigation (smooth transition).

**Swift Language Version 5** (not 6): Avoids strict concurrency warnings from `@Published`, KVO callbacks, and UIKit main-thread patterns — none of which are relevant to the POC's purpose.

---

## 16. React Native Mapping (from original spec section 10)

| UIKit concept | React Native equivalent |
|---|---|
| `MainContainerVC` | Root `<View>` with flex layout |
| `TopTabControlView` | Custom `<Animated.View>` with Reanimated |
| Scroll coordination | `useAnimatedScrollHandler`, shared value → `useAnimatedStyle` |
| `UINavigationController` | `react-navigation` native stack per bottom tab |
| `NavControllerPool` | Conditional render: active stack visible, others mounted but hidden (`display: none`) |
| `BottomTabBarView` | Custom `<View>` row of `<TouchableOpacity>` |
| KVO on `contentOffset` | `onScroll` + `Animated.event` |
| `NavStateController` | Zustand or Redux store (same shape, same derived values) |

Key RN difference: No explicit stash/restore mechanism needed. All stacks can be rendered simultaneously; `react-navigation` preserves each stack's state as long as the navigator stays mounted.
