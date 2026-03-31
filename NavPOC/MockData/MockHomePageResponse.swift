import Foundation

enum MockHomePageResponse {

    static func build() -> HomePageResponse {
        HomePageResponse(tabs: [feedTab, shopTab, messagesTab, profileTab])
    }

    private static let feedTab = HomePageResponse.TabConfig(
        key: "feed",
        title: "Feed",
        subtitle: "Trending in Feed",
        icon: "antenna.radiowaves.left.and.right",
        selectedIcon: "antenna.radiowaves.left.and.right.circle.fill",
        selectedColor: "#FF6B35",
        unselectedColor: "#E8E8E8",
        bottomBar: [
            .init(id: "feed_home", title: "Home", icon: "house", routeKey: "feed_home"),
            .init(id: "feed_explore", title: "Explore", icon: "safari", routeKey: "feed_explore"),
            .init(id: "feed_alerts", title: "Alerts", icon: "bell", routeKey: "feed_alerts")
        ]
    )

    private static let shopTab = HomePageResponse.TabConfig(
        key: "shop",
        title: "Shop",
        subtitle: "Featured Products",
        icon: "bag",
        selectedIcon: "bag.fill",
        selectedColor: "#4ECDC4",
        unselectedColor: "#E8E8E8",
        bottomBar: [
            .init(id: "shop_browse", title: "Browse", icon: "square.grid.2x2", routeKey: "shop_browse"),
            .init(id: "shop_cart", title: "Cart", icon: "cart", routeKey: "shop_cart"),
            .init(id: "shop_orders", title: "Orders", icon: "shippingbox", routeKey: "shop_orders")
        ]
    )

    private static let messagesTab = HomePageResponse.TabConfig(
        key: "messages",
        title: "Messages",
        subtitle: "Your Conversations",
        icon: "bubble.left",
        selectedIcon: "bubble.left.fill",
        selectedColor: "#7B68EE",
        unselectedColor: "#E8E8E8",
        bottomBar: [
            .init(id: "msg_inbox", title: "Inbox", icon: "tray", routeKey: "msg_inbox"),
            .init(id: "msg_sent", title: "Sent", icon: "paperplane", routeKey: "msg_sent")
        ]
    )

    private static let profileTab = HomePageResponse.TabConfig(
        key: "profile",
        title: "Profile",
        subtitle: "Your Activity",
        icon: "person.circle",
        selectedIcon: "person.circle.fill",
        selectedColor: "#FF1744",
        unselectedColor: "#E8E8E8",
        bottomBar: [
            .init(id: "profile_info", title: "Info", icon: "info.circle", routeKey: "profile_info"),
            .init(id: "profile_activity", title: "Activity", icon: "chart.bar", routeKey: "profile_activity"),
            .init(id: "profile_settings", title: "Settings", icon: "gearshape", routeKey: "profile_settings")
        ]
    )
}
