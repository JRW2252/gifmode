import SwiftUI

/// Container app. Its only job is to carry the Messages extension.
@main
struct GifmodeMessagesApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 14) {
                Image(systemName: "sparkle.magnifyingglass").font(.system(size: 48))
                Text("gifmode for Messages").font(.title2.bold())
                Text("Open Messages, start a conversation, then pick gifmode from the apps button (+) next to the text field. Add your GIPHY or KLIPY key with the gear in gifmode's panel.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 380)
            }
            .padding(40)
        }
    }
}
