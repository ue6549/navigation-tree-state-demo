import UIKit

final class NavControllerPool {

    private var pools: [UUID: [UINavigationController]] = [:]

    func createPool(for context: BottomBarContext,
                    rootVCFactory: (BottomTabItem) -> UIViewController) -> [UINavigationController] {
        let navControllers = context.tabs.map { tab -> UINavigationController in
            let rootVC = rootVCFactory(tab)
            let nav = UINavigationController(rootViewController: rootVC)
            // Root context hides nav bar (top section visible instead); override contexts show it
            nav.isNavigationBarHidden = (context.sourceRouteKey == nil)
            return nav
        }
        pools[context.id] = navControllers
        return navControllers
    }

    func pool(for contextId: UUID) -> [UINavigationController]? {
        pools[contextId]
    }

    func activeNavController(contextId: UUID, tabIndex: Int) -> UINavigationController? {
        pools[contextId]?[safe: tabIndex]
    }

    func destroyPool(for contextId: UUID) {
        pools.removeValue(forKey: contextId)
    }

    func destroyAll() {
        pools.removeAll()
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
