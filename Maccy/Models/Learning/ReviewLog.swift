import Foundation
import SwiftData

public typealias ReviewLog = LearningSchemaV1.ReviewLog

extension ReviewLog {
  public var resolvedRating: FSRSRating {
    FSRSRating(rawValue: rating) ?? .good
  }

  public var resolvedReviewMode: ReviewMode {
    ReviewMode(rawValue: reviewMode) ?? .contextRecall
  }
}
