import Foundation
import Testing
@testable import gifmode

struct GIFStoreTests {
    @Test func usesTitleAndId() {
        let name = GIFStore.fileName(for: makeGIF(id: "giphy:gifs:abc123", title: "Happy Dance"))
        #expect(name == "Happy Dance-abc123.gif")
    }

    @Test func stripsPunctuationFromTitle() {
        let name = GIFStore.fileName(for: makeGIF(id: "giphy:gifs:x1", title: "  Wow!!! It's \"great\" :) "))
        #expect(name == "Wow Its great-x1.gif")
    }

    @Test func emptyTitleFallsBackToGif() {
        #expect(GIFStore.fileName(for: makeGIF(id: "klipy:gifs:7", title: "")) == "gif-7.gif")
        #expect(GIFStore.fileName(for: makeGIF(id: "klipy:gifs:7", title: "???")) == "gif-7.gif")
    }

    @Test func truncatesLongTitleAndId() {
        let name = GIFStore.fileName(for: makeGIF(id: "giphy:gifs:" + String(repeating: "z", count: 40),
                                                  title: String(repeating: "a", count: 100)))
        #expect(name == String(repeating: "a", count: 40) + "-" + String(repeating: "z", count: 12) + ".gif")
    }

    /// Titles and ids come from provider APIs. Neither may steer the file outside the cache folder.
    @Test(arguments: [
        ("klipy:gifs:../../../Library/LaunchAgents/evil", "Nice"),
        ("klipy:gifs:a/b/c", "../../etc/passwd"),
        ("giphy:gifs:..", ".."),
        ("klipy:gifs:/absolute", "/tmp/x"),
        ("klipy:gifs:x\\y\0z", "title\nwith\tcontrol"),
    ])
    func providerDataCannotEscapeCacheFolder(id: String, title: String) {
        let name = GIFStore.fileName(for: makeGIF(id: id, title: title))
        #expect(!name.contains("/"))
        #expect(!name.contains("\\"))
        #expect(!name.contains(".."))
        #expect(name.hasSuffix(".gif"))
        #expect(name.filter { $0 == "." }.count == 1, "only the extension dot: \(name)")

        let folder = URL(fileURLWithPath: "/cache/gifmode", isDirectory: true)
        let file = folder.appendingPathComponent(name).standardizedFileURL
        #expect(file.deletingLastPathComponent().path == folder.path)
    }

    @Test func idMadeOfOnlyUnsafeCharactersStillGetsAName() {
        let name = GIFStore.fileName(for: makeGIF(id: "klipy:gifs:../..", title: "x"))
        #expect(name.hasPrefix("x-"))
        #expect(name.count == "x-".count + 12 + ".gif".count)
    }
}
