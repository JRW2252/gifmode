import Foundation
import Testing
@testable import gifmode

struct KlipyProviderTests {
    let provider = KlipyProvider(apiKey: "kkey", customerID: "cust-1")

    @Test func trendingURL() {
        let url = provider.requestURL(kind: .gifs, query: "", offset: 0, limit: 36)
        #expect(url.host == "api.klipy.com")
        #expect(url.path == "/api/v1/kkey/gifs/trending")
        let q = queryItems(url)
        #expect(q["page"] == "1")
        #expect(q["per_page"] == "36")
        #expect(q["customer_id"] == "cust-1")
        #expect(q["q"] == nil)
    }

    @Test(arguments: [(0, 36, "1"), (36, 36, "2"), (72, 36, "3"), (10, 0, "11")])
    func pageIsDerivedFromOffset(offset: Int, limit: Int, page: String) {
        let url = provider.requestURL(kind: .stickers, query: "hi", offset: offset, limit: limit)
        #expect(url.path == "/api/v1/kkey/stickers/search")
        #expect(queryItems(url)["page"] == page)
    }

    @Test func parsesNestedResponse() throws {
        let gifs = try provider.parse(fixture("klipy-nested"), kind: .gifs)
        #expect(gifs.count == 2)

        let cat = gifs[0]
        #expect(cat.id == "klipy:gifs:cat-wave")
        #expect(cat.title == "Cat Wave")
        #expect(cat.previewURL.absoluteString.hasSuffix("cat-wave/sm.gif"))
        #expect(cat.fullURL.absoluteString.hasSuffix("cat-wave/md.gif"))
        #expect(cat.width == 220 && cat.height == 160)
        #expect(cat.source == "KLIPY")
    }

    @Test func fallsBackToIdAndOtherSizes() throws {
        let gif = try #require(try provider.parse(fixture("klipy-nested"), kind: .stickers).last)
        #expect(gif.id == "klipy:stickers:7")
        #expect(gif.previewURL.absoluteString.hasSuffix("7/xs.gif"))
        #expect(gif.fullURL.absoluteString.hasSuffix("7/hd.gif"))
        #expect(gif.width == 200 && gif.height == 150)
    }

    @Test func acceptsFlatArray() throws {
        let gifs = try provider.parse(fixture("klipy-flat"), kind: .gifs)
        #expect(gifs.map(\.id) == ["klipy:gifs:flat-one"])
        // Only "md" exists, so it serves as both preview and full.
        #expect(gifs[0].previewURL == gifs[0].fullURL)
    }

    @Test(arguments: [#"{}"#, #"{"data":"oops"}"#, #"[]"#, #"{"data":{"data":{}}}"#])
    func unexpectedShapesGiveNoResults(json: String) throws {
        #expect(try provider.parse(Data(json.utf8), kind: .gifs).isEmpty)
    }

    @Test func malformedJSONThrows() {
        #expect(throws: (any Error).self) { try provider.parse(Data("<html>".utf8), kind: .gifs) }
    }
}
