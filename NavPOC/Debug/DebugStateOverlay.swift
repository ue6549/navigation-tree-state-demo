import UIKit
import Combine

// MARK: - NavDebugViewController

final class NavDebugViewController: UIViewController {

    private let navController: NavStateController
    private var cancellable: AnyCancellable?

    private let scrollView = UIScrollView()
    private let treeStack = UIStackView()

    // MARK: - Init

    init(controller: NavStateController) {
        self.navController = controller
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        bind()
    }

    // MARK: - Setup

    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.07, green: 0.07, blue: 0.12, alpha: 1)

        // Drag handle
        let handle = UIView()
        handle.backgroundColor = UIColor(white: 0.35, alpha: 1)
        handle.layer.cornerRadius = 2.5
        handle.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(handle)

        // Header row
        let titleLabel = UILabel()
        titleLabel.text = "Navigation State"
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let closeBtn = UIButton(type: .system)
        closeBtn.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeBtn.tintColor = UIColor(white: 0.45, alpha: 1)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        closeBtn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)

        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(titleLabel)
        header.addSubview(closeBtn)
        view.addSubview(header)

        // Separator
        let sep = UIView()
        sep.backgroundColor = UIColor(white: 1, alpha: 0.08)
        sep.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sep)

        // Scroll + tree
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        treeStack.axis = .vertical
        treeStack.spacing = 0
        treeStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(treeStack)
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            handle.topAnchor.constraint(equalTo: view.topAnchor, constant: 10),
            handle.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            handle.widthAnchor.constraint(equalToConstant: 36),
            handle.heightAnchor.constraint(equalToConstant: 5),

            header.topAnchor.constraint(equalTo: handle.bottomAnchor, constant: 10),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            header.heightAnchor.constraint(equalToConstant: 44),

            titleLabel.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 20),
            titleLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),

            closeBtn.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            closeBtn.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            closeBtn.widthAnchor.constraint(equalToConstant: 30),
            closeBtn.heightAnchor.constraint(equalToConstant: 30),

            sep.topAnchor.constraint(equalTo: header.bottomAnchor),
            sep.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sep.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sep.heightAnchor.constraint(equalToConstant: 1),

            scrollView.topAnchor.constraint(equalTo: sep.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8),

            treeStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            treeStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            treeStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            treeStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            treeStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    // MARK: - Binding

    private func bind() {
        cancellable = navController.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in self?.render(state) }
    }

    private func render(_ state: AppNavigationState) {
        treeStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard !state.topTabs.isEmpty else { return }

        treeStack.addArrangedSubview(sectionHeader("TOP TABS  /  CONTEXT STACK"))

        for (i, tab) in state.topTabs.enumerated() {
            let isActive = i == state.activeTopTabIndex
            let color = UIColor(hex: tab.selectedColor) ?? .systemBlue
            let contextStack = state.contextStacks[tab.id] ?? []

            treeStack.addArrangedSubview(topTabRow(tab: tab, color: color, isActive: isActive))

            guard isActive else { continue }

            for (j, ctx) in contextStack.enumerated() {
                let isLast = j == contextStack.count - 1
                // Connector line symbol: └─ for last, ├─ otherwise
                let branch = isLast ? "└─" : "├─"
                let source = ctx.sourceRouteKey ?? "root"
                let indent = CGFloat(20 + j * 20)
                treeStack.addArrangedSubview(contextRow(
                    branch: branch, level: j + 1, sourceKey: source,
                    tabs: ctx.tabs, activeTabIndex: ctx.activeTabIndex,
                    indent: indent, isActive: j == contextStack.count - 1
                ))
                // Vertical connector to next level (except after last)
                if !isLast {
                    treeStack.addArrangedSubview(connectorLine(indent: indent + 8))
                }
            }
        }

        treeStack.addArrangedSubview(sectionHeader("STATUS"))
        treeStack.addArrangedSubview(statusRow(
            key: "Top section",
            value: state.shouldShowTopSection ? "visible" : "hidden",
            valueColor: state.shouldShowTopSection ? .systemGreen : .systemOrange
        ))
        treeStack.addArrangedSubview(statusRow(
            key: "Context depth",
            value: "L\(state.contextDepth)",
            valueColor: depthColor(state.contextDepth)
        ))
        treeStack.addArrangedSubview(statusRow(
            key: "Bottom tab index",
            value: "\(state.activeBottomTabIndex)",
            valueColor: .white
        ))

        // Spacer at bottom
        let spacer = UIView()
        spacer.heightAnchor.constraint(equalToConstant: 20).isActive = true
        treeStack.addArrangedSubview(spacer)
    }

    // MARK: - Row builders

    private func sectionHeader(_ title: String) -> UIView {
        let container = UIView()
        container.heightAnchor.constraint(equalToConstant: 36).isActive = true

        let label = UILabel()
        label.text = title
        label.font = .monospacedSystemFont(ofSize: 10, weight: .semibold)
        label.textColor = UIColor(white: 0.45, alpha: 1)
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)

        let line = UIView()
        line.backgroundColor = UIColor(white: 1, alpha: 0.06)
        line.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(line)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6),
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            line.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            line.heightAnchor.constraint(equalToConstant: 1)
        ])
        return container
    }

    private func topTabRow(tab: TopTabItem, color: UIColor, isActive: Bool) -> UIView {
        let container = UIView()
        container.backgroundColor = isActive
            ? color.withAlphaComponent(0.12)
            : UIColor.clear

        // Colored dot
        let dot = UIView()
        dot.backgroundColor = isActive ? color : UIColor(white: 0.3, alpha: 1)
        dot.layer.cornerRadius = 5
        dot.translatesAutoresizingMaskIntoConstraints = false

        // Title
        let title = UILabel()
        title.text = tab.title
        title.font = .systemFont(ofSize: 14, weight: isActive ? .semibold : .regular)
        title.textColor = isActive ? .white : UIColor(white: 0.55, alpha: 1)
        title.translatesAutoresizingMaskIntoConstraints = false

        // Icon
        let icon = UIImageView(image: UIImage(systemName: isActive ? tab.selectedIconName : tab.iconName))
        icon.tintColor = isActive ? color : UIColor(white: 0.4, alpha: 1)
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false

        // "ACTIVE" badge
        let badge = badgeLabel("ACTIVE", color: color)
        badge.isHidden = !isActive
        badge.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(dot)
        container.addSubview(icon)
        container.addSubview(title)
        container.addSubview(badge)

        NSLayoutConstraint.activate([
            dot.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            dot.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),

            icon.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 10),
            icon.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),

            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            title.centerYAnchor.constraint(equalTo: container.centerYAnchor),

            badge.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            badge.centerYAnchor.constraint(equalTo: container.centerYAnchor),

            container.heightAnchor.constraint(equalToConstant: 44)
        ])
        return container
    }

    private func contextRow(branch: String, level: Int, sourceKey: String,
                            tabs: [BottomTabItem], activeTabIndex: Int,
                            indent: CGFloat, isActive: Bool) -> UIView {
        let container = UIView()

        let branchLabel = UILabel()
        branchLabel.text = branch
        branchLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        branchLabel.textColor = UIColor(white: 0.35, alpha: 1)
        branchLabel.translatesAutoresizingMaskIntoConstraints = false

        let levelBadge = badgeLabel("L\(level)", color: depthColor(level))
        levelBadge.translatesAutoresizingMaskIntoConstraints = false

        let sourceLabel = UILabel()
        sourceLabel.text = sourceKey
        sourceLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        sourceLabel.textColor = UIColor(white: 0.5, alpha: 1)
        sourceLabel.translatesAutoresizingMaskIntoConstraints = false

        // Bottom tabs pills row
        let tabsRow = makeTabPills(tabs: tabs, activeIndex: activeTabIndex)
        tabsRow.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(branchLabel)
        container.addSubview(levelBadge)
        container.addSubview(sourceLabel)
        container.addSubview(tabsRow)

        NSLayoutConstraint.activate([
            branchLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: indent),
            branchLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),

            levelBadge.leadingAnchor.constraint(equalTo: branchLabel.trailingAnchor, constant: 6),
            levelBadge.centerYAnchor.constraint(equalTo: branchLabel.centerYAnchor),

            sourceLabel.leadingAnchor.constraint(equalTo: levelBadge.trailingAnchor, constant: 8),
            sourceLabel.centerYAnchor.constraint(equalTo: branchLabel.centerYAnchor),

            tabsRow.topAnchor.constraint(equalTo: branchLabel.bottomAnchor, constant: 6),
            tabsRow.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: indent + 20),
            tabsRow.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
            tabsRow.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10)
        ])
        return container
    }

    private func connectorLine(indent: CGFloat) -> UIView {
        let container = UIView()
        container.heightAnchor.constraint(equalToConstant: 4).isActive = true

        let line = UIView()
        line.backgroundColor = UIColor(white: 0.25, alpha: 1)
        line.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: indent),
            line.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            line.widthAnchor.constraint(equalToConstant: 2),
            line.heightAnchor.constraint(equalToConstant: 4)
        ])
        return container
    }

    private func makeTabPills(tabs: [BottomTabItem], activeIndex: Int) -> UIView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6

        for (i, tab) in tabs.enumerated() {
            let pill = UILabel()
            pill.text = tab.title
            pill.font = .systemFont(ofSize: 11, weight: i == activeIndex ? .semibold : .regular)
            pill.textColor = i == activeIndex ? .black : UIColor(white: 0.65, alpha: 1)
            pill.backgroundColor = i == activeIndex ? .white : UIColor(white: 0.18, alpha: 1)
            pill.layer.cornerRadius = 4
            pill.clipsToBounds = true
            pill.textAlignment = .center
            // Intrinsic size with padding via layout margins
            pill.translatesAutoresizingMaskIntoConstraints = false
            let wrapper = UIView()
            wrapper.translatesAutoresizingMaskIntoConstraints = false
            wrapper.layer.cornerRadius = 4
            wrapper.clipsToBounds = true
            wrapper.backgroundColor = i == activeIndex ? .white : UIColor(white: 0.18, alpha: 1)
            pill.backgroundColor = .clear
            wrapper.addSubview(pill)
            NSLayoutConstraint.activate([
                pill.topAnchor.constraint(equalTo: wrapper.topAnchor, constant: 3),
                pill.leadingAnchor.constraint(equalTo: wrapper.leadingAnchor, constant: 8),
                pill.trailingAnchor.constraint(equalTo: wrapper.trailingAnchor, constant: -8),
                pill.bottomAnchor.constraint(equalTo: wrapper.bottomAnchor, constant: -3)
            ])
            stack.addArrangedSubview(wrapper)
        }
        return stack
    }

    private func statusRow(key: String, value: String, valueColor: UIColor) -> UIView {
        let container = UIView()
        container.heightAnchor.constraint(equalToConstant: 38).isActive = true

        let keyLabel = UILabel()
        keyLabel.text = key
        keyLabel.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        keyLabel.textColor = UIColor(white: 0.55, alpha: 1)
        keyLabel.translatesAutoresizingMaskIntoConstraints = false

        let valueLabel = UILabel()
        valueLabel.text = value
        valueLabel.font = .monospacedSystemFont(ofSize: 12, weight: .semibold)
        valueLabel.textColor = valueColor
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(keyLabel)
        container.addSubview(valueLabel)
        NSLayoutConstraint.activate([
            keyLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            keyLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            valueLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            valueLabel.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }

    private func badgeLabel(_ text: String, color: UIColor) -> UIView {
        let label = UILabel()
        label.text = text
        label.font = .monospacedSystemFont(ofSize: 9, weight: .bold)
        label.textColor = color
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = UIView()
        container.backgroundColor = color.withAlphaComponent(0.15)
        container.layer.cornerRadius = 4
        container.layer.borderWidth = 0.5
        container.layer.borderColor = color.withAlphaComponent(0.4).cgColor
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 5),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -5),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -2)
        ])
        return container
    }

    // MARK: - Helpers

    private func depthColor(_ level: Int) -> UIColor {
        switch level {
        case 1: return .systemCyan
        case 2: return .systemYellow
        case 3: return .systemOrange
        default: return .systemPink
        }
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }
}
