import AppKit
import SwiftUI

/// NSImageView plays animated GIFs natively and cheaply.
struct AnimatedGIFView: NSViewRepresentable {
    let url: URL

    final class Coordinator {
        var current: URL?
        var task: Task<Void, Never>?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.animates = true
        v.imageScaling = .scaleAxesIndependently
        v.canDrawSubviewsIntoLayer = true
        v.wantsLayer = true
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        v.setContentHuggingPriority(.defaultLow, for: .vertical)
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }

    func updateNSView(_ v: NSImageView, context: Context) {
        let c = context.coordinator
        guard c.current != url else { return }
        c.current = url
        c.task?.cancel()
        v.image = nil
        c.task = Task { @MainActor in
            guard let data = try? await GIFStore.data(for: url), !Task.isCancelled else { return }
            v.image = NSImage(data: data)
        }
    }

    static func dismantleNSView(_ v: NSImageView, coordinator: Coordinator) {
        coordinator.task?.cancel()
    }
}
