import Foundation

struct BottomTabItem: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let iconName: String
    let routeKey: String
}

struct TopTabItem: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let iconName: String
    let selectedIconName: String
    let selectedColor: String
    let unselectedColor: String
}

struct BottomBarContext: Identifiable {
    let id: UUID
    let tabs: [BottomTabItem]
    var activeTabIndex: Int
    let sourceRouteKey: String?

    init(tabs: [BottomTabItem], activeTabIndex: Int = 0, sourceRouteKey: String?) {
        self.id = UUID()
        self.tabs = tabs
        self.activeTabIndex = activeTabIndex
        self.sourceRouteKey = sourceRouteKey
    }
}

struct AppNavigationState {
    var topTabs: [TopTabItem] = []
    var activeTopTabIndex: Int = 0

    /// Per top tab: stack of bottom bar contexts (index 0 = root).
    var contextStacks: [String: [BottomBarContext]] = [:]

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
