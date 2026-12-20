import AppKit
import UniformTypeIdentifiers

/// Downloads, caches and hands GIFs to the pasteboard / drag sessions.
enum GIFStore {
    static let memory: NSCache<NSURL, NSData> = {
        let c = NSCache<NSURL, NSData>()
        c.totalCostLimit = 200 * 1024 * 1024
        return c
    }()

    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 50 << 20, diskCapacity: 500 << 20)
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: cfg)
    }()

    static func data(for url: URL) async throws -> Data {
        if let hit = memory.object(forKey: url as NSURL) { return hit as Data }
        let (data, _) = try await session.data(from: url)
        memory.setObject(data as NSData, forKey: url as NSURL, cost: data.count)
        return data
    }

    static var folder: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("gifmode", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// A file name built only from letters, digits, spaces and dashes. Titles and ids come from
    /// provider APIs, so neither may contribute "/", "." or anything else that could leave `folder`.
    static func fileName(for gif: GIF) -> String {
        func clean(_ s: some StringProtocol) -> String {
            s.components(separatedBy: CharacterSet.alphanumerics.union(.init(charactersIn: " -")).inverted)
                .joined().trimmingCharacters(in: .whitespaces)
        }
        let safe = clean(gif.title).prefix(40)
        let rawID = gif.id.split(separator: ":").last.map(String.init) ?? ""
        let id = clean(rawID).replacingOccurrences(of: " ", with: "")
        return "\(safe.isEmpty ? "gif" : String(safe))-\((id.isEmpty ? UUID().uuidString : id).prefix(12)).gif"
    }

    /// A real .gif file on disk: pasting or dropping a file URL is what keeps the animation in Messages.
    static func file(for gif: GIF) async throws -> URL {
        let url = folder.appendingPathComponent(fileName(for: gif))
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let data = try await data(for: gif.fullURL)
        try data.write(to: url, options: .atomic)
        return url
    }

    @MainActor
    static func copy(_ gif: GIF) async throws {
        let url = try await file(for: gif)
        let data = try Data(contentsOf: url)
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        item.setData(data, forType: NSPasteboard.PasteboardType(UTType.gif.identifier))
        pb.writeObjects([item])
    }

    static func itemProvider(for gif: GIF) -> NSItemProvider {
        let p = NSItemProvider()
        p.suggestedName = fileName(for: gif)
        p.registerFileRepresentation(forTypeIdentifier: UTType.gif.identifier, fileOptions: [], visibility: .all) { done in
            Task {
                do { done(try await file(for: gif), false, nil) } catch { done(nil, false, error) }
            }
            return nil
        }
        return p
    }

    /// Sends ⌘V to whichever app is frontmost (needs Accessibility permission).
    static func pasteIntoFrontApp() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let v: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
