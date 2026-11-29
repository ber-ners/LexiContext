import Foundation
import SwiftData

public typealias StudySession = LearningSchemaV1.StudySession

extension StudySession {
  public var resolvedKind: StudySessionKind {
    StudySessionKind.parse(kind)
  }

  public func toAnalyticsRecord() -> StudySessionAnalyticsRecord {
    StudySessionAnalyticsRecord(
      id: id,
      date: startedAt,
      durationSeconds: durationSeconds,
      kind: kind,
      startedAt: startedAt,
      sourceSection: sourceSection,
      sourceAppName: sourceAppName
    )
  }
}
