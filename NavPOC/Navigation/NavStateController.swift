import Combine
import Foundation

final class NavStateController: ObservableObject {

    @Published private(set) var state = AppNavigationState()

    // MARK: - Convenience publishers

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

    // MARK: - Navigation events

    enum NavEvent {
        case push(routeKey: String, params: [String: String], bottomBarOverride: [BottomTabItem]?)
        case pop
        case popContext
    }

    private let navEventSubject = PassthroughSubject<NavEvent, Never>()

    var navigationEvents: AnyPublisher<NavEvent, Never> {
        navEventSubject.eraseToAnyPublisher()
    }

    // MARK: - Top tab actions

    func switchTopTab(to index: Int) {
        state.activeTopTabIndex = index
    }

    // MARK: - Bottom tab actions

    func switchBottomTab(to index: Int) {
        state.activeContext.activeTabIndex = index
    }

    // MARK: - Push

    func pushPage(routeKey: String,
                  params: [String: String] = [:],
                  bottomBarOverride: [BottomTabItem]? = nil) {
        if let tabs = bottomBarOverride {
            let newContext = BottomBarContext(tabs: tabs, activeTabIndex: 0, sourceRouteKey: routeKey)
            state.currentContextStack.append(newContext)
        }
        navEventSubject.send(.push(routeKey: routeKey, params: params, bottomBarOverride: bottomBarOverride))
    }

    // MARK: - Pop

    func popPage() {
        navEventSubject.send(.pop)
    }

    func popBottomBarContext() {
        guard state.currentContextStack.count > 1 else { return }
        state.currentContextStack.removeLast()
        navEventSubject.send(.popContext)
    }

    // MARK: - Scroll state

    private var topSectionCollapseAmount: CGFloat = 0.0

    func saveTopSectionCollapse(_ amount: CGFloat) {
        topSectionCollapseAmount = amount
    }

    func savedTopSectionCollapse() -> CGFloat {
        topSectionCollapseAmount
    }

    // MARK: - Init from API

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
                    BottomTabItem(id: $0.id, title: $0.title, iconName: $0.icon, routeKey: $0.routeKey)
                }
                let rootContext = BottomBarContext(tabs: bottomTabs, activeTabIndex: 0, sourceRouteKey: nil)
                return (tab.key, [rootContext])
            }
        )

        state.activeTopTabIndex = 0
    }
}
