import SwiftUI
import AppKit

struct SearchView: View {
    @Bindable var model: SearchModel
    var openSettings: () -> Void
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.4)
            content
            footer
        }
        .frame(width: 560, height: 540)
        .background(.regularMaterial)
        .overlay(alignment: .bottom) {
            if let t = model.toast {
                Text(t)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.thickMaterial, in: Capsule())
                    .padding(.bottom, 40)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.toast)
        .onAppear { fieldFocused = true }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.title3)
                TextField(model.kind == .stickers ? "Search stickers" : "Search GIFs", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($fieldFocused)
                if model.isLoading { ProgressView().controlSize(.small) }
                else if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                Picker("", selection: $model.tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Picker("", selection: $model.kind) {
                    ForEach(MediaKind.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 150)
                .help("Search GIFs or stickers (⌘S switches)")
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
    }

    @ViewBuilder private var content: some View {
        if !model.hasProviders {
            emptyState(icon: "key", title: "Add a GIF source",
                       detail: "Paste a free GIPHY or KLIPY API key in Settings. Add both for the best results.",
                       button: "Open Settings", action: openSettings)
        } else if model.items.isEmpty {
            switch model.tab {
            case .results:
                if let err = model.errorText {
                    emptyState(icon: "exclamationmark.triangle", title: "Search failed", detail: err)
                } else if model.isLoading {
                    Spacer()
                } else {
                    emptyState(icon: "questionmark.square.dashed", title: "No GIFs found", detail: "Try different words.")
                }
            case .favorites:
                emptyState(icon: "star", title: "No favorites yet", detail: "Right-click a GIF, or hover and click the star.")
            case .recents:
                emptyState(icon: "clock", title: "Nothing here yet", detail: "GIFs you send show up here.")
            }
        } else {
            grid
        }
    }

    private var grid: some View {
        let items = model.items
        let cols = model.layout
        return ScrollViewReader { proxy in
            ScrollView {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(cols.indices, id: \.self) { c in
                        LazyVStack(spacing: 6) {
                            ForEach(cols[c], id: \.self) { i in
                                GIFCell(gif: items[i], selected: model.selected == i, model: model)
                                    .id(items[i].id)
                            }
                        }
                    }
                }
                .padding(8)
            }
            .onChange(of: model.selected) { _, new in
                if let new, items.indices.contains(new) {
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(items[new].id, anchor: .center) }
                } else if new == nil {
                    fieldFocused = true
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Label("pick", systemImage: "return")
            Label("copy only", systemImage: "command")
            Label("browse", systemImage: "arrow.up.arrow.down")
            Text("⌘S stickers")
            Spacer()
            if model.tab == .results, model.query.isEmpty, model.hasProviders {
                Text("Trending").foregroundStyle(.secondary)
            }
            Button(action: openSettings) { Image(systemName: "gearshape") }.buttonStyle(.plain)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }

    private func emptyState(icon: String, title: String, detail: String,
                            button: String? = nil, action: (() -> Void)? = nil) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(.tertiary)
            Text(title).font(.headline)
            Text(detail).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let button, let action { Button(button, action: action).padding(.top, 4) }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct GIFCell: View {
    let gif: GIF
    let selected: Bool
    let model: SearchModel
    @StateObject private var hover = HoverState()

    var body: some View {
        GeometryReader { geo in
            AnimatedGIFView(url: gif.previewURL)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1 / max(gif.aspect, 0.2), contentMode: .fit)
        .padding(gif.isSticker ? 6 : 0)
        .background(gif.isSticker ? Color.secondary.opacity(0.06) : Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.accentColor, lineWidth: selected ? 3 : 0)
        }
        .overlay(alignment: .topTrailing) {
            if hover.on || model.isFavorite(gif) {
                Button { model.toggleFavorite(gif) } label: {
                    Image(systemName: model.isFavorite(gif) ? "star.fill" : "star")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(model.isFavorite(gif) ? .yellow : .white)
                        .padding(5)
                        .background(.black.opacity(0.45), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(5)
            }
        }
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .onTapGesture { model.pick(gif) }
        .onDrag { GIFStore.itemProvider(for: gif) }
        .onAppear { model.loadMoreIfNeeded(gif) }
        .help(gif.title.isEmpty ? gif.source : "\(gif.title) · \(gif.source)")
        .contextMenu {
            Button("Paste into Conversation") { model.pick(gif) }
            Button("Copy GIF") {
                Task { try? await GIFStore.copy(gif); model.showToast("Copied") }
            }
            Button(model.isFavorite(gif) ? "Remove from Favorites" : "Add to Favorites") { model.toggleFavorite(gif) }
            Divider()
            Button("Show in Finder") {
                Task {
                    if let url = try? await GIFStore.file(for: gif) {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
            }
        }
    }
}

private final class HoverState: ObservableObject { @Published var on = false }
