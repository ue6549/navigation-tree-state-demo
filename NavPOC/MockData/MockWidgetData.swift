import UIKit

enum MockWidgetData {

    static let colorPalette: [UIColor] = [
        UIColor(hex: "#FFB5BA")!, UIColor(hex: "#B5D8FF")!,
        UIColor(hex: "#C4F0C5")!, UIColor(hex: "#FFE0B5")!,
        UIColor(hex: "#D4B5FF")!, UIColor(hex: "#B5F0EE")!,
        UIColor(hex: "#FFB5E8")!, UIColor(hex: "#E8E8B5")!
    ]

    static let placeholderIcons = [
        "photo", "bag", "envelope", "person.circle", "star",
        "heart", "cart", "bell", "gift", "tag", "bookmark", "flame"
    ]

    static let gridTitles = [
        "Summer Collection", "New Arrivals", "Best Sellers", "Weekly Picks",
        "Editor's Choice", "Trending Now", "Flash Sale", "Limited Edition",
        "Staff Picks", "Fan Favorites", "Top Rated", "Exclusive Drops"
    ]

    static let cardTitles = [
        "Order #4821", "Summer Collection", "Delivery Update", "New Message",
        "Payment Confirmed", "Subscription Renewed", "Review Request",
        "Weekend Deal", "Profile Update", "Security Alert", "App Update", "Weekly Report"
    ]

    static let cardSubtitles = [
        "2 items · $129.00", "Delivered yesterday", "Arriving Thursday",
        "From Alex: Hey, just checking...", "Visa ending in 4242",
        "Pro plan · $9.99/mo", "Share your experience", "Save 20% today",
        "Last updated 2 days ago", "Unusual login detected", "v2.4.1 available", "7 days · 142 views"
    ]

    static let statValues = [
        "142", "4.8★", "$2,340", "89%", "12", "34K", "7d", "$129"
    ]

    static let statCaptions = [
        "Total Orders", "Avg Rating", "Revenue", "Satisfaction",
        "Active Now", "Followers", "Streak", "Total: $129"
    ]

    static func color(at index: Int) -> UIColor {
        colorPalette[index % colorPalette.count]
    }

    static func icon(at index: Int) -> String {
        placeholderIcons[index % placeholderIcons.count]
    }

    static func gridItems(count: Int, onTap: @escaping () -> Void) -> [GridItem] {
        (0..<count).map { i in
            GridItem(
                title: gridTitles[i % gridTitles.count],
                color: color(at: i),
                iconName: icon(at: i),
                onTap: onTap
            )
        }
    }

    static func cardRows(count: Int, iconName: String = "bell", showChevron: Bool = true, onTap: (() -> Void)? = nil) -> [CardRow] {
        (0..<count).map { i in
            CardRow(
                title: cardTitles[i % cardTitles.count],
                subtitle: cardSubtitles[i % cardSubtitles.count],
                color: color(at: i),
                iconName: iconName,
                showChevron: showChevron,
                onTap: onTap
            )
        }
    }

    static func statItems(_ specs: [(value: String, caption: String)]) -> [StatItem] {
        specs.map { StatItem(value: $0.value, caption: $0.caption) }
    }
}
