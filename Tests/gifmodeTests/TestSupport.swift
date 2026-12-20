import Foundation
@testable import gifmode

func fixture(_ name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
        throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: name])
    }
    return try Data(contentsOf: url)
}

func makeGIF(id: String = "test:gifs:1", title: String = "", url: String = "https://example.com/1.gif",
             width: Int = 200, height: Int = 150, source: String = "Test", kind: MediaKind? = .gifs) -> GIF {
    GIF(id: id, title: title, previewURL: URL(string: url)!, fullURL: URL(string: url)!,
        width: width, height: height, source: source, kind: kind)
}

func queryItems(_ url: URL) -> [String: String] {
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
}

/// A provider that returns canned results (or an error) without touching the network.
struct StubProvider: GIFProvider {
    let name: String
    var result: Result<[GIF], Error>
    var onFetch: (@Sendable (_ offset: Int, _ limit: Int) -> Void)? = nil

    func fetch(kind: MediaKind, query: String, offset: Int, limit: Int, rating: String) async throws -> [GIF] {
        onFetch?(offset, limit)
        return try result.get()
    }
}

/// Records values from concurrent callbacks.
final class Recorder<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T] = []
    func append(_ value: T) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [T] { lock.lock(); defer { lock.unlock() }; return storage }
}
