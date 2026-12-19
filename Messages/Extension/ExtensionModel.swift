import Foundation
import Security
import UIKit

/// Keys live in the extension's own Keychain, so no App Group is needed.
enum ExtKeychain {
    private static let service = "gifmode"

    static func get(_ account: String) -> String {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

@MainActor
@Observable
final class ExtensionModel {
    static let columns = 3

    var query = "" { didSet { if query != oldValue { search() } } }
    var giphyKey = ExtKeychain.get("giphy") { didSet { ExtKeychain.set(giphyKey.trimmed, for: "giphy"); search(immediately: true) } }
    var klipyKey = ExtKeychain.get("klipy") { didSet { ExtKeychain.set(klipyKey.trimmed, for: "klipy"); search(immediately: true) } }
    var rating = UserDefaults.standard.string(forKey: "rating") ?? "pg-13" {
        didSet { UserDefaults.standard.set(rating, forKey: "rating"); search(immediately: true) }
    }
    private(set) var results: [GIF] = []
    private(set) var isLoading = false
    private(set) var errorText: String?
    private(set) var sendingID: String?
    var showSettings = false

    var insert: ((URL, String) async throws -> Void)?
    var expand: (() -> Void)?

    private var task: Task<Void, Never>?
    private var canLoadMore = true
    private let customerID: String = {
        if let id = UserDefaults.standard.string(forKey: "customerID") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "customerID")
        return id
    }()

    var providers: [GIFProvider] {
        var p: [GIFProvider] = []
        if !giphyKey.trimmed.isEmpty { p.append(GiphyProvider(apiKey: giphyKey.trimmed)) }
        if !klipyKey.trimmed.isEmpty { p.append(KlipyProvider(apiKey: klipyKey.trimmed, customerID: customerID)) }
        return p
    }

    func search(immediately: Bool = false) {
        task?.cancel()
        task = Task {
            if !immediately { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load(reset: true)
        }
    }

    func loadMoreIfNeeded(_ gif: GIF) {
        guard canLoadMore, !isLoading, let i = results.firstIndex(of: gif), i >= results.count - 9 else { return }
        task = Task { await load(reset: false) }
    }

    private func load(reset: Bool) async {
        let p = providers
        guard !p.isEmpty else { results = []; return }
        isLoading = true
        defer { isLoading = false }
        let q = query.trimmed
        let (gifs, errors) = await GIFSearch.fetch(providers: p, query: q, offset: reset ? 0 : results.count,
                                                   limit: 36, rating: rating)
        guard !Task.isCancelled, q == query.trimmed else { return }
        if reset { results = gifs } else {
            let known = Set(results.map(\.fullURL))
            results += gifs.filter { !known.contains($0.fullURL) }
        }
        canLoadMore = !gifs.isEmpty
        errorText = gifs.isEmpty && !errors.isEmpty ? errors.joined(separator: "\n") : nil
    }

    /// Downloads the GIF to a real file and drops it into the message field (the user still taps send).
    func send(_ gif: GIF) {
        guard sendingID == nil else { return }
        sendingID = gif.id
        Task {
            defer { sendingID = nil }
            do {
                let url = try await GIFCache.file(for: gif)
                try await insert?(url, url.lastPathComponent)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    /// Masonry columns, shortest-first, so each GIF keeps its aspect ratio.
    var layout: [[Int]] {
        var cols = [[Int]](repeating: [], count: Self.columns)
        var heights = [Double](repeating: 0, count: Self.columns)
        for (i, g) in results.enumerated() {
            let c = heights.indices.min { heights[$0] < heights[$1] }!
            cols[c].append(i)
            heights[c] += g.aspect + 0.05
        }
        return cols
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum GIFCache {
    static let memory: NSCache<NSURL, NSData> = {
        let c = NSCache<NSURL, NSData>()
        c.totalCostLimit = 80 * 1024 * 1024
        return c
    }()

    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 200 << 20)
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: cfg)
    }()

    static func data(for url: URL) async throws -> Data {
        if let hit = memory.object(forKey: url as NSURL) { return hit as Data }
        let (d, _) = try await session.data(from: url)
        memory.setObject(d as NSData, forKey: url as NSURL, cost: d.count)
        return d
    }

    static func file(for gif: GIF) async throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gifmode", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = gif.id.split(separator: ":").last.map(String.init) ?? UUID().uuidString
        let url = dir.appendingPathComponent("gif-\(id.prefix(16)).gif")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        try await data(for: gif.fullURL).write(to: url, options: .atomic)
        return url
    }
}
