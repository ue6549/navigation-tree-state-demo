import UIKit

final class PageHostVC: UIViewController, ScrollObservable {

    let scrollView = UIScrollView()
    private let contentView = UIView()
    let routeKey: String
    weak var navController: NavStateController?

    var observableScrollView: UIScrollView? { scrollView }

    init(routeKey: String, controller: NavStateController) {
        self.routeKey = routeKey
        self.navController = controller
        super.init(nibName: nil, bundle: nil)
        title = routeKey.replacingOccurrences(of: "_", with: " ").capitalized
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        setupScrollView()
        buildContent()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func setupScrollView() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        scrollView.addSubview(contentView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    private func buildContent() {
        guard let controller = navController else { return }
        let page = PageTemplateRegistry.page(for: routeKey, controller: controller)
        page.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(page)
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: contentView.topAnchor),
            page.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            page.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            page.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }
}
