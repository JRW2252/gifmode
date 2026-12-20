import Foundation

enum MediaKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case gifs, stickers
    var id: String { rawValue }
    var label: String { self == .gifs ? "GIFs" : "Stickers" }
}

/// One GIF or sticker result, normalised across providers.
struct GIF: Identifiable, Hashable, Codable, Sendable {
    let id: String          // "<provider>:<id>"
    let title: String
    let previewURL: URL     // small animated GIF for the grid
    let fullURL: URL        // GIF that gets pasted/dragged (kept under Messages' size comfort zone)
    let width: Int
    let height: Int
    let source: String
    /// nil on items saved before stickers existed; those are GIFs.
    var kind: MediaKind? = nil

    var isSticker: Bool { kind == .stickers }
    var aspect: Double { width > 0 && height > 0 ? Double(height) / Double(width) : 0.75 }
}

enum ProviderError: LocalizedError {
    case http(String, Int)
    var errorDescription: String? {
        switch self {
        case let .http(name, code): return "\(name) returned HTTP \(code)"
        }
    }
}

protocol GIFProvider: Sendable {
    var name: String { get }
    /// Empty query means trending.
    func fetch(kind: MediaKind, query: String, offset: Int, limit: Int, rating: String) async throws -> [GIF]
}

extension GIFProvider {
    func fetch(query: String, offset: Int, limit: Int, rating: String) async throws -> [GIF] {
        try await fetch(kind: .gifs, query: query, offset: offset, limit: limit, rating: rating)
    }
}

enum APIKey {
    /// GIPHY and KLIPY issue plain alphanumeric keys; dashes and underscores are allowed for margin.
    static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")

    /// Why `key` can't be a valid key for `provider`, or nil if its format is fine.
    /// The message names the offending characters but never repeats the key itself.
    static func problem(with key: String, provider: String) -> String? {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { return "Paste a \(provider) key first." }
        var seen = Set<Unicode.Scalar>()
        let bad = k.unicodeScalars.filter { !allowed.contains($0) && seen.insert($0).inserted }
        guard !bad.isEmpty else { return nil }
        let names = bad.prefix(3).map(describe).joined(separator: ", ")
        return "\(provider) keys only contain letters, numbers, dashes and underscores, but this one has \(names). "
            + "Check that nothing extra was copied along with it."
    }

    private static func describe(_ c: Unicode.Scalar) -> String {
        switch c {
        case " ": return "a space"
        case "\t": return "a tab"
        case "\n", "\r": return "a line break"
        default:
            if CharacterSet.controlCharacters.contains(c) || CharacterSet.whitespaces.contains(c) {
                return "an invisible character"
            }
            return "“\(Character(c))”"
        }
    }
}

/// API URLs carry the key, so these requests never touch the on-disk URL cache.
private let apiSession = URLSession(configuration: .ephemeral)

private func getJSON(_ url: URL, provider: String) async throws -> Data {
    var req = URLRequest(url: url)
    req.timeoutInterval = 10
    let (data, resp) = try await apiSession.data(for: req)
    if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
        throw ProviderError.http(provider, http.statusCode)
    }
    return data
}

// MARK: - GIPHY

struct GiphyProvider: GIFProvider {
    let apiKey: String
    var name: String { "GIPHY" }

    private struct Response: Decodable {
        let data: [Item]
        struct Item: Decodable { let id: String; let title: String?; let images: Images }
        struct Images: Decodable {
            let fixed_width: Rendition?
            let fixed_width_downsampled: Rendition?
            let downsized_medium: Rendition?
            let downsized: Rendition?
            let original: Rendition?
        }
        struct Rendition: Decodable { let url: String?; let width: String?; let height: String? }
    }

    func fetch(kind: MediaKind, query: String, offset: Int, limit: Int, rating: String) async throws -> [GIF] {
        let url = requestURL(kind: kind, query: query, offset: offset, limit: limit, rating: rating)
        return try parse(try await getJSON(url, provider: name), kind: kind)
    }

    func requestURL(kind: MediaKind, query: String, offset: Int, limit: Int, rating: String) -> URL {
        let path = query.isEmpty ? "trending" : "search"
        var c = URLComponents(string: "https://api.giphy.com/v1/\(kind.rawValue)/\(path)")!
        var items = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "rating", value: rating),
        ]
        if kind == .gifs { items.append(URLQueryItem(name: "bundle", value: "messaging_non_clips")) }
        if !query.isEmpty {
            items.append(URLQueryItem(name: "q", value: query))
            items.append(URLQueryItem(name: "lang", value: Locale.current.language.languageCode?.identifier ?? "en"))
        }
        c.queryItems = items
        return c.url!
    }

    func parse(_ data: Data, kind: MediaKind) throws -> [GIF] {
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        return decoded.data.compactMap { item in
            let i = item.images
            guard let preview = (i.fixed_width ?? i.fixed_width_downsampled)?.url.flatMap(URL.init(string:)),
                  let fullR = i.downsized_medium ?? i.downsized ?? i.original,
                  let full = fullR.url.flatMap(URL.init(string:)) else { return nil }
            let w = Int(i.fixed_width?.width ?? fullR.width ?? "") ?? 200
            let h = Int(i.fixed_width?.height ?? fullR.height ?? "") ?? 150
            return GIF(id: "giphy:\(kind.rawValue):\(item.id)", title: item.title ?? "", previewURL: preview,
                       fullURL: full, width: w, height: h, source: name, kind: kind)
        }
    }
}

// MARK: - KLIPY

/// KLIPY's schema isn't formally published, so this parser is deliberately tolerant.
struct KlipyProvider: GIFProvider {
    let apiKey: String
    let customerID: String
    var name: String { "KLIPY" }

    func fetch(kind: MediaKind, query: String, offset: Int, limit: Int, rating: String) async throws -> [GIF] {
        let url = requestURL(kind: kind, query: query, offset: offset, limit: limit)
        return try parse(try await getJSON(url, provider: name), kind: kind)
    }

    func requestURL(kind: MediaKind, query: String, offset: Int, limit: Int) -> URL {
        let path = query.isEmpty ? "trending" : "search"
        // The key is a path segment, so escape anything that could add segments, a query or a fragment.
        let key = apiKey.addingPercentEncoding(withAllowedCharacters: APIKey.allowed) ?? ""
        var c = URLComponents(string: "https://api.klipy.com/api/v1/\(key)/\(kind.rawValue)/\(path)")!
        var items = [
            URLQueryItem(name: "page", value: String(offset / max(limit, 1) + 1)),
            URLQueryItem(name: "per_page", value: String(limit)),
            URLQueryItem(name: "customer_id", value: customerID),
            URLQueryItem(name: "locale", value: Locale.current.identifier),
        ]
        if !query.isEmpty { items.append(URLQueryItem(name: "q", value: query)) }
        c.queryItems = items
        return c.url!
    }

    func parse(_ data: Data, kind: MediaKind) throws -> [GIF] {
        let root = try JSONSerialization.jsonObject(with: data)

        // Expected: { data: { data: [ ... ] } }, but accept a bare array at either level.
        var list: [[String: Any]] = []
        if let top = root as? [String: Any] {
            if let inner = top["data"] as? [String: Any], let arr = inner["data"] as? [[String: Any]] { list = arr }
            else if let arr = top["data"] as? [[String: Any]] { list = arr }
        }

        func gif(_ file: [String: Any], sizes: [String]) -> (URL, Int, Int)? {
            for s in sizes {
                if let size = file[s] as? [String: Any], let g = size["gif"] as? [String: Any],
                   let str = g["url"] as? String, let url = URL(string: str) {
                    let w = (g["width"] as? Int) ?? Int(g["width"] as? String ?? "") ?? 200
                    let h = (g["height"] as? Int) ?? Int(g["height"] as? String ?? "") ?? 150
                    return (url, w, h)
                }
            }
            return nil
        }

        return list.compactMap { item in
            guard let file = item["file"] as? [String: Any],
                  let preview = gif(file, sizes: ["sm", "xs", "md"]),
                  let full = gif(file, sizes: ["md", "hd", "sm"]) else { return nil }
            let id = item["slug"] as? String ?? "\(item["id"] ?? UUID().uuidString)"
            return GIF(id: "klipy:\(kind.rawValue):\(id)", title: item["title"] as? String ?? "", previewURL: preview.0,
                       fullURL: full.0, width: preview.1, height: preview.2, source: name, kind: kind)
        }
    }
}

// MARK: - Merging

enum GIFSearch {
    /// Query every configured provider in parallel and interleave the results,
    /// so the best hits from each source rise to the top together.
    static func fetch(providers: [GIFProvider], kind: MediaKind = .gifs, query: String, offset: Int, limit: Int,
                      rating: String) async -> (gifs: [GIF], errors: [String]) {
        let per = providers.count > 1 ? max(limit / providers.count, 12) : limit
        let perOffset = providers.count > 1 ? offset / providers.count : offset
        var buckets = [[GIF]](repeating: [], count: providers.count)
        var errors: [String] = []

        await withTaskGroup(of: (Int, Result<[GIF], Error>).self) { group in
            for (i, p) in providers.enumerated() {
                group.addTask {
                    do { return (i, .success(try await p.fetch(kind: kind, query: query, offset: perOffset, limit: per, rating: rating))) }
                    catch { return (i, .failure(error)) }
                }
            }
            for await (i, result) in group {
                switch result {
                case let .success(g): buckets[i] = g
                case let .failure(e): errors.append("\(providers[i].name): \(e.localizedDescription)")
                }
            }
        }

        var merged: [GIF] = []
        var seen = Set<String>()
        let longest = buckets.map(\.count).max() ?? 0
        for row in 0..<longest {
            for b in buckets where row < b.count {
                let g = b[row]
                if seen.insert(g.fullURL.absoluteString).inserted { merged.append(g) }
            }
        }
        return (merged, errors)
    }
}
