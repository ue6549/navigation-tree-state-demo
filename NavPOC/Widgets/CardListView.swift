import UIKit

struct CardRow {
    let title: String
    let subtitle: String
    let color: UIColor
    let iconName: String
    let showChevron: Bool
    let onTap: (() -> Void)?
}

final class CardListView: UIView {

    init(rows: [CardRow]) {
        super.init(frame: .zero)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false

        for row in rows {
            stack.addArrangedSubview(makeRow(row))
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func makeRow(_ row: CardRow) -> UIView {
        let container = UIView()

        // Colored icon square
        let iconBox = UIView()
        iconBox.backgroundColor = row.color
        iconBox.layer.cornerRadius = 8
        iconBox.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(systemName: row.iconName))
        icon.tintColor = .white
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconBox.addSubview(icon)
        NSLayoutConstraint.activate([
            iconBox.widthAnchor.constraint(equalToConstant: 48),
            iconBox.heightAnchor.constraint(equalToConstant: 48),
            icon.centerXAnchor.constraint(equalTo: iconBox.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBox.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24)
        ])

        // Text stack
        let titleLabel = UILabel()
        titleLabel.text = row.title
        titleLabel.font = .systemFont(ofSize: 16, weight: .medium)

        let subtitleLabel = UILabel()
        subtitleLabel.text = row.subtitle
        subtitleLabel.font = .systemFont(ofSize: 13)
        subtitleLabel.textColor = .secondaryLabel

        let textStack = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        textStack.axis = .vertical
        textStack.spacing = 2

        // Chevron
        let hStack = UIStackView(arrangedSubviews: [iconBox, textStack])
        hStack.axis = .horizontal
        hStack.spacing = 12
        hStack.alignment = .center
        hStack.translatesAutoresizingMaskIntoConstraints = false

        if row.showChevron {
            let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
            chevron.tintColor = .tertiaryLabel
            chevron.contentMode = .scaleAspectFit
            chevron.setContentHuggingPriority(.required, for: .horizontal)
            hStack.addArrangedSubview(chevron)
        }

        container.addSubview(hStack)
        NSLayoutConstraint.activate([
            hStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            hStack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hStack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hStack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -6)
        ])

        if row.onTap != nil {
            let tap = UITapGestureRecognizer(target: container, action: nil)
            container.addGestureRecognizer(tap)
            // Store callback via associated object pattern via closure capture
            let callback = row.onTap
            let tapTarget = TapTarget(callback: callback)
            tap.addTarget(tapTarget, action: #selector(TapTarget.handle))
            // Retain the TapTarget — UIGestureRecognizer holds targets weakly (assign),
            // so without this the target is deallocated before any tap fires.
            objc_setAssociatedObject(container, &AssociatedKeys.tapTarget, tapTarget, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }

        return container
    }
}

// MARK: - Tap target helper

private enum AssociatedKeys {
    static var tapTarget: UInt8 = 0
}

private final class TapTarget: NSObject {
    let callback: (() -> Void)?
    init(callback: (() -> Void)?) { self.callback = callback }
    @objc func handle() { callback?() }
}
