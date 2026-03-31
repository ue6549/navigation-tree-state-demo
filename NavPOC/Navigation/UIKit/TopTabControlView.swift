import UIKit

final class TopTabControlView: UIView {

    // MARK: - Public

    weak var controller: NavStateController?
    var onTabSelected: ((Int) -> Void)?

    private(set) var heightConstraint: NSLayoutConstraint!
    private var tabsHeightConstraint: NSLayoutConstraint!

    static let expandedHeight: CGFloat = 96
    static let collapsedHeight: CGFloat = 60
    let collapseThreshold: CGFloat = 60

    private static let expandedTabHeight: CGFloat = 44
    private static let collapsedTabHeight: CGFloat = 32
    private static let expandedFontSize: CGFloat   = 24
    private static let collapsedFontSize: CGFloat  = 12

    static let backgroundDark = UIColor(red: 0.07, green: 0.07, blue: 0.12, alpha: 1)  // #121220

    // MARK: - Private UI

    private let tabsStackView = UIStackView()
    private let subtitleLabel = UILabel()
    private var tabViews: [TabItemView] = []
    private var lastCollapseAmount: CGFloat = -1

    // MARK: - Wave background

    // Subtle per-tab tint layer (behind wave)
    private let tintLayer = CALayer()
    // Thick sine-wave band that scrolls continuously
    private let waveLayer = CAShapeLayer()
    // Tracks the last width used to build the wave path (avoids unnecessary rebuilds)
    private var lastWaveWidth: CGFloat = 0

    // MARK: - Init

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        backgroundColor = TopTabControlView.backgroundDark

        // Tint layer — colour-tinted background per active tab (behind the wave)
        layer.insertSublayer(tintLayer, at: 0)

        // Wave layer — thick sine-wave band scrolling left indefinitely
        waveLayer.fillColor = UIColor.white.withAlphaComponent(0.18).cgColor
        layer.insertSublayer(waveLayer, at: 1)

        tabsStackView.axis = .horizontal
        tabsStackView.distribution = .fillEqually
        tabsStackView.spacing = 8
        tabsStackView.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: TopTabControlView.expandedFontSize, weight: .semibold)
        subtitleLabel.textColor = .white
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(tabsStackView)
        addSubview(subtitleLabel)

        tabsHeightConstraint = tabsStackView.heightAnchor.constraint(
            equalToConstant: TopTabControlView.expandedTabHeight)
        tabsHeightConstraint.isActive = true

        NSLayoutConstraint.activate([
            tabsStackView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            tabsStackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            tabsStackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),

            subtitleLabel.topAnchor.constraint(equalTo: tabsStackView.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -6)
        ])

        heightConstraint = heightAnchor.constraint(equalToConstant: TopTabControlView.expandedHeight)
        heightConstraint.isActive = true

        clipsToBounds = true
    }

    // MARK: - Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        guard w > 0, w != lastWaveWidth else { return }
        lastWaveWidth = w
        rebuildWave(width: w)
    }

    private func rebuildWave(width w: CGFloat) {
        let h = TopTabControlView.expandedHeight

        // Tint layer spans just the visible width
        tintLayer.frame = CGRect(x: 0, y: 0, width: w, height: h)

        // Wave layer is 2× wide so a 1-period leftward shift loops seamlessly
        let totalW = w * 2
        waveLayer.frame = CGRect(x: 0, y: 0, width: totalW, height: h)
        waveLayer.path = makeWavePath(totalWidth: totalW, viewHeight: h, period: w)

        // Restart (or start) the scroll animation
        let anim = CABasicAnimation(keyPath: "transform.translation.x")
        anim.fromValue = 0
        anim.toValue   = -w          // shift exactly one period → seamless loop
        anim.duration  = 4.5
        anim.repeatCount = .greatestFiniteMagnitude
        anim.timingFunction = CAMediaTimingFunction(name: .linear)
        waveLayer.add(anim, forKey: "waveScroll")
    }

    /// Builds a closed "band" path: top edge = sine wave, bottom = same sine + band thickness.
    private func makeWavePath(totalWidth: CGFloat, viewHeight: CGFloat, period: CGFloat) -> CGPath {
        let amplitude: CGFloat    = 9
        let bandThickness: CGFloat = 22
        let midY = viewHeight * 0.52     // band sits slightly below vertical centre

        let path = UIBezierPath()

        // Top edge — left to right
        path.move(to: CGPoint(x: 0, y: midY))
        var x: CGFloat = 0
        while x <= totalWidth {
            path.addLine(to: CGPoint(x: x, y: midY + amplitude * sin(2 * .pi * x / period)))
            x += 2
        }

        // Bottom edge — right to left (same wave, shifted down)
        x = totalWidth
        while x >= 0 {
            path.addLine(to: CGPoint(x: x,
                                     y: midY + bandThickness + amplitude * sin(2 * .pi * x / period)))
            x -= 2
        }

        path.close()
        return path.cgPath
    }

    // MARK: - Configuration

    func configure(tabs: [TopTabItem], activeIndex: Int) {
        tabsStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }
        tabViews = []

        for (i, tab) in tabs.enumerated() {
            let view = TabItemView(tab: tab, isSelected: i == activeIndex)
            view.onTap = { [weak self] in self?.onTabSelected?(i) }
            tabsStackView.addArrangedSubview(view)
            tabViews.append(view)
        }

        if let tab = tabs[safe: activeIndex] {
            subtitleLabel.text = tab.subtitle
            applyTabAccent(hex: tab.selectedColor, animated: false)
        }
    }

    func updateSelectedTab(_ index: Int, animated: Bool = true) {
        let duration: TimeInterval = 0.35

        if animated {
            // Animate pill background colours and alpha in the same UIView block
            UIView.animate(withDuration: duration, delay: 0, options: .curveEaseInOut) {
                for (i, view) in self.tabViews.enumerated() {
                    view.setSelected(i == index)
                }
            }
            // Crossfade the subtitle text
            UIView.transition(with: subtitleLabel, duration: duration, options: .transitionCrossDissolve) {
                self.subtitleLabel.text = self.tabViews[safe: index]?.tab.subtitle
            }
        } else {
            for (i, view) in tabViews.enumerated() {
                view.setSelected(i == index)
            }
            if let tv = tabViews[safe: index] {
                subtitleLabel.text = tv.tab.subtitle
            }
        }

        if let tv = tabViews[safe: index] {
            applyTabAccent(hex: tv.tab.selectedColor, animated: animated)
        }
    }

    /// Updates the tint layer and wave colour to reflect the active top tab.
    private func applyTabAccent(hex: String, animated: Bool = false) {
        guard let color = UIColor(hex: hex) else { return }
        let newTint = color.withAlphaComponent(0.10).cgColor
        let newWave = color.withAlphaComponent(0.30).cgColor

        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.35)
        } else {
            CATransaction.setDisableActions(true)
        }
        tintLayer.backgroundColor = newTint
        waveLayer.fillColor       = newWave
        CATransaction.commit()
    }

    func restoreCollapseState(_ amount: CGFloat) {
        lastCollapseAmount = amount
        applyCollapse(amount: amount)
    }

    // External height setter used by MainContainerVC for show/hide transitions
    func setHeight(_ height: CGFloat) {
        heightConstraint.constant = height
    }

    // MARK: - Scroll responsiveness

    func updateForScrollOffset(_ offset: CGFloat) {
        let amount = min(1.0, max(0.0, offset / collapseThreshold))
        let rounded = (amount * 100).rounded() / 100
        guard rounded != lastCollapseAmount else { return }
        lastCollapseAmount = rounded
        applyCollapse(amount: rounded)
        controller?.saveTopSectionCollapse(rounded)
    }

    private func applyCollapse(amount: CGFloat) {
        // Height: 96 → 60
        let height = TopTabControlView.expandedHeight -
            (TopTabControlView.expandedHeight - TopTabControlView.collapsedHeight) * amount
        heightConstraint.constant = height

        // Tab row: 44 → 32
        let tabH = TopTabControlView.expandedTabHeight -
            (TopTabControlView.expandedTabHeight - TopTabControlView.collapsedTabHeight) * amount
        tabsHeightConstraint.constant = tabH

        // Subtitle font: 24 → 12 (stops shrinking at 12pt)
        let fontSize = TopTabControlView.expandedFontSize -
            (TopTabControlView.expandedFontSize - TopTabControlView.collapsedFontSize) * amount
        subtitleLabel.font = .systemFont(ofSize: fontSize, weight: .semibold)

        // Propagate layout immediately so contentContainer resizes in the same frame
        superview?.setNeedsLayout()
        superview?.layoutIfNeeded()
    }
}

// MARK: - TabItemView

private final class TabItemView: UIView {

    let tab: TopTabItem
    var onTap: (() -> Void)?

    private let backgroundView = UIView()
    private let iconView = UIImageView()
    private let titleLabel = UILabel()

    private static let unselectedBG = UIColor(white: 0.18, alpha: 1)

    init(tab: TopTabItem, isSelected: Bool) {
        self.tab = tab
        super.init(frame: .zero)

        backgroundView.layer.cornerRadius = 8
        backgroundView.translatesAutoresizingMaskIntoConstraints = false

        iconView.contentMode = .scaleAspectFit
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(backgroundView)
        backgroundView.addSubview(iconView)
        backgroundView.addSubview(titleLabel)

        NSLayoutConstraint.activate([
            backgroundView.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            backgroundView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            backgroundView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            backgroundView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),

            iconView.leadingAnchor.constraint(equalTo: backgroundView.leadingAnchor, constant: 8),
            iconView.centerYAnchor.constraint(equalTo: backgroundView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: backgroundView.trailingAnchor, constant: -8),
            titleLabel.centerYAnchor.constraint(equalTo: backgroundView.centerYAnchor)
        ])

        setSelected(isSelected)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ selected: Bool) {
        let selectedColor = UIColor(hex: tab.selectedColor) ?? .systemBlue
        let unselectedColor = TabItemView.unselectedBG

        backgroundView.backgroundColor = selected ? selectedColor : unselectedColor
        iconView.image = UIImage(systemName: selected ? tab.selectedIconName : tab.iconName)
        iconView.tintColor = .white
        titleLabel.text = tab.title
        titleLabel.textColor = selected ? .white : UIColor(white: 0.65, alpha: 1)
        titleLabel.alpha = selected ? 1.0 : 0.80
    }

    @objc private func handleTap() { onTap?() }
}

// MARK: - Helpers

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension UIColor {
    convenience init?(hex: String) {
        var hexStr = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if hexStr.hasPrefix("#") { hexStr.removeFirst() }
        guard hexStr.count == 6, let value = UInt64(hexStr, radix: 16) else { return nil }
        let r = CGFloat((value >> 16) & 0xFF) / 255
        let g = CGFloat((value >> 8) & 0xFF) / 255
        let b = CGFloat(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}
