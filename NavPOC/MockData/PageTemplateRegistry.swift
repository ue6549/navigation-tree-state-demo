import UIKit

// MARK: - Bottom bar overrides (from spec section 7.6)

enum BottomBarOverrides {
    static let detailTabs: [BottomTabItem] = [
        BottomTabItem(id: "detail_overview", title: "Overview", iconName: "doc.text", routeKey: "detail_overview"),
        BottomTabItem(id: "detail_reviews", title: "Reviews", iconName: "star.bubble", routeKey: "detail_reviews")
    ]

    static let productTabs: [BottomTabItem] = [
        BottomTabItem(id: "product_details", title: "Details", iconName: "info.circle", routeKey: "product_details"),
        BottomTabItem(id: "product_similar", title: "Similar", iconName: "square.grid.2x2", routeKey: "product_similar")
    ]

    static let checkoutTabs: [BottomTabItem] = [
        BottomTabItem(id: "checkout_summary", title: "Summary", iconName: "list.clipboard", routeKey: "checkout_summary"),
        BottomTabItem(id: "checkout_payment", title: "Payment", iconName: "creditcard", routeKey: "checkout_payment"),
        BottomTabItem(id: "checkout_confirm", title: "Confirm", iconName: "checkmark.seal", routeKey: "checkout_confirm")
    ]
}

// MARK: - Registry

enum PageTemplateRegistry {

    /// Returns a fully constructed page view for the given route key.
    static func page(for routeKey: String, controller: NavStateController) -> UIView {
        let container = UIView()
        let widgets = buildWidgets(for: routeKey, controller: controller)
        for widget in widgets {
            widget.translatesAutoresizingMaskIntoConstraints = false
        }

        var previous: UIView? = nil
        for widget in widgets {
            container.addSubview(widget)
            NSLayoutConstraint.activate([
                widget.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                widget.trailingAnchor.constraint(equalTo: container.trailingAnchor)
            ])
            if let prev = previous {
                widget.topAnchor.constraint(equalTo: prev.bottomAnchor).isActive = true
            } else {
                widget.topAnchor.constraint(equalTo: container.topAnchor).isActive = true
            }
            previous = widget
        }
        previous?.bottomAnchor.constraint(equalTo: container.bottomAnchor).isActive = true
        return container
    }

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    private static func buildWidgets(for routeKey: String, controller: NavStateController) -> [UIView] {
        switch routeKey {

        // --- Feed ---
        case "feed_home":
            return [
                StatBannerView(items: MockWidgetData.statItems([
                    ("142", "Posts"), ("34K", "Followers"), ("89%", "Engagement")
                ])),
                SectionHeaderView(title: "Trending"),
                ImageGridView(items: MockWidgetData.gridItems(count: 8) {
                    controller.pushPage(routeKey: "detail_overview",
                                        bottomBarOverride: BottomBarOverrides.detailTabs)
                })
            ]

        case "feed_explore":
            return [
                ImageGridView(items: MockWidgetData.gridItems(count: 12) {
                    controller.pushPage(routeKey: "detail_overview",
                                        bottomBarOverride: BottomBarOverrides.detailTabs)
                })
            ]

        case "feed_alerts":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 10, iconName: "bell", showChevron: true) {
                    controller.pushPage(routeKey: "detail_overview",
                                        bottomBarOverride: BottomBarOverrides.detailTabs)
                })
            ]

        // --- Shop ---
        case "shop_browse":
            return [
                StatBannerView(items: MockWidgetData.statItems([
                    ("248", "Items"), ("$49", "Avg Price")
                ])),
                SectionHeaderView(title: "Featured"),
                ImageGridView(items: MockWidgetData.gridItems(count: 6) {
                    controller.pushPage(routeKey: "product_details",
                                        bottomBarOverride: BottomBarOverrides.productTabs)
                })
            ]

        case "shop_cart":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 4, iconName: "cart", showChevron: false)),
                StatBannerView(items: MockWidgetData.statItems([("$129", "Total")]))
            ]

        case "shop_orders":
            return [
                SectionHeaderView(title: "Past Orders"),
                CardListView(rows: MockWidgetData.cardRows(count: 8, iconName: "shippingbox", showChevron: true))
            ]

        // --- Messages ---
        case "msg_inbox":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 12, iconName: "envelope", showChevron: true))
            ]

        case "msg_sent":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 6, iconName: "paperplane", showChevron: false))
            ]

        // --- Profile ---
        case "profile_info":
            return [
                StatBannerView(items: MockWidgetData.statItems([
                    ("142", "Orders"), ("4.8★", "Rating"), ("2yr", "Member")
                ])),
                SectionHeaderView(title: "About"),
                CardListView(rows: MockWidgetData.cardRows(count: 4, iconName: "person.circle", showChevron: true))
            ]

        case "profile_activity":
            return [
                SectionHeaderView(title: "Recent"),
                ImageGridView(items: MockWidgetData.gridItems(count: 8, onTap: {}))
            ]

        case "profile_settings":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 6, iconName: "gearshape", showChevron: true))
            ]

        // --- Detail (L2) ---
        case "detail_overview":
            return [
                HeroView(),
                StatBannerView(items: MockWidgetData.statItems([
                    ("4.8★", "Rating"), ("1.2K", "Reviews")
                ])),
                CardListView(rows: MockWidgetData.cardRows(count: 6, iconName: "doc.text", showChevron: true) {
                    controller.pushPage(routeKey: "checkout_summary",
                                        bottomBarOverride: BottomBarOverrides.checkoutTabs)
                })
            ]

        case "detail_reviews":
            return [
                StatBannerView(items: MockWidgetData.statItems([("4.5", "Avg Rating")])),
                CardListView(rows: MockWidgetData.cardRows(count: 8, iconName: "star", showChevron: true) {
                    controller.pushPage(routeKey: "checkout_summary",
                                        bottomBarOverride: BottomBarOverrides.checkoutTabs)
                })
            ]

        case "product_details":
            return [
                HeroView(),
                SectionHeaderView(title: "Specs"),
                CardListView(rows: MockWidgetData.cardRows(count: 4, iconName: "info.circle", showChevron: true) {
                    controller.pushPage(routeKey: "checkout_summary",
                                        bottomBarOverride: BottomBarOverrides.checkoutTabs)
                })
            ]

        case "product_similar":
            return [
                ImageGridView(items: MockWidgetData.gridItems(count: 8) {
                    controller.pushPage(routeKey: "checkout_summary",
                                        bottomBarOverride: BottomBarOverrides.checkoutTabs)
                })
            ]

        // --- Checkout (L3) ---
        case "checkout_summary":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 4, iconName: "list.clipboard", showChevron: false)),
                StatBannerView(items: MockWidgetData.statItems([("$129", "Total: $129")]))
            ]

        case "checkout_payment":
            return [
                CardListView(rows: MockWidgetData.cardRows(count: 3, iconName: "creditcard", showChevron: true))
            ]

        case "checkout_confirm":
            return [
                StatBannerView(items: MockWidgetData.statItems([("Order #4821", "Confirmed")])),
                CardListView(rows: MockWidgetData.cardRows(count: 2, iconName: "location", showChevron: false))
            ]

        default:
            return [SectionHeaderView(title: "Page: \(routeKey)")]
        }
    }
}

// MARK: - Hero placeholder

private final class HeroView: UIView {
    init() {
        super.init(frame: .zero)
        backgroundColor = MockWidgetData.color(at: Int.random(in: 0..<8))
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 200).isActive = true
        layer.cornerRadius = 0
    }
    required init?(coder: NSCoder) { fatalError() }
}
