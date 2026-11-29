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
    name: "大学英语四级 (CET-4)",
    shortBadge: "CET-4",
    description: "来自 ECDICT 四级标签，提供可用的音标、词性与释义",
    resourceName: "cet4",
    resourceExtension: "csv",
    approximateWordCount: 3_849,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let cet6 = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000006")!,
    slug: "cet6",
    tag: "CET6",
    name: "大学英语六级 (CET-6)",
    shortBadge: "CET-6",
    description: "来自 ECDICT 六级标签，提供可用的音标、词性与释义",
    resourceName: "cet6",
    resourceExtension: "csv",
    approximateWordCount: 5_407,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let ky = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000008")!,
    slug: "ky",
    tag: "KY",
    name: "考研英语核心 (考研)",
    shortBadge: "考研",
    description: "来自 ECDICT 考研标签，提供可用的音标、词性与释义",
    resourceName: "ky",
    resourceExtension: "csv",
    approximateWordCount: 4_801,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let ielts = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000007")!,
    slug: "ielts",
    tag: "IELTS",
    name: "雅思核心词库 (IELTS)",
    shortBadge: "IELTS",
    description: "来自 ECDICT 雅思标签，提供可用的音标、词性与释义",
    resourceName: "ielts",
    resourceExtension: "csv",
    approximateWordCount: 5_040,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let toefl = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000009")!,
    slug: "toefl",
    tag: "TOEFL",
    name: "托福核心词库 (TOEFL)",
    shortBadge: "TOEFL",
    description: "来自 ECDICT 托福标签，提供可用的音标、词性与释义",
    resourceName: "toefl",
    resourceExtension: "csv",
    approximateWordCount: 6_974,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let gre = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000A")!,
    slug: "gre",
    tag: "GRE",
    name: "GRE 核心词库 (GRE)",
    shortBadge: "GRE",
    description: "来自 ECDICT GRE 标签，提供可用的音标、词性与释义",
    resourceName: "gre",
    resourceExtension: "csv",
    approximateWordCount: 7_504,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let oxford3000 = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000B")!,
    slug: "oxford3000",
    tag: "Oxford3000",
    name: "牛津 3000 核心 (Oxford 3000)",
    shortBadge: "Oxford 3000",
    description: "来自 ECDICT 牛津 3000 核心标注，提供可用的音标、词性与释义",
    resourceName: "oxford3000",
    resourceExtension: "csv",
    approximateWordCount: 3_461,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let gk = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000003")!,
    slug: "gk",
    tag: "GK",
    name: "高考英语核心 (高考)",
    shortBadge: "高考",
    description: "来自 ECDICT 高考标签，提供可用的音标、词性与释义",
    resourceName: "gk",
    resourceExtension: "csv",
    approximateWordCount: 3_677,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let zk = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-000000000002")!,
    slug: "zk",
    tag: "ZK",
    name: "中考英语核心 (中考)",
    shortBadge: "中考",
    description: "来自 ECDICT 中考标签，提供可用的音标、词性与释义",
    resourceName: "zk",
    resourceExtension: "csv",
    approximateWordCount: 1_603,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let collins = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000C")!,
    slug: "collins",
    tag: "COLLINS",
    name: "柯林斯高频词 3–5 星 (Collins)",
    shortBadge: "Collins",
    description: "来自 ECDICT 柯林斯 3–5 星高频分级，覆盖日常外刊与英文技术文档核心词",
    resourceName: "collins",
    resourceExtension: "csv",
    approximateWordCount: 3_057,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let freq10k = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000D")!,
    slug: "freq10k",
    tag: "FREQ10K",
    name: "BNC / COCA 高频核心 (Top 10000)",
    shortBadge: "Top 10000",
    description: "来自 ECDICT BNC 与当代语料库高频前 10,000 词，降低日常阅读未匹配率",
    resourceName: "freq10k",
    resourceExtension: "csv",
    approximateWordCount: 10_000,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let medical = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000E")!,
    slug: "medical",
    tag: "MEDICAL",
    name: "医学英语核心词库 (医学英语)",
    shortBadge: "医学英语",
    description: "来自 ECDICT 医学领域标注，覆盖基础医学、临床与常见医学核心词汇",
    resourceName: "medical",
    resourceExtension: "csv",
    approximateWordCount: 6_000,
    licenseNote: "MIT (skywind3000/ECDICT)"
  )

  public static let cs = BuiltinLexiconInfo(
    id: UUID(uuidString: "11111111-1111-4111-8111-00000000000F")!,
    slug: "cs",
    tag: "CS",
    name: "计算机与编程英语 (计算机英语)",
    shortBadge: "计算机英语",
    description: "来自 ECDICT 计算机领域标注，覆盖系统架构、技术文档与工程核心术语",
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
