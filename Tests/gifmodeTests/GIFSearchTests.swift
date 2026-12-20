import Foundation
import Testing
@testable import gifmode

struct GIFSearchTests {
    private func gifs(_ prefix: String, _ n: Int) -> [GIF] {
        (0..<n).map { makeGIF(id: "\(prefix):\($0)", url: "https://\(prefix).example/\($0).gif") }
    }

    @Test func interleavesProviders() async {
        let a = StubProvider(name: "A", result: .success(gifs("a", 3)))
        let b = StubProvider(name: "B", result: .success(gifs("b", 1)))
        let (merged, errors) = await GIFSearch.fetch(providers: [a, b], query: "x", offset: 0, limit: 36, rating: "g")
        #expect(merged.map(\.id) == ["a:0", "b:0", "a:1", "a:2"])
        #expect(errors.isEmpty)
    }

    @Test func dropsDuplicateURLsAcrossProviders() async {
        let shared = makeGIF(id: "a:dup", url: "https://cdn.example/same.gif")
        let a = StubProvider(name: "A", result: .success([shared]))
        let b = StubProvider(name: "B", result: .success([makeGIF(id: "b:dup", url: "https://cdn.example/same.gif")]))
        let (merged, _) = await GIFSearch.fetch(providers: [a, b], query: "", offset: 0, limit: 36, rating: "g")
        #expect(merged.map(\.id) == ["a:dup"])
    }

    @Test func reportsFailuresButKeepsOtherResults() async {
        let ok = StubProvider(name: "Good", result: .success(gifs("g", 2)))
        let bad = StubProvider(name: "Bad", result: .failure(ProviderError.http("Bad", 500)))
        let (merged, errors) = await GIFSearch.fetch(providers: [ok, bad], query: "", offset: 0, limit: 36, rating: "g")
        #expect(merged.count == 2)
        #expect(errors == ["Bad: Bad returned HTTP 500"])
    }

    @Test func noProvidersGivesNothing() async {
        let (merged, errors) = await GIFSearch.fetch(providers: [], query: "", offset: 0, limit: 36, rating: "g")
        #expect(merged.isEmpty && errors.isEmpty)
    }

    @Test func singleProviderGetsFullPage() async {
        let calls = Recorder<[Int]>()
        let p = StubProvider(name: "A", result: .success([]), onFetch: { calls.append([$0, $1]) })
        _ = await GIFSearch.fetch(providers: [p], query: "", offset: 36, limit: 36, rating: "g")
        #expect(calls.values == [[36, 36]])
    }

    @Test func pageIsSplitAcrossProviders() async {
        let calls = Recorder<[Int]>()
        let make = { (n: String) in StubProvider(name: n, result: .success([]), onFetch: { calls.append([$0, $1]) }) }
        _ = await GIFSearch.fetch(providers: [make("A"), make("B")], query: "", offset: 72, limit: 36, rating: "g")
        #expect(calls.values == [[36, 18], [36, 18]])
    }

    @Test func perProviderLimitHasAFloor() async {
        let calls = Recorder<[Int]>()
        let make = { (n: String) in StubProvider(name: n, result: .success([]), onFetch: { calls.append([$0, $1]) }) }
        _ = await GIFSearch.fetch(providers: [make("A"), make("B")], query: "", offset: 0, limit: 10, rating: "g")
        #expect(calls.values.allSatisfy { $0[1] == 12 })
    }
}
