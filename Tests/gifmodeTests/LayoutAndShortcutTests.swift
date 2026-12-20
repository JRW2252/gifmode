import Carbon
import Foundation
import Testing
@testable import gifmode

struct MasonryLayoutTests {
    @Test func emptyInputGivesEmptyColumns() {
        #expect(SearchModel.masonry([], columns: 3) == [[], [], []])
    }

    @Test func fillsShortestColumnFirst() {
        // Item 0 is tall, so items 3 and 4 go to the shorter columns.
        let cols = SearchModel.masonry([2.0, 0.5, 0.5, 0.5, 0.5], columns: 3)
        #expect(cols == [[0], [1, 3], [2, 4]])
    }

    @Test func everyItemAppearsExactlyOnce() {
        let aspects = (0..<50).map { Double($0 % 7) * 0.3 + 0.2 }
        let cols = SearchModel.masonry(aspects, columns: 3)
        #expect(cols.flatMap { $0 }.sorted() == Array(0..<50))
        for col in cols { #expect(col == col.sorted()) }
    }

    @Test func zeroColumnsIsSafe() {
        #expect(SearchModel.masonry([1, 1], columns: 0).isEmpty)
    }
}

struct ShortcutTests {
    @Test func defaultIsOptionCommandG() {
        #expect(Shortcut.default.display == "⌥⌘G")
    }

    @Test func displayOrdersModifiersLikeMacOS() {
        let all = UInt32(cmdKey | optionKey | controlKey | shiftKey)
        #expect(Shortcut(keyCode: 0, modifiers: all, key: "A").display == "⌃⌥⇧⌘A")
        #expect(Shortcut(keyCode: 49, modifiers: UInt32(controlKey), key: "Space").display == "⌃Space")
    }

    @Test func roundTripsThroughJSON() throws {
        let s = Shortcut(keyCode: 5, modifiers: UInt32(cmdKey | shiftKey), key: "G")
        #expect(try JSONDecoder().decode(Shortcut.self, from: JSONEncoder().encode(s)) == s)
    }
}
