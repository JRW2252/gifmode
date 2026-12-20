import Foundation
import Testing
@testable import gifmode

struct GiphyProviderTests {
    let provider = GiphyProvider(apiKey: "test-key")

    @Test func trendingURLHasNoQuery() {
        let url = provider.requestURL(kind: .gifs, query: "", offset: 0, limit: 36, rating: "pg-13")
        #expect(url.host == "api.giphy.com")
        #expect(url.path == "/v1/gifs/trending")
        let q = queryItems(url)
        #expect(q["api_key"] == "test-key")
        #expect(q["limit"] == "36")
        #expect(q["offset"] == "0")
        #expect(q["rating"] == "pg-13")
        #expect(q["bundle"] == "messaging_non_clips")
        #expect(q["q"] == nil)
        #expect(q["lang"] == nil)
    }

    @Test func searchURLCarriesQueryAndLanguage() {
        let url = provider.requestURL(kind: .gifs, query: "cats & dogs", offset: 72, limit: 36, rating: "g")
        #expect(url.path == "/v1/gifs/search")
        let q = queryItems(url)
        #expect(q["q"] == "cats & dogs")
        #expect(q["offset"] == "72")
        #expect(q["lang"]?.isEmpty == false)
    }

    @Test func stickersUseStickerPathWithoutBundle() {
        let url = provider.requestURL(kind: .stickers, query: "hi", offset: 0, limit: 10, rating: "g")
        #expect(url.path == "/v1/stickers/search")
        #expect(queryItems(url)["bundle"] == nil)
    }

    /// The query must stay a single parameter, whatever the user types.
    @Test func queryCannotInjectParameters() {
        let url = provider.requestURL(kind: .gifs, query: "x&api_key=evil#frag", offset: 0, limit: 10, rating: "g")
        let q = queryItems(url)
        #expect(q["q"] == "x&api_key=evil#frag")
        #expect(q["api_key"] == "test-key")
        #expect(url.fragment == nil)
    }

    @Test func parsesResultsAndSkipsItemsWithoutPreview() throws {
        let gifs = try provider.parse(fixture("giphy-search"), kind: .gifs)
        #expect(gifs.count == 2)

        let first = gifs[0]
        #expect(first.id == "giphy:gifs:abc123")
        #expect(first.title == "Happy Dance")
        #expect(first.previewURL.absoluteString == "https://media.giphy.com/abc123/200w.gif")
        #expect(first.fullURL.absoluteString == "https://media.giphy.com/abc123/giphy.gif")
        #expect(first.width == 200 && first.height == 113)
        #expect(first.source == "GIPHY")
        #expect(first.kind == .gifs)
    }

    @Test func fallsBackToOtherRenditions() throws {
        let gif = try #require(try provider.parse(fixture("giphy-search"), kind: .stickers).last)
        #expect(gif.id == "giphy:stickers:fallback")
        #expect(gif.title == "")
        #expect(gif.previewURL.absoluteString.hasSuffix("200w_d.gif"))
        #expect(gif.fullURL.absoluteString.hasSuffix("original.gif"))
        #expect(gif.width == 640 && gif.height == 480)
    }

    @Test func emptyDataIsEmptyResult() throws {
        #expect(try provider.parse(Data(#"{"data":[]}"#.utf8), kind: .gifs).isEmpty)
    }

    @Test func malformedJSONThrows() {
        #expect(throws: (any Error).self) { try provider.parse(Data("not json".utf8), kind: .gifs) }
    }
}
