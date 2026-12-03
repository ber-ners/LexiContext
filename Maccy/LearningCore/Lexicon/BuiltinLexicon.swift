import Foundation

nonisolated public struct BuiltinLexiconInfo: Sendable, Identifiable, Equatable, Hashable {
  public let id: UUID
  public let slug: String
  public let tag: String
  public let name: String
  public let shortBadge: String
  public let description: String
  public let resourceName: String
  public let resourceExtension: String
  public let approximateWordCount: Int
  public let licenseNote: String

  public init(
    id: UUID,
    slug: String,
    tag: String,
    name: String,
    shortBadge: String,
    description: String,
    resourceName: String,
    resourceExtension: String,
    approximateWordCount: Int,
    licenseNote: String
  ) {
    self.id = id
    self.slug = slug
    self.tag = tag
    self.name = name
    self.shortBadge = shortBadge
    self.description = description
    self.resourceName = resourceName
    self.resourceExtension = resourceExtension
    self.approximateWordCount = approximateWordCount
    self.licenseNote = licenseNote
  }
}

nonisolated public enum BuiltinLexiconCatalog {
  public static let cet4 = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000004")!,
    slug: "cet4",
    tag: "CET4",
    name: NSLocalizedString("CET-4 (College English Test Band 4)", comment: ""),
    shortBadge: "CET-4",
    description: NSLocalizedString("From the ECDICT CET-4 tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "cet4",
    resourceExtension: "csv",
    approximateWordCount: 3_849,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let cet6 = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000006")!,
    slug: "cet6",
    tag: "CET6",
    name: NSLocalizedString("CET-6 (College English Test Band 6)", comment: ""),
    shortBadge: "CET-6",
    description: NSLocalizedString("From the ECDICT CET-6 tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "cet6",
    resourceExtension: "csv",
    approximateWordCount: 5_407,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let ky = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000008")!,
    slug: "ky",
    tag: "KY",
    name: NSLocalizedString("Postgraduate Exam English Core (Kaoyan)", comment: ""),
    shortBadge: NSLocalizedString("Postgraduate Exam", comment: ""),
    description: NSLocalizedString("From the ECDICT postgraduate exam tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "ky",
    resourceExtension: "csv",
    approximateWordCount: 4_801,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let ielts = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000007")!,
    slug: "ielts",
    tag: "IELTS",
    name: NSLocalizedString("IELTS Core Vocabulary (IELTS)", comment: ""),
    shortBadge: "IELTS",
    description: NSLocalizedString("From the ECDICT IELTS tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "ielts",
    resourceExtension: "csv",
    approximateWordCount: 5_040,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let toefl = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000009")!,
    slug: "toefl",
    tag: "TOEFL",
    name: NSLocalizedString("TOEFL Core Vocabulary (TOEFL)", comment: ""),
    shortBadge: "TOEFL",
    description: NSLocalizedString("From the ECDICT TOEFL tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "toefl",
    resourceExtension: "csv",
    approximateWordCount: 6_974,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let gre = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000A")!,
    slug: "gre",
    tag: "GRE",
    name: NSLocalizedString("GRE Core Vocabulary (GRE)", comment: ""),
    shortBadge: "GRE",
    description: NSLocalizedString("From the ECDICT GRE tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "gre",
    resourceExtension: "csv",
    approximateWordCount: 7_504,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let oxford3000 = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000B")!,
    slug: "oxford3000",
    tag: "Oxford3000",
    name: NSLocalizedString("Oxford 3000 Core (Oxford 3000)", comment: ""),
    shortBadge: "Oxford 3000",
    description: NSLocalizedString("From the ECDICT Oxford 3000 core tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "oxford3000",
    resourceExtension: "csv",
    approximateWordCount: 3_461,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let gk = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000003")!,
    slug: "gk",
    tag: "GK",
    name: NSLocalizedString("Gaokao English Core (Gaokao)", comment: ""),
    shortBadge: NSLocalizedString("Gaokao", comment: ""),
    description: NSLocalizedString("From the ECDICT Gaokao tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "gk",
    resourceExtension: "csv",
    approximateWordCount: 3_677,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let zk = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000002")!,
    slug: "zk",
    tag: "ZK",
    name: NSLocalizedString("Zhongkao English Core (Zhongkao)", comment: ""),
    shortBadge: NSLocalizedString("Zhongkao", comment: ""),
    description: NSLocalizedString("From the ECDICT Zhongkao tag, with phonetics, parts of speech and definitions", comment: ""),
    resourceName: "zk",
    resourceExtension: "csv",
    approximateWordCount: 1_603,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let collins = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000C")!,
    slug: "collins",
    tag: "COLLINS",
    name: NSLocalizedString("Collins High-Frequency Words 3–5 Stars (Collins)", comment: ""),
    shortBadge: "Collins",
    description: NSLocalizedString("From ECDICT Collins 3–5 star frequency tiers, covering everyday periodicals and English technical documentation", comment: ""),
    resourceName: "collins",
    resourceExtension: "csv",
    approximateWordCount: 3_057,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let freq10k = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000D")!,
    slug: "freq10k",
    tag: "FREQ10K",
    name: NSLocalizedString("BNC / COCA High-Frequency Core (Top 10,000)", comment: ""),
    shortBadge: "Top 10000",
    description: NSLocalizedString("From the ECDICT BNC and contemporary corpus top 10,000 words, reducing unmatched words in everyday reading", comment: ""),
    resourceName: "freq10k",
    resourceExtension: "csv",
    approximateWordCount: 10_000,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let medical = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000E")!,
    slug: "medical",
    tag: "MEDICAL",
    name: NSLocalizedString("Medical English Core (Medical English)", comment: ""),
    shortBadge: NSLocalizedString("Medical English", comment: ""),
    description: NSLocalizedString("From ECDICT medical-domain tags, covering basic medicine, clinical practice and common medical vocabulary", comment: ""),
    resourceName: "medical",
    resourceExtension: "csv",
    approximateWordCount: 6_000,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let cs = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000F")!,
    slug: "cs",
    tag: "CS",
    name: NSLocalizedString("Computer & Programming English (Computer English)", comment: ""),
    shortBadge: NSLocalizedString("Computer English", comment: ""),
    description: NSLocalizedString("From ECDICT computer-science tags, covering system architecture, technical documentation and core engineering terms", comment: ""),
    resourceName: "cs",
    resourceExtension: "csv",
    approximateWordCount: 4_358,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let all: [BuiltinLexiconInfo] = [
    cet4, cet6, ky, ielts, toefl, gre, oxford3000,
    collins, freq10k, medical, cs,
    gk, zk
  ]

  public static func info(for sourceId: UUID) -> BuiltinLexiconInfo? {
    all.first { $0.id == sourceId }
  }

  public static func bundleURL(for info: BuiltinLexiconInfo, in bundle: Bundle = .main) -> URL? {
    if let url = bundle.url(
      forResource: info.resourceName,
      withExtension: info.resourceExtension,
      subdirectory: "Lexicons"
    ) {
      return url
    }
    return bundle.url(forResource: info.resourceName, withExtension: info.resourceExtension)
  }
}
