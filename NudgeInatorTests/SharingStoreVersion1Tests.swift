import Foundation
import NudgeEngine
import SwiftData
import Testing
@testable import NudgeInator

/// The sharing store stays at schema version 1, which 1.4.0 to 1.6.0 saved (#540): 1.7.0 opens a
/// 1.6.0 store as it is, and what it saves still opens under version 1 with no migration.
@MainActor
struct SharingStoreVersion1Tests {
    let storeFile = TemporaryStoreFile()
    let maya = UUID()
    let jordan = UUID()
    let vet = UUID()
    let day = NewYork.local(2026, 10, 15, 8)

    func version1Container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: SharingSchemaV1.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeFile.url, cloudKitDatabase: .none))
    }

    /// Maya connected and sent Call the vet; Jordan Invited. Spelled as 1.6.0 saved them.
    func write160Store() throws {
        let container = try version1Container()
        let context = container.mainContext
        for (position, (id, name, state)) in [(maya, "Maya Torres", "connected"), (jordan, "Jordan Lee", "invited")].enumerated() {
            let record = ConnectionRecord(id: id, position: position)
            record.name = name
            record.state = state
            record.myDeliveryMode = "startRightAway"
            record.theirDeliveryMode = "startRightAway"
            context.insert(record)
        }
        let sent = SentReminderRecord(id: vet, position: 0)
        sent.title = "Call the vet"
        sent.dueTime = day.addingTimeInterval(60 * 60)
        sent.strength = "firm"
        sent.paceKind = "escalating"
        sent.createdAt = day
        context.insert(sent)
        let copy = SentCopyRecord(position: 0, connectionID: maya, reminderID: vet)
        copy.createdAt = day
        copy.receipt = "notDelivered"
        context.insert(copy)
        try context.save()
    }

    @Test func a160StoreOpensWithItsConnectionsAndSentReminders() throws {
        try write160Store()

        let loaded = try SharingStore(location: .file(storeFile.url)).load()

        #expect(loaded.connections.map(\.name) == ["Maya Torres", "Jordan Lee"])
        #expect(loaded.connections.map(\.state) == [.connected, .invited])
        #expect(loaded.sentReminders.map(\.reminder.title) == ["Call the vet"])
        #expect(loaded.sentCopies.map(\.connectionID) == [maya])
    }

    /// Saved by this version, read back under version 1's schema with no migration plan.
    @Test func whatThisVersionSavesOpensUnderVersion1() throws {
        try write160Store()
        let store = try SharingStore(location: .file(storeFile.url))
        var data = try store.load()
        data.connections[0].name = "Maya T."
        try store.save(data)

        let container = try version1Container()
        let names = try container.mainContext.fetch(FetchDescriptor<ConnectionRecord>(sortBy: [SortDescriptor(\.position)])).map(\.name)
        #expect(names == ["Maya T.", "Jordan Lee"])
    }
}
