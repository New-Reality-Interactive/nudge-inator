import Foundation
import SwiftData

/// 1.7.0's sharing store: schema version 2, which adds when this person first sent a reminder to
/// each connection (#477). Its records are the current top-level ones in `SharingRecords.swift`;
/// version 1's are nested in `SharingSchemaV1`.
enum SharingSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [ConnectionRecord.self, SentReminderRecord.self, SentCopyRecord.self, SentCopyOccurrenceRecord.self,
         ReceivedSyncRecord.self, SyncEngineStateRecord.self, OutboxRecord.self, SharingAccountRecord.self, SyncCacheRecord.self,
         ShareActivityRecord.self]
    }
}

/// Opens a sharing store saved under an older schema. Every stage is lightweight: each adds optional
/// properties. When a connection was first sent to is set by `SharingStore.backfillFirstSends`.
enum SharingMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SharingSchemaV1.self, SharingSchemaV2.self] }

    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: SharingSchemaV1.self, toVersion: SharingSchemaV2.self)]
    }
}
