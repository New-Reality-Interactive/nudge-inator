import Foundation
import SwiftData
import Testing
@testable import NudgeInator

/// 1.7.0 opens 1.6.0's sharing store (schema version 1) under schema version 2, which adds when this
/// person first sent a reminder to each connection (#477). Each test writes a file with version 1's
/// schema, spelling values as 1.6.0 did, then opens it as a relaunch would.
@MainActor
struct SharingStoreVersion1MigrationTests {
    let storeFile = TemporaryStoreFile()
    let maya = UUID()
    let sam = UUID()
    let jordan = UUID()
    let day = NewYork.local(2026, 10, 15, 8)

    /// Maya and Sam connected, Jordan Invited; two reminders went to Maya, one to Sam later.
    func writeVersion1Store() throws {
        let schema = Schema(versionedSchema: SharingSchemaV1.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeFile.url, cloudKitDatabase: .none))
        let context = container.mainContext
        for (position, (id, name, state)) in [(maya, "Maya Torres", "connected"), (sam, "Sam Okafor", "connected"), (jordan, "Jordan Lee", "invited")].enumerated() {
            let record = SharingSchemaV1.ConnectionRecord(id: id, position: position)
            record.name = name
            record.state = state
            record.myDeliveryMode = "startRightAway"
            record.theirDeliveryMode = "startRightAway"
            context.insert(record)
        }
        for (position, (connectionID, minutes)) in [(maya, 5.0), (sam, 30.0), (maya, 1.0)].enumerated() {
            let copy = SharingSchemaV1.SentCopyRecord(position: position, connectionID: connectionID, reminderID: UUID())
            copy.createdAt = day.addingTimeInterval(minutes * 60)
            copy.receipt = "notDelivered"
            context.insert(copy)
        }
        try context.save()
    }

    @Test func eachConnectionSentToGetsItsEarliestSendAndTheRestNone() throws {
        try writeVersion1Store()

        let loaded = try SharingStore(location: .file(storeFile.url)).load()

        #expect(loaded.connections.map(\.name) == ["Maya Torres", "Sam Okafor", "Jordan Lee"])
        #expect(loaded.connections.map(\.firstSentAt) == [day.addingTimeInterval(60), day.addingTimeInterval(30 * 60), nil])
        #expect(loaded.sentCopies.count == 3)
    }

    /// A free person keeps the Free connection they already sent to.
    @Test func theFirstConnectionSentToBeforeTheUpdateIsTheFreeConnection() throws {
        try writeVersion1Store()
        var loaded = try SharingStore(location: .file(storeFile.url)).load()
        loaded.connections.removeAll { $0.id == jordan }

        #expect(loaded.freeConnectionID == maya)
    }

    /// Filled in once: what a later open finds is what was saved.
    @Test func aLaterOpenKeepsWhatWasFilledIn() throws {
        try writeVersion1Store()
        let store = try SharingStore(location: .file(storeFile.url))
        var data = try store.load()
        data.sentCopies.removeAll()
        try store.save(data)

        let reopened = try SharingStore(location: .file(storeFile.url)).load()

        #expect(reopened.connections.map(\.firstSentAt) == [day.addingTimeInterval(60), day.addingTimeInterval(30 * 60), nil])
    }
}
