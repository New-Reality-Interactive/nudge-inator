import Foundation
import SwiftData

/// 1.4.0's sharing store, frozen: schema version 1, which 1.4.0 to 1.6.0 all saved. The migration
/// plan reads a store saved by them with it, so these records must never change. A change to the
/// store is a new schema version beside this one, with a stage in `SharingMigrationPlan`.
enum SharingSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ConnectionRecord.self, SentReminderRecord.self, SentCopyRecord.self, SentCopyOccurrenceRecord.self,
         ReceivedSyncRecord.self, SyncEngineStateRecord.self, OutboxRecord.self, SharingAccountRecord.self, SyncCacheRecord.self,
         ShareActivityRecord.self]
    }

    /// A connection as SwiftData saves it in the sharing store.
    @Model
    final class ConnectionRecord {
        @Attribute(.unique) var id: UUID
        /// Its place in the list, which a fetch doesn't keep.
        var position: Int
        var name: String
        /// `SharingConnection.State` as the store spells it.
        var state: String
        /// This person's own choices (`SharingConnection.mine`). A delivery mode is
        /// `DeliveryMode` as the store spells it.
        var mySharesStatus: Bool
        var myDeliveryMode: String
        /// The other person's choices (`SharingConnection.theirs`).
        var theirSharesStatus: Bool
        var theirDeliveryMode: String
        /// `SharingConnection.theirLastSynced`.
        var theirLastSynced: Date?
        var address: String?
        var invitedAt: Date?
        var connectedAt: Date?

        init(id: UUID, position: Int) {
            self.id = id
            self.position = position
            name = ""
            state = ""
            mySharesStatus = true
            myDeliveryMode = ""
            theirSharesStatus = true
            theirDeliveryMode = ""
        }
    }

    /// A sent reminder as SwiftData saves it: the content a reminder's record keeps, bar tags and
    /// origin (a sent reminder has neither), and the sender's revision count.
    @Model
    final class SentReminderRecord {
        @Attribute(.unique) var id: UUID
        var position: Int
        var title: String
        var notes: String
        var dueTime: Date
        /// The repeat, spelled as `ReminderRecord` spells it.
        var repeatRule: String?
        var repeatMissingDay: String?
        var repeatUntilTime: Date?
        var strength: String
        var paceKind: String
        var paceWait: Double?
        var breakThroughFocus: Bool
        var createdAt: Date
        /// How many times the sender has changed it.
        var revision: Int
        /// The sender's latest change, as `[ReceivedChange].storedData()` spells it; `nil` before any change.
        var changeNote: Data?

        init(id: UUID, position: Int) {
            self.id = id
            self.position = position
            title = ""
            notes = ""
            dueTime = .distantPast
            strength = ""
            paceKind = ""
            breakThroughFocus = true
            createdAt = .distantPast
            revision = 0
        }
    }

    /// A recipient's copy of a sent reminder as SwiftData saves it, with what its recipient's app last
    /// reported. The connection and reminder IDs together name it.
    @Model
    final class SentCopyRecord {
        var position: Int
        var connectionID: UUID
        var reminderID: UUID
        var createdAt: Date
        /// `SentCopy.Receipt` as the store spells it.
        var receipt: String
        /// Whether a status record has arrived. The rest of the status is `nil` or empty when not.
        var hasStatusRecord: Bool
        var notSharingThisOne: Bool
        /// `ReportedStatus` as the store spells it, for the status record's label.
        var statusLabel: String?
        @Relationship(deleteRule: .cascade, inverse: \SentCopyOccurrenceRecord.copy)
        var occurrences: [SentCopyOccurrenceRecord] = []

        init(position: Int, connectionID: UUID, reminderID: UUID) {
            self.position = position
            self.connectionID = connectionID
            self.reminderID = reminderID
            createdAt = .distantPast
            receipt = ""
            hasStatusRecord = false
            notSharingThisOne = false
        }
    }

    /// One occurrence in a sent copy's reported history.
    @Model
    final class SentCopyOccurrenceRecord {
        var copy: SentCopyRecord?
        /// Its place in the report, which a relationship doesn't keep.
        var position: Int
        var dueTime: Date
        var year: Int
        var month: Int
        var day: Int
        /// `ReportedStatus` as the store spells it.
        var label: String

        init(position: Int, dueTime: Date, year: Int, month: Int, day: Int, label: String) {
            self.position = position
            self.dueTime = dueTime
            self.year = year
            self.month = month
            self.day = day
            self.label = label
        }
    }

    /// What the sharing store keeps about one received reminder, beside the reminder in the reminder
    /// store (whose origin and history stay there). The reminder's ID names it.
    @Model
    final class ReceivedSyncRecord {
        var reminderID: UUID
        var position: Int
        var notSharingThisOne: Bool
        var recordSystemFields: Data?
        /// The copy's change note, as `[ReceivedChange].storedData()` spells it, and when it was taken;
        /// `nil` while nobody has changed the copy.
        var changeNote: Data?
        var changeNoteAt: Date?

        init(position: Int, reminderID: UUID) {
            self.position = position
            self.reminderID = reminderID
            notSharingThisOne = false
        }
    }

    /// `CKSyncEngine`'s saved state for one database, as bytes the store doesn't read.
    @Model
    final class SyncEngineStateRecord {
        var position: Int
        /// `SyncEngineState.Database` as the store spells it.
        var database: String
        var data: Data

        init(position: Int, database: String, data: Data) {
            self.position = position
            self.database = database
            self.data = data
        }
    }

    /// A change that hasn't gone to iCloud yet.
    @Model
    final class OutboxRecord {
        var id: UUID
        /// Its place in the queue, oldest first.
        var position: Int
        /// `OutboxChange.Kind` as the store spells it.
        var kind: String
        var connectionID: UUID
        var reminderID: UUID?
        /// The connection's name when the change joined the outbox (#397).
        var connectionName: String?

        init(id: UUID, position: Int, kind: String, connectionID: UUID, reminderID: UUID?, connectionName: String?) {
            self.id = id
            self.position = position
            self.kind = kind
            self.connectionID = connectionID
            self.reminderID = reminderID
            self.connectionName = connectionName
        }
    }

    /// Which Apple Account the store's data belongs to, and the note of what a change of account
    /// removed until the person has seen it (ticket 212). The store holds one, or none before either
    /// is known.
    @Model
    final class SharingAccountRecord {
        /// `AppleAccountID`'s raw value.
        var accountID: String?
        /// `AccountChangeNote` as JSON, or `nil` when there's no note to show.
        var changeNote: Data?

        init(accountID: String?, changeNote: Data?) {
            self.accountID = accountID
            self.changeNote = changeNote
        }
    }

    /// The sharing adapter's own cache (#216): bytes the store doesn't read. At most one.
    @Model
    final class SyncCacheRecord {
        var data: Data

        init(data: Data) {
            self.data = data
        }
    }

    /// One entry of the Share Activity record (#396). Its ID names it.
    @Model
    final class ShareActivityRecord {
        var id: UUID
        /// Its place in the record, oldest first.
        var position: Int
        var at: Date
        var connectionNames: [String]
        /// `ShareActivityEntry.Event` as the store spells it.
        var event: String
        /// For a change given up, `OutboxChange.Kind` as the store spells it.
        var changeKind: String?

        init(id: UUID, position: Int, at: Date, connectionNames: [String], event: String, changeKind: String?) {
            self.id = id
            self.position = position
            self.at = at
            self.connectionNames = connectionNames
            self.event = event
            self.changeKind = changeKind
        }
    }
}
