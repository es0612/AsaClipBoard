import Foundation
import Testing
@testable import AsaCore

@Test func snapshotRoundTripsThroughPropertyList() throws {
    let s = PasteboardSnapshot(items: [["public.utf8-plain-text": Data("あ".utf8)]])
    let data = try s.encoded()
    #expect(try PasteboardSnapshot.decoded(from: data) == s)
}
