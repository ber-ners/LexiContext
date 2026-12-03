# Changelog / 更新日志

All notable changes to RiC are documented here. Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow semantic versioning.

RiC 的所有重要变更都记录于此。格式参考 [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)，版本号遵循语义化版本规范。

## [Unreleased]

### Added

- Standard macOS `⌘,` shortcut to open the main window directly on the Settings section (or switch to Settings when already open), wired through a hidden main-menu item plus a local key monitor for the `LSUIElement` menu-bar app.
  新增标准 macOS `⌘,` 快捷键，可直接打开主窗口的「偏好设置」页（已打开时切换到该页）；通过隐藏主菜单项与本地按键监听兼容纯菜单栏应用。
- `AGENTS.md` documenting RiC's non-negotiable identity / storage / SwiftData schema / Xcode-project-membership boundaries and the required verification commands for AI coding agents.
  新增 `AGENTS.md`，记录 RiC 的标识、存储、SwiftData schema、工程文件成员关系等不可逾越的边界及必跑验证命令。

### Changed

- Unified every GitHub repository link on the canonical `ber-ners/LexiContext` slug (in-app update API, both READMEs, launch posts, and the release-payload test fixture).
  统一所有 GitHub 仓库链接为规范名称 `ber-ners/LexiContext`（应用内更新 API、两份 README、发布文案与测试夹具）。
- `PRIVACY.md` and `SECURITY.md` now document the user-triggered update check and installer/checksum download against `api.github.com` and GitHub Releases over HTTPS, move version references to v0.2.2, and reiterate that RiC performs no automatic update check on launch and sends no telemetry.
  `PRIVACY.md` 与 `SECURITY.md` 补充用户主动触发的更新检查及安装包/校验清单下载（HTTPS 访问 `api.github.com` 与 GitHub Releases），版本引用更新为 v0.2.2，并再次明确 RiC 不在启动时自动检查更新、也不发送遥测。
- `LexiconStore` now stamps SQLite `PRAGMA user_version` (starting at 1) and migrates legacy unversioned databases idempotently without rewriting existing rows.
  `LexiconStore` 写入 SQLite `PRAGMA user_version`（从 1 开始），幂等迁移历史未版本化数据库且不改写既有数据。

## [v0.2.2] — 2026-12-03

### Added

- Bilingual community launch drafts in `docs/LAUNCH_POSTS.md`.
  新增双语社区发布草稿 `docs/LAUNCH_POSTS.md`。
- Automated [release workflow](.github/workflows/release.yml): `v*` tag / `workflow_dispatch` on `macos-26`, tag ↔ `MARKETING_VERSION` validation, SwiftPM and Xcode unit tests, optional stable signing certificate import (ad-hoc fallback with a `::warning::`), `RiC-${TAG}.zip`, `RiC-${TAG}.dmg`, `SHA256SUMS.txt`, and automatic GitHub Release publication.
  自动发布工作流：`v*` tag / `workflow_dispatch` 在 `macos-26` 上运行，校验 tag 与 `MARKETING_VERSION`，运行 SwiftPM 与 Xcode 单元测试，可选导入稳定签名证书（未配置时以 `::warning::` 回退 ad-hoc），产出 `RiC-${TAG}.zip`、`RiC-${TAG}.dmg`、`SHA256SUMS.txt` 并自动发布 GitHub Release。
- [PRIVACY.md](PRIVACY.md), [SECURITY.md](SECURITY.md), [CONTRIBUTING.md](CONTRIBUTING.md): bilingual data-flow inventory, vulnerability reporting and security boundary, local build/test and `LearningCore` ↔ `project.pbxproj` synchronization rules.
  新增双语隐私说明、漏洞报告与安全边界、本地构建/测试及 `LearningCore` ↔ `project.pbxproj` 同步规范。
- Download verification instructions in both READMEs (`shasum -a 256 -c SHA256SUMS.txt`) and a short note about signature continuity for macOS Accessibility permission.
  两份 README 增加下载校验说明和签名连续性对辅助功能权限影响的提示。

### Fixed

- `release.yml` could not be dispatched because `runner.temp` was used in job-level `env`; the staging directory is now defined at step level.
  修复 `release.yml` 因在 job 级 `env` 使用 `runner.temp` 而无法被 `workflow_dispatch` 解析的问题，暂存目录改为 step 级定义。
- `Defaults.Serializable` conformances were inferred as MainActor-isolated under Swift 6.2's `InferIsolatedConformances`, so enum-valued `Defaults.Key` defaults failed to compile on the `macos-26` runner; the conformances are now explicitly `nonisolated`.
  修复 Swift 6.2 的 `InferIsolatedConformances` 将 `Defaults.Serializable` 一致性推断为 MainActor 隔离，导致 `macos-26` runner 上枚举型 `Defaults.Key` 默认值编译失败的问题；相关一致性现显式标注 `nonisolated`。
- The source-app insight test hardcoded the Chinese “未知应用” label and failed under the English-language CI runner, triggering `retryOnFailure` on stateful tests; the assertion is now locale-independent.
  来源应用统计测试硬编码中文“未知应用”标签，在英文 CI runner 上失败并触发有状态用例重试；断言现与语言无关。

### Removed

- Removed the two in-repo 1080p60 promo MP4s (~68 MB total). The repository now keeps lightweight screenshots only; full demo videos are hosted on GitHub Releases / the project site.
  移除仓库内两段 1080p60 宣传 MP4（合计约 68 MB）。仓库仅保留轻量截图，完整演示视频改由 GitHub Releases / 项目官网托管。

## [v0.2.1] — 2026-12-03

### Changed

- Rebranded the app to **RiC (Recall in Context)** with a refreshed app icon and updated English/Chinese READMEs.
  品牌更名为 **RiC（Recall in Context）**，更新应用图标与中英文 README。
- Refreshed the project site with updated copy, statistics charts, and scroll animations, with automatic GitHub Pages deployment.
  更新项目官网文案、统计图表与滚动动效，并配置 GitHub Pages 自动部署。
- Fixed the pnpm version configuration in the GitHub Pages workflow.
  修复 GitHub Pages 工作流的 pnpm 版本配置。

## [v0.2.0] — 2026-12-03

### Added

- Expanded FSRS and core test coverage, including cross-timezone/daylight-saving and concurrency edge cases.
  扩充 FSRS 与核心测试覆盖，包含跨时区/夏令时及并发边界场景。

### Changed

- **Performance:** early clipboard preflight before Accessibility probes, batched SQLite lexicon lookups, paged review/wordbook queries, domain-scoped analytics/workbench invalidation, deferred menu bar popover initialization, and large-text clipboard truncation.
  **性能：** 剪贴板大文本前置截断、Accessibility 探测前无上下文预过滤、SQLite 批量词库匹配、复习队列与每日词书分页查询、工作台与统计按域失效刷新、菜单栏弹窗延迟初始化。
- **Data consistency:** explicit SwiftData commit boundaries for batch phrase extraction/rematching, coordinated SQLite/SwiftData lexicon updates with startup reconciliation, and unified AI enrichment request ownership with cancellation-aware backoff.
  **数据一致性：** 短语拆词与重匹配使用显式 SwiftData 提交边界，词库管理增加 SQLite/SwiftData 双存储协调与启动对账，AI 释义补充统一请求归属与可取消退避重试。
- **UI:** updated app icon, modularized settings pages, and refreshed landing page.
  **界面：** 更新应用图标、拆分模块化设置页面、改版落地页。

## [v0.1.0] — 2026-11-29

### Added

- First RiC/LexiContext release: local-first vocabulary capture from selection or clipboard, offline ECDICT-based lexicon matching, FSRS spaced repetition with original-sentence review, daily wordbook, and learning statistics.
  首个 RiC/LexiContext 版本：从划词或剪贴板本地收录生词、离线 ECDICT 词库匹配、FSRS 间隔重复与原句复习、每日词书及学习统计。
- Bundled 13 ECDICT-based lexicons plus CSV/TSV/JSON/plain-text import, per-app and regex capture filters, and three workbench themes.
  内置 13 套 ECDICT 词库，支持 CSV/TSV/JSON/纯文本导入、应用与正则过滤规则及三套工作台主题。
- Ships alongside the unmodified upstream Maccy 2.8.0 clipboard-history app.
  同时附带未修改的上游 Maccy 2.8.0 剪贴板历史应用。
