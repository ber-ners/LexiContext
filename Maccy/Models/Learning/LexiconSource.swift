import Foundation
import SwiftData

public typealias LexiconSource = LearningSchemaV1.LexiconSource

extension LexiconSource {
  public var resolvedFormat: LexiconFormat {
    get { LexiconFormat(rawValue: format) ?? .customCSV }
    set { format = newValue.rawValue }
  }
}
