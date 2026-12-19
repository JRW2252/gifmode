import Messages
import SwiftUI
import UIKit

final class MessagesViewController: MSMessagesAppViewController {
    private let model = ExtensionModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        model.insert = { [weak self] url, name in
            guard let self, let conversation = self.activeConversation else { throw ExtensionError.noConversation }
            try await conversation.insertAttachment(url, withAlternateFilename: name)
            self.requestPresentationStyle(.compact)
        }
        model.expand = { [weak self] in
            guard let self, self.presentationStyle != .expanded else { return }
            self.requestPresentationStyle(.expanded)
        }

        let host = UIHostingController(rootView: ExtensionView(model: model))
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        if model.results.isEmpty { model.search(immediately: true) }
    }
}

enum ExtensionError: LocalizedError {
    case noConversation
    var errorDescription: String? { "Open a conversation first." }
}
