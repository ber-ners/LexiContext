import SwiftData

/// LexiContext 学习业务库（Learning.sqlite）的 SwiftData 版本迁移计划。
///
/// 后续新增 V2 Schema 时的迁移写法示例：
/// ```swift
/// // 1. 轻量级迁移（仅新增可选属性、带默认值的属性或重命名属性）：
/// static let migrateV1toV2 = MigrationStage.lightweight(
///   fromVersion: LearningSchemaV1.self,
///   toVersion: LearningSchemaV2.self
/// )
///
/// // 2. 自定义迁移（需要数据清洗、拆分字段或回填唯一键）：
/// static let migrateV1toV2Custom = MigrationStage.custom(
///   fromVersion: LearningSchemaV1.self,
///   toVersion: LearningSchemaV2.self,
///   willMigrate: { context in
///     let items = try context.fetch(FetchDescriptor<LearningSchemaV1.Vocabulary>())
///     // 在结构变更前做去重或数据预处理
///     _ = items
///     try context.save()
///   },
///   didMigrate: { context in
///     let items = try context.fetch(FetchDescriptor<LearningSchemaV2.Vocabulary>())
///     // 在结构变更后填充新字段
///     _ = items
///     try context.save()
///   }
/// )
///
/// // 3. 将 LearningSchemaV2.self 加入 `schemas`，将迁移阶段加入 `stages`，
/// //    并把 typealias（Vocabulary 等）指向最新 Schema。
/// ```
public enum LearningMigrationPlan: SchemaMigrationPlan {
  public static var schemas: [any VersionedSchema.Type] {
    [LearningSchemaV1.self]
  }

  public static var stages: [MigrationStage] {
    []
  }
}
