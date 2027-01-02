// TEMPORARY: lets the UI test hand over a pairing code and open the share sheet.
import RememberThisClient
import SwiftUI

extension View {
    func spike(_ model: AppModel) -> some View {
        let environment = ProcessInfo.processInfo.environment
        return task {
            guard let uri = environment["RT_SPIKE_URI"] else { return }
            do { model.scanned(try Invitation(uri: uri)) } catch { model.notice = error.localizedDescription }
        }
        .overlay(alignment: .bottomLeading) {
            if environment["RT_SPIKE_SHARE"] != nil {
                VStack {
                    ShareLink("Share text", item: "Din Share: șțăîâ, lângă gară 📓")
                    ShareLink("Share link", item: URL(string: "https://example.com/a?b=c")!)
                }
                .padding(30)
            }
        }
    }
}
