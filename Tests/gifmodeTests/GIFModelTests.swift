import Foundation
import Testing
@testable import gifmode

struct GIFModelTests {
    @Test func aspectIsHeightOverWidth() {
        #expect(makeGIF(width: 200, height: 100).aspect == 0.5)
    }

    @Test(arguments: [(0, 100), (100, 0), (0, 0), (-5, 10)])
    func aspectFallsBackForBadDimensions(width: Int, height: Int) {
        #expect(makeGIF(width: width, height: height).aspect == 0.75)
    }

    @Test func stickerFlagFollowsKind() {
        #expect(makeGIF(kind: .stickers).isSticker)
        #expect(!makeGIF(kind: .gifs).isSticker)
        #expect(!makeGIF(kind: nil).isSticker)
    }

    @Test func roundTripsThroughJSON() throws {
        let gif = makeGIF(id: "giphy:stickers:x", title: "Hi", kind: .stickers)
        let decoded = try JSONDecoder().decode(GIF.self, from: JSONEncoder().encode(gif))
        #expect(decoded == gif)
    }

    /// Favorites and recents saved before stickers existed have no "kind"; they must still load as GIFs.
    @Test func decodesItemsSavedBeforeStickersExisted() throws {
        let legacy = """
        {"id":"giphy:old","title":"Old","previewURL":"https://e.com/p.gif","fullURL":"https://e.com/f.gif",
         "width":200,"height":150,"source":"GIPHY"}
        """
        let gif = try JSONDecoder().decode(GIF.self, from: Data(legacy.utf8))
        #expect(gif.kind == nil)
        #expect(!gif.isSticker)
    }

    @Test func providerErrorDescribesStatus() {
        #expect(ProviderError.http("GIPHY", 429).errorDescription == "GIPHY returned HTTP 429")
    }

    @Test func mediaKindLabels() {
        #expect(MediaKind.gifs.label == "GIFs")
        #expect(MediaKind.stickers.label == "Stickers")
    }
}
