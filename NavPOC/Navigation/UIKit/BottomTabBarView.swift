import UIKit

final class BottomTabBarView: UIView {

    var onTabSelected: ((Int) -> Void)?

    private let separator = UIView()
    private let tabsStackView = UIStackView()
    private var currentTabs: [BottomTabItem] = []
    private var selectedIndex: Int = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        backgroundColor = .systemBackground

        separator.backgroundColor = .systemGray4
        separator.translatesAutoresizingMaskIntoConstraints = false

        tabsStackView.axis = .horizontal
        tabsStackView.distribution = .fillEqually
        tabsStackView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(separator)
        addSubview(tabsStackView)

        NSLayoutConstraint.activate([
            separator.topAnchor.constraint(equalTo: topAnchor),
            separator.leadingAnchor.constraint(equalTo: leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: trailingAnchor),
            separator.heightAnchor.constraint(equalToConstant: 0.5),

            tabsStackView.topAnchor.constraint(equalTo: separator.bottomAnchor),
            tabsStackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabsStackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabsStackView.heightAnchor.constraint(equalToConstant: 49)
        ])
    }

    func configure(tabs: [BottomTabItem], selectedIndex: Int) {
        self.currentTabs = tabs
        self.selectedIndex = selectedIndex
        rebuildButtons(from: tabs, selectedIndex: selectedIndex, animated: false)
    }

    func updateTabs(_ newTabs: [BottomTabItem], selectedIndex: Int) {
        let tabsChanged = newTabs.map(\.id) != currentTabs.map(\.id)
        self.currentTabs = newTabs
        self.selectedIndex = selectedIndex

        if tabsChanged {
            UIView.transition(with: tabsStackView, duration: 0.25, options: .transitionCrossDissolve) {
                self.rebuildButtons(from: newTabs, selectedIndex: selectedIndex, animated: false)
            }
        } else {
            rebuildButtons(from: newTabs, selectedIndex: selectedIndex, animated: false)
        }
    }

    func updateSelectedIndex(_ index: Int) {
        selectedIndex = index
        for (i, view) in tabsStackView.arrangedSubviews.enumerated() {
            (view as? BottomTabButton)?.setSelected(i == index)
        }
    }

    private func rebuildButtons(from tabs: [BottomTabItem], selectedIndex: Int, animated: Bool) {
        tabsStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (i, tab) in tabs.enumerated() {
            let button = BottomTabButton(tab: tab, isSelected: i == selectedIndex)
            button.onTap = { [weak self] in
                self?.onTabSelected?(i)
            }
            tabsStackView.addArrangedSubview(button)
        }
    }
}

// MARK: - BottomTabButton

private final class BottomTabButton: UIView {

    var onTap: (() -> Void)?

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let tab: BottomTabItem

    init(tab: BottomTabItem, isSelected: Bool) {
        self.tab = tab
        super.init(frame: .zero)

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 10)
        titleLabel.text = tab.title
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 2),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4)
        ])

        setSelected(isSelected)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ selected: Bool) {
        let color: UIColor = selected ? .tintColor : .secondaryLabel
        iconView.image = UIImage(systemName: tab.iconName)
        iconView.tintColor = color
        titleLabel.textColor = color
    }

    @objc private func handleTap() { onTap?() }
}
