import Foundation
import Observation

enum Tab: String, CaseIterable, Identifiable {
    case results = "Search", favorites = "Favorites", recents = "Recent"
    var id: String { rawValue }
}

@MainActor
@Observable
final class SearchModel {
    static let columnCount = 3
    private static let pageSize = 36

    var query = "" { didSet { if query != oldValue { scheduleSearch() } } }
    var tab: Tab = .results { didSet { selected = nil } }
    var kind: MediaKind = MediaKind(rawValue: UserDefaults.standard.string(forKey: "kind") ?? "") ?? .gifs {
        didSet {
            guard kind != oldValue else { return }
            UserDefaults.standard.set(kind.rawValue, forKey: "kind")
            results = []
            scheduleSearch(immediately: true)
        }
    }
    private(set) var results: [GIF] = []
    private(set) var favorites: [GIF] = SearchModel.load("favorites")
    private(set) var recents: [GIF] = SearchModel.load("recents")
    private(set) var isLoading = false
    private(set) var errorText: String?
    private(set) var canLoadMore = true
    var selected: Int?
    var toast: String?

    /// Called by the panel when a GIF has been chosen.
    var onPick: ((GIF) -> Void)?

    private var searchTask: Task<Void, Never>?
    private var pageTask: Task<Void, Never>?
    private let settings = AppSettings.shared

    var items: [GIF] {
        switch tab {
        case .results: results
        case .favorites: favorites
        case .recents: recents
        }
    }

    var hasProviders: Bool { !settings.providers.isEmpty }

    // MARK: Search

    func scheduleSearch(immediately: Bool = false) {
        searchTask?.cancel()
        pageTask?.cancel()
        if tab != .results { tab = .results }
        searchTask = Task {
            if !immediately { try? await Task.sleep(for: .milliseconds(250)) }
            guard !Task.isCancelled else { return }
            await load(reset: true)
        }
    }

    func loadMoreIfNeeded(_ gif: GIF) {
        guard tab == .results, canLoadMore, !isLoading, pageTask == nil,
              let idx = results.firstIndex(of: gif), idx >= results.count - 9 else { return }
        pageTask = Task {
            await load(reset: false)
            pageTask = nil
        }
    }

    private func load(reset: Bool) async {
        let providers = settings.providers
        guard !providers.isEmpty else { results = []; return }
        isLoading = true
        defer { isLoading = false }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let offset = reset ? 0 : results.count
        let kind = self.kind
        let (gifs, errors) = await GIFSearch.fetch(providers: providers, kind: kind, query: q, offset: offset,
                                                   limit: Self.pageSize, rating: settings.rating)
        guard !Task.isCancelled, kind == self.kind,
              q == query.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        if reset {
            results = gifs
            selected = nil
        } else {
            let known = Set(results.map(\.fullURL))
            results += gifs.filter { !known.contains($0.fullURL) }
        }
        canLoadMore = !gifs.isEmpty
        errorText = gifs.isEmpty && !errors.isEmpty ? errors.joined(separator: "\n") : nil
    }

    // MARK: Picking

    func pick(_ gif: GIF) {
        recents.removeAll { $0.id == gif.id }
        recents.insert(gif, at: 0)
        recents = Array(recents.prefix(60))
        Self.save(recents, "recents")
        onPick?(gif)
    }

    func pickSelected() {
        let list = items
        guard !list.isEmpty else { return }
        pick(list[min(selected ?? 0, list.count - 1)])
    }

    func isFavorite(_ gif: GIF) -> Bool { favorites.contains { $0.id == gif.id } }

    func toggleFavorite(_ gif: GIF) {
        if isFavorite(gif) { favorites.removeAll { $0.id == gif.id } }
        else { favorites.insert(gif, at: 0) }
        Self.save(favorites, "favorites")
    }

    func showToast(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if toast == text { toast = nil }
        }
    }

    // MARK: Masonry layout & keyboard navigation

    /// Item indices per column, filled shortest-column-first so aspect ratios are preserved.
    var layout: [[Int]] { Self.masonry(items.map(\.aspect), columns: Self.columnCount) }

    nonisolated static func masonry(_ aspects: [Double], columns: Int) -> [[Int]] {
        guard columns > 0 else { return [] }
        var cols = [[Int]](repeating: [], count: columns)
        var heights = [Double](repeating: 0, count: columns)
        for (i, a) in aspects.enumerated() {
            let c = heights.indices.min { heights[$0] < heights[$1] }!
            cols[c].append(i)
            heights[c] += a + 0.05
        }
        return cols
    }

    /// Returns false when the key should fall through to the search field.
    func move(_ dir: Direction) -> Bool {
        let count = items.count
        guard count > 0 else { return false }
        guard let cur = selected else {
            if dir == .down { selected = 0; return true }
            return false
        }
        let cols = layout
        guard let c = cols.firstIndex(where: { $0.contains(cur) }),
              let r = cols[c].firstIndex(of: cur) else { selected = 0; return true }
        switch dir {
        case .down:
            if r + 1 < cols[c].count { selected = cols[c][r + 1] }
        case .up:
            if r > 0 { selected = cols[c][r - 1] } else { selected = nil }
        case .left, .right:
            let nc = dir == .left ? c - 1 : c + 1
            guard cols.indices.contains(nc), !cols[nc].isEmpty else { return true }
            selected = cols[nc][min(r, cols[nc].count - 1)]
        }
        if let s = selected, tab == .results { loadMoreIfNeeded(items[s]) }
        return true
    }

    enum Direction { case up, down, left, right }

    // MARK: Persistence

    private static func load(_ key: String) -> [GIF] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([GIF].self, from: data)) ?? []
    }

    private static func save(_ gifs: [GIF], _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(gifs), forKey: key)
    }
}
