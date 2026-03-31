import Foundation

struct HomePageResponse: Decodable {
    let tabs: [TabConfig]

    struct TabConfig: Decodable {
        let key: String
        let title: String
        let subtitle: String
        let icon: String
        let selectedIcon: String
        let selectedColor: String
        let unselectedColor: String
        let bottomBar: [BottomBarItem]
    }

    struct BottomBarItem: Decodable {
        let id: String
        let title: String
        let icon: String
        let routeKey: String
    }
}
