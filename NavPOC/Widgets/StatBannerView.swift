import UIKit

struct StatItem {
    let value: String
    let caption: String
}

final class StatBannerView: UIView {

    init(items: [StatItem]) {
        super.init(frame: .zero)
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        for item in items {
            stack.addArrangedSubview(makeCard(item))
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            stack.heightAnchor.constraint(equalToConstant: 80)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func makeCard(_ item: StatItem) -> UIView {
        let card = UIView()
        card.backgroundColor = .systemGray6
        card.layer.cornerRadius = 12

        let valueLabel = UILabel()
        valueLabel.text = item.value
        valueLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        valueLabel.textAlignment = .center

        let captionLabel = UILabel()
        captionLabel.text = item.caption
        captionLabel.font = .systemFont(ofSize: 13)
        captionLabel.textColor = .secondaryLabel
        captionLabel.textAlignment = .center

        let vStack = UIStackView(arrangedSubviews: [valueLabel, captionLabel])
        vStack.axis = .vertical
        vStack.spacing = 2
        vStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(vStack)
        NSLayoutConstraint.activate([
            vStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            vStack.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            vStack.leadingAnchor.constraint(greaterThanOrEqualTo: card.leadingAnchor, constant: 8),
            vStack.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -8)
        ])
        return card
    }
}
