import ImageIO
import SwiftUI
import UIKit

struct ExtensionView: View {
    @Bindable var model: ExtensionModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search GIFs", text: $model.query)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if model.isLoading { ProgressView().controlSize(.small) }
                else if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .foregroundStyle(.secondary)
                }
                Button { model.showSettings = true } label: { Image(systemName: "gearshape") }
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .padding(10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)

            content
        }
        .onChange(of: focused) { _, f in if f { model.expand?() } }
        .sheet(isPresented: $model.showSettings) { ExtensionSettings(model: model) }
    }

    @ViewBuilder private var content: some View {
        if model.providers.isEmpty {
            message("Add a GIF source", "Tap the gear and paste a free GIPHY or KLIPY API key.", button: "Add key") {
                model.showSettings = true
            }
        } else if model.results.isEmpty {
            if let e = model.errorText { message("Search failed", e) }
            else if model.isLoading { Spacer() }
            else { message("No GIFs found", "Try different words.") }
        } else {
            ScrollView {
                let cols = model.layout
                HStack(alignment: .top, spacing: 5) {
                    ForEach(cols.indices, id: \.self) { c in
                        LazyVStack(spacing: 5) {
                            ForEach(cols[c], id: \.self) { i in
                                cell(model.results[i])
                            }
                        }
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func cell(_ gif: GIF) -> some View {
        AnimatedGIF(url: gif.previewURL)
            .aspectRatio(1 / max(gif.aspect, 0.2), contentMode: .fit)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                if model.sendingID == gif.id {
                    RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.35))
                    ProgressView().tint(.white)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.send(gif) }
            .onAppear { model.loadMoreIfNeeded(gif) }
            .accessibilityLabel(gif.title.isEmpty ? "GIF" : gif.title)
            .accessibilityAddTraits(.isButton)
    }

    private func message(_ title: String, _ detail: String, button: String? = nil,
                         action: (() -> Void)? = nil) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Text(title).font(.headline)
            Text(detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let button, let action { Button(button, action: action).buttonStyle(.borderedProminent) }
            Spacer()
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

private struct ExtensionSettings: View {
    @Bindable var model: ExtensionModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("GIPHY API key", text: $model.giphyKey)
                    SecureField("KLIPY API key", text: $model.klipyKey)
                } header: { Text("Sources") } footer: {
                    Text("Get a free key at developers.giphy.com. Keys are kept in the Keychain.")
                }
                Section("Content") {
                    Picker("Rating", selection: $model.rating) {
                        Text("G").tag("g"); Text("PG").tag("pg"); Text("PG-13").tag("pg-13"); Text("R").tag("r")
                    }
                }
            }
            .navigationTitle("gifmode")
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

/// UIImageView doesn't animate GIF data on its own, so decode frames with ImageIO.
struct AnimatedGIF: UIViewRepresentable {
    let url: URL

    final class Coordinator { var current: URL?; var task: Task<Void, Never>? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFill
        v.clipsToBounds = true
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        v.setContentHuggingPriority(.defaultLow, for: .vertical)
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }

    func updateUIView(_ v: UIImageView, context: Context) {
        let c = context.coordinator
        guard c.current != url else { return }
        c.current = url
        c.task?.cancel()
        v.image = nil
        c.task = Task { @MainActor in
            guard let data = try? await GIFCache.data(for: url), !Task.isCancelled else { return }
            let image = await Task.detached(priority: .userInitiated) { Self.decode(data) }.value
            if !Task.isCancelled { v.image = image }
        }
    }

    static func dismantleUIView(_ v: UIImageView, coordinator: Coordinator) { coordinator.task?.cancel() }

    nonisolated static func decode(_ data: Data) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(src)
        guard count > 1 else { return UIImage(data: data) }
        var frames: [UIImage] = []
        var total = 0.0
        for i in 0..<count {
            guard let cg = CGImageSourceCreateImageAtIndex(src, i, nil) else { continue }
            let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            var delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? 0
            if delay < 0.011 { delay = (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1 }
            if delay < 0.011 { delay = 0.1 }
            total += delay
            frames.append(UIImage(cgImage: cg))
        }
        return UIImage.animatedImage(with: frames, duration: total)
    }
}
