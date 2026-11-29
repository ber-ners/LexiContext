import Foundation
import SwiftData

public typealias Capture = LearningSchemaV1.Capture

extension Capture {
  public var resolvedContextStatus: ContextStatus {
    get { ContextStatus(rawValue: contextStatus) ?? .unavailable }
    set { contextStatus = newValue.rawValue }
  }

  public var resolvedCaptureMode: CaptureMode {
    get { CaptureMode(rawValue: captureMode) ?? .passiveClipboard }
    set { captureMode = newValue.rawValue }
  }
}
