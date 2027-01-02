import SwiftUI
import UIKit

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        // Swiping the sheet away would leave the other app waiting for an answer.
        isModalInPresentation = true

        let items = extensionContext?.inputItems.compactMap { $0 as? NSExtensionItem } ?? []
        let screen = UIHostingController(rootView: ShareView(model: ShareModel(items: items)) { [weak self] isSent in
            if isSent {
                self?.extensionContext?.completeRequest(returningItems: nil)
            } else {
                self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
            }
        })
        addChild(screen)
        screen.view.frame = view.bounds
        screen.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(screen.view)
        screen.didMove(toParent: self)
    }
}
