import AppKit
import CoreGraphics
import Defaults
import Foundation
import OSLog
import SwiftData

extension StudyTimeTracker {
  // MARK: - SwiftData Persistence & Legacy Migration

  func upsertCheckpointSlices(
    _ slices: [StudyDaySlice],
    kind: StudySessionKind,
    section: String?
  ) {
    guard !slices.isEmpty else { return }

    var didMutate = false
    for slice in slices where slice.durationSeconds > 0 {
      if let existingRowId = activePersistedRowIDs[slice.dayStart],
         let existingModel = fetchStudySession(byId: existingRowId) {
        existingModel.durationSeconds += slice.durationSeconds
        existingModel.endedAt = max(existingModel.endedAt, slice.endedAt)
        if let section {
          existingModel.sourceSection = section
        }
        updateCachedRecord(existingModel.toAnalyticsRecord())
        didMutate = true
      } else {
        let newModel = StudySession(
          startedAt: slice.startedAt,
          endedAt: slice.endedAt,
          durationSeconds: slice.durationSeconds,
          kind: kind.rawValue,
          sourceSection: section,
          sourceAppName: "LexiContext"
        )
        activePersistedRowIDs[slice.dayStart] = newModel.id
        context.insert(newModel)
        sessions.append(newModel.toAnalyticsRecord())
        didMutate = true
      }
    }

    if didMutate {
      saveStoreAndBumpVersion()
    }
  }

  func deductFromActivePersistedRows(seconds: Int) {
    var remaining = seconds
    guard remaining > 0, !activePersistedRowIDs.isEmpty else { return }

    var didMutate = false
    for dayStart in activePersistedRowIDs.keys.sorted(by: >) {
      guard remaining > 0,
            let rowId = activePersistedRowIDs[dayStart],
            let model = fetchStudySession(byId: rowId) else {
        continue
      }

      if model.durationSeconds > remaining {
        model.durationSeconds -= remaining
        model.endedAt = model.startedAt.addingTimeInterval(TimeInterval(model.durationSeconds))
        updateCachedRecord(model.toAnalyticsRecord())
        remaining = 0
        didMutate = true
      } else {
        remaining -= model.durationSeconds
        context.delete(model)
        sessions.removeAll { $0.id == rowId }
        activePersistedRowIDs.removeValue(forKey: dayStart)
        didMutate = true
      }
    }

    if didMutate {
      saveStoreAndBumpVersion()
    }
  }

  func persistSlices(
    _ slices: [StudyDaySlice],
    kind: StudySessionKind,
    section: String?,
    sourceApp: String?
  ) {
    let valid = slices.filter { $0.durationSeconds > 0 }
    guard !valid.isEmpty else { return }

    for slice in valid {
      let model = StudySession(
        startedAt: slice.startedAt,
        endedAt: slice.endedAt,
        durationSeconds: slice.durationSeconds,
        kind: kind.rawValue,
        sourceSection: section,
        sourceAppName: sourceApp
      )
      context.insert(model)
      sessions.append(model.toAnalyticsRecord())
    }
    saveStoreAndBumpVersion()
  }



  func fetchStudySession(byId id: UUID) -> StudySession? {
    let descriptor = FetchDescriptor<StudySession>(
      predicate: #Predicate { $0.id == id }
    )
    return (try? context.fetch(descriptor))?.first
  }

  func updateCachedRecord(_ record: StudySessionAnalyticsRecord) {
    if let idx = sessions.firstIndex(where: { $0.id == record.id }) {
      sessions[idx] = record
    } else {
      sessions.append(record)
    }
  }

  func saveStoreAndBumpVersion() {
    context.processPendingChanges()
    do {
      try context.save()
    } catch {
      studyTimeLogger.error("Failed to save StudySession: \(error.localizedDescription, privacy: .public)")
    }
    studyTimeVersion += 1
  }

  func reloadSessionsFromStore() {
    let descriptor = FetchDescriptor<StudySession>(
      sortBy: [SortDescriptor(\.startedAt, order: .forward)]
    )
    let fetched = (try? context.fetch(descriptor)) ?? []
    sessions = fetched.map { $0.toAnalyticsRecord() }
  }

  func migrateLegacyJSONIfNeeded() {
    #if DEBUG
    if AppDelegate.isTesting || Storage.isPreview {
      return
    }
    #endif

    let storage = Storage.shared
    guard storage.databaseRecoveryWarning == nil else { return }
    do {
      try Self.migrateLegacyStudySessions(at: legacyStorageURL, into: storage.container)
    } catch {
      studyTimeLogger.error("Failed to migrate legacy study sessions: \(error.localizedDescription, privacy: .public)")
    }
  }

  static func migrateLegacyStudySessions(at url: URL, into container: ModelContainer) throws {
    let fileManager = FileManager.default
    guard fileManager.fileExists(atPath: url.path) else { return }

    let data = try Data(contentsOf: url)
    let sessions = try JSONDecoder().decode([StudySessionAnalyticsRecord].self, from: data)
    let context = ModelContext(container)
    context.autosaveEnabled = false
    var existingIDs = Set(try context.fetch(FetchDescriptor<StudySession>()).map(\.id))

    for session in sessions where session.durationSeconds > 0 && existingIDs.insert(session.id).inserted {
      let start = session.startedAt ?? session.date
      context.insert(StudySession(
        id: session.id,
        startedAt: start,
        endedAt: start.addingTimeInterval(TimeInterval(session.durationSeconds)),
        durationSeconds: session.durationSeconds,
        kind: session.kind,
        sourceSection: session.sourceSection,
        sourceAppName: session.sourceAppName
      ))
    }

    if context.hasChanges {
      try context.save()
    }

    let directory = url.deletingLastPathComponent()
    var backupURL = directory.appending(path: "study_sessions.migrated.json")
    if fileManager.fileExists(atPath: backupURL.path) {
      backupURL = directory.appending(path: "study_sessions.migrated-\(UUID().uuidString).json")
    }
    try fileManager.moveItem(at: url, to: backupURL)
  }

  static func formatClock(seconds total: Int) -> String {
    let clamped = max(0, total)
    let hours = clamped / 3600
    let minutes = (clamped % 3600) / 60
    let seconds = clamped % 60
    if hours > 0 {
      return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
  }

  #if DEBUG
  func seedPreviewSessionsIfNeeded(now: Date = .now) {
    guard Storage.isPreview, sessions.isEmpty else { return }
    let cal = Calendar.current
    let offsets: [(Int, Int, StudySessionKind)] = [
      (0, 1080, .autoInApp),
      (1, 1500, .autoReading),
      (2, 900, .autoInApp),
      (4, 1800, .focusTimer),
      (6, 1200, .autoInApp)
    ]
    sessions = offsets.compactMap { offset, secs, kind in
      guard let d = cal.date(byAdding: .day, value: -offset, to: now) else { return nil }
      return StudySessionAnalyticsRecord(date: d, durationSeconds: secs, kind: kind.rawValue, startedAt: d)
    }
  }
  #endif
}
