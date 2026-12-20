import Foundation
import Testing
@testable import gifmode

struct APIKeyValidationTests {
    @Test(arguments: ["abc123XYZ", "dGVzdC1rZXk", "key-with-dash", "key_with_underscore", "  padded123  ", "trailing-newline\n"])
    func acceptsWellFormedKeys(key: String) {
        #expect(APIKey.problem(with: key, provider: "KLIPY") == nil)
    }

    @Test(arguments: ["", "   ", "\n"])
    func rejectsEmptyKeys(key: String) throws {
        let problem = try #require(APIKey.problem(with: key, provider: "GIPHY"))
        #expect(problem.contains("Paste a GIPHY key"))
    }

    @Test(arguments: [
        ("abc?x=1", "“?”"),
        ("abc#frag", "“#”"),
        ("abc/../x", "“/”"),
        ("\"abc123\"", "“\"”"),
        ("abc 123", "a space"),
        ("abc\t123", "a tab"),
        ("abc\n123", "a line break"),
        ("abc\u{200B}123", "an invisible character"),
        ("abc.def", "“.”"),
        ("abcé123", "“é”"),
    ])
    func rejectsCharactersThatDontBelong(key: String, named: String) throws {
        let problem = try #require(APIKey.problem(with: key, provider: "KLIPY"))
        #expect(problem.hasPrefix("KLIPY keys only contain letters, numbers, dashes and underscores"))
        #expect(problem.contains(named), "\(problem)")
    }

    @Test func namesEachBadCharacterOnceAndAtMostThree() throws {
        let problem = try #require(APIKey.problem(with: "a??b##c//d..e", provider: "KLIPY"))
        #expect(problem.contains("“?”, “#”, “/”"))
        #expect(!problem.contains("“.”"))
    }

    /// The error appears on screen, so it must not echo the secret back.
    @Test func neverRepeatsTheKey() throws {
        let key = "SuperSecretKeyValue123?"
        let problem = try #require(APIKey.problem(with: key, provider: "KLIPY"))
        #expect(!problem.contains("SuperSecretKeyValue123"))
    }
}

struct KlipyKeyEscapingTests {
    private func url(for key: String) -> URL {
        KlipyProvider(apiKey: key, customerID: "c").requestURL(kind: .gifs, query: "cats", offset: 0, limit: 36)
    }

    @Test func plainKeyIsUnchanged() {
        #expect(url(for: "abc123").path == "/api/v1/abc123/gifs/search")
    }

    /// Keys saved before validation existed, or typed in the Messages extension, still can't reroute the request.
    @Test(arguments: ["abc?x=1", "abc#frag", "abc/../../x", "../..", "a b\"c"])
    func oddKeysStayOnePathSegment(key: String) throws {
        let u = url(for: key)
        let parts = URLComponents(url: u, resolvingAgainstBaseURL: false)!
        #expect(u.host == "api.klipy.com")
        #expect(parts.fragment == nil)
        #expect(parts.percentEncodedPath.split(separator: "/").count == 5, "\(parts.percentEncodedPath)")
        #expect(parts.percentEncodedPath.hasPrefix("/api/v1/"))
        #expect(parts.percentEncodedPath.hasSuffix("/gifs/search"))
        let q = queryItems(u)
        #expect(q["q"] == "cats")
        #expect(q["x"] == nil)
        // The server still receives the key exactly as typed.
        let segment = parts.percentEncodedPath.split(separator: "/")[2]
        #expect(segment.removingPercentEncoding == key)
    }
}
