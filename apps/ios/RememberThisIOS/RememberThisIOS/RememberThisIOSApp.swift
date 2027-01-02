import SwiftUI

@main
struct RememberThisIOSApp: App {
    var body: some Scene {
        WindowGroup {
            Text("Remember This").task { await Spike.run() }
        }
    }
}
