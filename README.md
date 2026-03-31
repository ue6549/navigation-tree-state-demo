# NavPOC — Navigation State Management

A UIKit proof-of-concept that solves **contextual navigation**: bottom tabs that change based on where you are in the app, independent nav stacks per tab, and a scroll-responsive header — all driven by a single pure-Swift state controller.

---

## The Problem

Most navigation systems treat tabs as fixed. In real product apps the tabs you see should **depend on context** — what you tapped, what level you're at, what content is being shown. Getting this right without spaghetti code is the core challenge.

Three specific problems this solves:

```
❌ Without this pattern
─────────────────────────────────────────────────────────────────
• Tapping into detail content still shows the root tab bar
• Nav stacks bleed across tabs — back on tab B undoes tab A's work
• UI state (collapsed header, active tab) resets on every transition
• Figuring out "where am I?" requires reading scattered UI state
```

```
✅ With NavPOC
─────────────────────────────────────────────────────────────────
• Bottom tabs swap completely when you go deeper — per level
• Each tab keeps its own independent nav stack
• One place owns all navigation state (NavStateController)
• Debug panel shows the full navigation tree live at any time
```

---

## The App — What to Look For

### 1. The Header Collapses as You Scroll

```
 Fully expanded (96pt)              Collapsed (60pt)
┌───────────────────────┐          ┌───────────────────────┐
│ [Feed][Shop][Msg][Pro]│          │ [Feed][Shop][Msg][Pro]│
│ ~~~wave animation~~~  │  scroll  │ ~~~wave animation~~~  │
│ "Trending in Feed"    │  ──────► │                       │
└───────────────────────┘          └───────────────────────┘
│      content          │          │      content          │
│                       │          │                       │
└───────────────────────┘          └───────────────────────┘
```

Scroll down on any page — the header collapses, subtitle shrinks, tabs compress.
Each top tab **independently remembers** its own scroll position.

---

### 2. Top Tabs Don't Remount — The Wave Proves It

Switch between Feed / Shop / Messages / Profile rapidly.

```
  Feed   Shop  Msg  Profile
  ────   ────  ───  ───────
   ↑
   active tab changes
   subtitle text crossfades
   accent color fades in

   but the wave animation never resets — it keeps flowing.
   That continuity is the signal: the container is persistent,
   only the content beneath it swaps.
```

---

### 3. Bottom Tabs Change Per Navigation Level

This is the core of the demo. Tap through three levels — the bottom bar is different at each one.

```
 L1 — Root                    L2 — Detail                  L3 — Checkout
┌──────────────────┐          ┌──────────────────┐         ┌──────────────────┐
│ [Feed] header    │          │ ← back button    │         │ ← back button    │
│ ~~~wave~~~       │  tap     │ (header hidden)  │  tap    │ (header hidden)  │
│ "Trending..."    │  grid ──►│                  │  card ─►│                  │
│                  │          │                  │         │                  │
│ [Home][Exp][Alrt]│          │ [Overview][Revws]│         │ [Summary][Pay]   │
└──────────────────┘          └──────────────────┘         │  [Confirm]       │
                                                            └──────────────────┘
   Root tabs                    Detail tabs                   Checkout tabs
   (per top tab)                (override L2)                 (override L3)
```

**Path to reach L3:**
1. Open the app → Feed tab → Home (bottom tab)
2. Tap any grid image → bottom bar changes to **Overview / Reviews**
3. Tap any card → bottom bar changes to **Summary / Payment / Confirm**
4. Back button → returns to L2 with its tabs restored
5. Back again → returns to L1 with root tabs

---

### 4. Open the Debug Panel

Tap the **`⊞` button** (bottom-right corner, above the tab bar) at any point.

```
┌─────────────────────────────────┐
│ Navigation State          ✕     │
├─────────────────────────────────┤
│ TOP TABS / CONTEXT STACK        │
│ ─────────────────────────────── │
│ ● Feed                  ACTIVE  │
│   └─ L1  root                   │
│      [ home ] explore  alerts   │
│       │                         │
│   ├─ L2  feed_home              │
│      [ overview ]  reviews      │
│       │                         │
│   └─ L3  detail_overview        │
│        summary  [ payment ]     │
│                                 │
│   Shop                          │
│   Messages                      │
│   Profile                       │
├─────────────────────────────────┤
│ STATUS                          │
│ Top section         hidden      │
│ Context depth            L3     │
│ Bottom tab index           1    │
└─────────────────────────────────┘
```

The tree updates live as you navigate. Try navigating while the panel is open.

---

## How It Works

### State lives in one place

```
NavStateController
├── @Published var state: AppNavigationState   ← what IS
└── NavEvent PassthroughSubject                ← what to DO

AppNavigationState
└── contextStacks: [TopTabID: [BottomBarContext]]
                                  │
                    ┌─────────────┼─────────────┐
                    ▼             ▼             ▼
               [rootCtx]   [rootCtx,       [rootCtx,
                            detailCtx]      detailCtx,
                                            checkoutCtx]
                L1 only      L1 + L2         L1 + L2 + L3
```

Each top tab maintains its own **context stack** — an array of `BottomBarContext` values, one per navigation level. Pushing into a new level appends a context. Popping removes the last one. The active tab bar always reads from `contextStack.last`.

---

### The separation that makes it work

```
NavEvent.push  ──►  MainContainerVC creates new nav controllers
                    swaps the visible nav controller
                    updates the bottom bar

$state change  ──►  MainContainerVC syncs bottom bar
                    syncs top tab selection
                    shows/hides header
```

Events tell the container **what happened**. State tells it **what to render**. These are separate subscriptions, which avoids ordering bugs where you read stale state while handling a transition.

---

### Header visibility rule

```swift
var shouldShowTopSection: Bool {
    isAtRoot              // context stack has only 1 entry
    && activeBottomTabIndex == 0   // on the first bottom tab
}
```

Push to L2 → `isAtRoot = false` → header animates away in sync with the push transition via `transitionCoordinator`. Pop back → header animates back in.

---

### Independent nav stacks via pool

```
NavControllerPool
└── pools: [ContextID: [UINavigationController]]
                              │
              ┌───────────────┼───────────────┐
              ▼               ▼               ▼
           NavCtrl          NavCtrl         NavCtrl
          (tab 0)           (tab 1)         (tab 2)
             │
         RootPageVC / PageHostVC
         (built from PageTemplateRegistry)
```

Each `BottomBarContext` gets its own pool of nav controllers — one per tab. Switching bottom tabs just swaps which nav controller is displayed. The nav history of each tab is preserved independently.

---

### Scroll-driven collapse without touching the delegate

```
KVO on scrollView.contentOffset
         │
         ▼
TopTabControlView.updateForScrollOffset(offset)
         │
         ├── heightConstraint.constant  96 → 60
         ├── tabsHeightConstraint       44 → 32
         └── subtitleLabel.fontSize     24 → 12
                    │
                    ▼
         superview?.layoutIfNeeded()   ← content reflows in same frame
```

No `UIScrollViewDelegate`. KVO lets the header observe any scroll view without owning it, so scroll views can be in child view controllers several levels deep.

---

## Key Files

| File | Role |
|------|------|
| `Navigation/NavStateController.swift` | All state mutations, publishes events |
| `Navigation/Models/AppNavigationState.swift` | Pure value type — the entire app's nav state |
| `Navigation/UIKit/MainContainerVC.swift` | Orchestrator — wires state to UIKit |
| `Navigation/UIKit/TopTabControlView.swift` | Collapsing header + wave animation |
| `Navigation/UIKit/NavControllerPool.swift` | Manages nav controller lifetimes |
| `MockData/PageTemplateRegistry.swift` | Maps route keys → pages → nav triggers |
| `Debug/DebugStateOverlay.swift` | Live navigation tree modal |
