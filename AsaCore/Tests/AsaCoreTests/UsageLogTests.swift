import Foundation
import Testing
@testable import AsaCore

struct UsageLogTests {
    static let tokyo: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()

    static func date(_ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        tokyo.date(from: DateComponents(year: 2026, month: m, day: d, hour: h, minute: min))!
    }

    func event(
        _ kind: UsageEventKind, at: Date, itemID: UUID? = nil, itemKind: ItemKind? = nil,
        origin: PasteOrigin? = nil
    ) -> UsageEvent {
        UsageEvent(
            id: UUID(), kind: kind, itemID: itemID, itemKind: itemKind, appBundleID: nil,
            at: at, origin: origin, suggestionRank: nil, suggestedTop3: [])
    }

    @Test func countsPanelOpensWithinDay() throws {
        let log = UsageLog(db: try AsaDatabase.inMemory())
        try log.record(event(.panelOpen, at: Self.date(12, 6, 9, 0)))
        try log.record(event(.panelOpen, at: Self.date(12, 6, 23, 59)))
        try log.record(event(.panelOpen, at: Self.date(12, 7, 0, 0)))
        let n = try log.count(
            kind: .panelOpen, origin: nil, itemKind: nil,
            from: Self.date(12, 6, 0, 0), to: Self.date(12, 7, 0, 0))
        #expect(n == 2)
    }

    @Test func countsPastesByOrigin() throws {
        let log = UsageLog(db: try AsaDatabase.inMemory())
        let t = Self.date(12, 6, 10, 0)
        try log.record(event(.paste, at: t, origin: .shelf))
        try log.record(event(.paste, at: t, origin: .shelf))
        try log.record(event(.paste, at: t, origin: .history))
        let from = Self.date(12, 6, 0, 0), to = Self.date(12, 7, 0, 0)
        #expect(try log.count(kind: .paste, origin: .shelf, itemKind: nil, from: from, to: to) == 2)
        #expect(try log.count(kind: .paste, origin: nil, itemKind: nil, from: from, to: to) == 3)
    }

    @Test func countsImagePastesFromAnyTab() throws {
        let log = UsageLog(db: try AsaDatabase.inMemory())
        let t = Self.date(12, 6, 10, 0)
        try log.record(event(.paste, at: t, itemKind: .image, origin: .shelf))
        try log.record(event(.paste, at: t, itemKind: .image, origin: .history))
        try log.record(event(.paste, at: t, itemKind: .text, origin: .history))
        let n = try log.count(
            kind: .paste, origin: nil, itemKind: .image,
            from: Self.date(12, 6, 0, 0), to: Self.date(12, 7, 0, 0))
        #expect(n == 2)
    }

    @Test func eventsSurviveItemDeletion() throws {
        let db = try AsaDatabase.inMemory()
        let store = ItemStore(db: db)
        let log = UsageLog(db: db)
        let item = try store.upsert(
            ItemDraft(
                kind: .text, plainText: "a", contentHash: "h", payloadPath: "blobs/x.plist",
                thumbPath: nil, byteSize: 1, sourceAppBundleID: nil),
            at: Self.date(12, 6, 9, 0)).item
        try log.record(event(.copy, at: Self.date(12, 6, 9, 0), itemID: item.id, itemKind: .text))
        _ = try store.delete(item.id)
        #expect(try log.events(itemID: item.id).count == 1)
    }

    @Test func repeatedCopiesAreEachRecorded() throws {
        let log = UsageLog(db: try AsaDatabase.inMemory())
        let id = UUID()
        let t1 = Self.date(12, 6, 9, 0), t2 = Self.date(12, 6, 10, 0), t3 = Self.date(12, 6, 11, 0)
        try log.record(event(.copy, at: t2, itemID: id))
        try log.record(event(.copy, at: t3, itemID: id))
        try log.record(event(.copy, at: t1, itemID: id))
        #expect(try log.events(itemID: id).map(\.at) == [t1, t2, t3])
    }
}
