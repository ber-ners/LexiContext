# Contributing to RiC / 参与 RiC 开发

Thanks for helping improve RiC. This document covers local setup, the required tests, the file-membership rule for `LearningCore`, and the PR workflow.

感谢你参与改进 RiC。本文说明本地环境、必跑测试、`LearningCore` 文件登记规范，以及 PR 流程。

## Local requirements / 本地环境要求

- **macOS 14 (Sonoma) or later**, with **Xcode and the macOS 26 SDK or newer**.
  **macOS 14（Sonoma）或更新版本**，并安装 **Xcode 与 macOS 26 或更新的 SDK**。
- **Swift 6** toolchain (`swift --version`). The core package is defined in [Package.swift](Package.swift).
  **Swift 6** 工具链（`swift --version`）。核心包定义见 [Package.swift](Package.swift)。
- For Debug builds, set your own Apple Development **Team** (`DEVELOPMENT_TEAM`) on the root project's `Maccy` target, and keep it consistent across rebuilds to avoid repeated Keychain authorization prompts.
  Debug 构建请在根工程 `Maccy` target 的 **Signing & Capabilities** 中设置自己的 Apple Development **Team**（`DEVELOPMENT_TEAM`），并在后续构建中保持一致，避免反复弹出钥匙串授权。

Open `Maccy.xcodeproj`, select the **Maccy** scheme and **My Mac**, then press `⌘R` to run RiC. The `OriginalMaccy/Maccy.xcodeproj` project builds the separate upstream Maccy app and is out of scope for RiC feature work.

打开 `Maccy.xcodeproj`，选择 **Maccy** scheme 与 **My Mac**，按 `⌘R` 运行 RiC。`OriginalMaccy/Maccy.xcodeproj` 构建的是独立的上游 Maccy，不属于 RiC 功能改动范围。

## Tests / 测试

Run from the repository root. Both suites must pass before a PR is ready, and the Release workflow runs the same commands.

在仓库根目录运行。PR 提交前两套测试都必须通过；Release 工作流也会执行相同命令。

```sh
# SwiftPM core tests (swift-testing)
swift test

# Xcode unit tests
xcodebuild -project Maccy.xcodeproj -scheme Maccy -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath .build/xcode-derived \
  -only-testing:MaccyTests CODE_SIGNING_ALLOWED=NO test

# Menu bar UI tests — requires an active macOS desktop session
xcodebuild -project Maccy.xcodeproj -scheme Maccy -destination 'platform=macOS' \
  -only-testing:MaccyUITests -parallel-testing-enabled NO test
```

CI also verifies that every `Maccy/LearningCore/**/*.swift` file is registered in `Maccy.xcodeproj/project.pbxproj`; see the rule below.

CI 还会校验每个 `Maccy/LearningCore/**/*.swift` 文件都已登记到 `Maccy.xcodeproj/project.pbxproj`，见下方规范。

## LearningCore ↔ project.pbxproj synchronization / 文件登记规范

`LearningCore` is compiled both by SwiftPM (`swift test`) and by the Xcode app target. When you **add, rename, or remove** a Swift file under `Maccy/LearningCore/`:

`LearningCore` 同时由 SwiftPM（`swift test`）和 Xcode app target 编译。当你在 `Maccy/LearningCore/` 下**新增、重命名或删除** Swift 文件时：

1. Update the corresponding groups/file references and the `Maccy` target's **Sources** build phase in `Maccy.xcodeproj/project.pbxproj`.
   更新 `Maccy.xcodeproj/project.pbxproj` 中对应的 group/file reference，以及 `Maccy` target 的 **Sources** 构建阶段。
2. Keep the file name (basename) identical in both places — CI checks that every Swift file's basename appears in `project.pbxproj` and fails if one is missing.
   两处必须使用完全相同的文件名（basename）—— CI 会检查每个 Swift 文件的 basename 是否出现在 `project.pbxproj` 中，缺失即失败。
3. Make sure the type is `sourcecode.swift` and that the file is a member of the app target, not only of a test target.
   确认文件类型为 `sourcecode.swift`，且归属于 app target（而非仅测试 target）。

A file that is present on disk but missing from the Xcode project will compile in `swift test` and then fail at runtime in the app; this is the most common integration mistake.

磁盘上存在但未登记进 Xcode 工程的文件能在 `swift test` 中编译通过，却会在应用运行时失效——这是最常见的集成错误。

## Pull requests / PR 流程

1. Create a focused branch from `master`; keep each PR to one concern.
   从 `master` 创建聚焦的分支；每个 PR 只处理一件事。
2. Add or update tests for behavior changes, and run the commands above locally.
   行为变更请补充或更新测试，并在本地运行上述命令。
3. Do not commit secrets, API keys, signing certificates, generated build output, or large media. Promotional videos and large assets belong on GitHub Releases / the project site, not in the repository; keep demo images small.
   请勿提交密钥、API key、签名证书、构建产物或大体积媒体文件。宣传视频与大资源请托管在 GitHub Releases / 项目官网，而非仓库中；演示图片应尽量精简。
4. If you change data handling, permissions, or network behavior, update [PRIVACY.md](PRIVACY.md) and [SECURITY.md](SECURITY.md) in the same PR.
   若改动涉及数据处理、权限或网络行为，请在同一个 PR 中更新 [PRIVACY.md](PRIVACY.md) 与 [SECURITY.md](SECURITY.md)。
5. If you change user-visible behavior or fixed a bug, add an entry under `Unreleased` in [CHANGELOG.md](CHANGELOG.md).
   若改动影响用户可见行为或修复了 bug，请在 [CHANGELOG.md](CHANGELOG.md) 的 `Unreleased` 下添加条目。
6. Describe the change, the tests you ran, and any follow-up in the PR body. Security issues should follow [SECURITY.md](SECURITY.md) instead of a public PR.
   在 PR 描述中说明改动、已运行的测试与后续事项。安全问题请按 [SECURITY.md](SECURITY.md) 处理，不要提交公开 PR。

## Releases / 发布

Releases are automated: pushing a `v*` tag (or using the `workflow_dispatch` input) triggers `.github/workflows/release.yml`, which checks that the tag equals `MARKETING_VERSION`, runs the tests, builds and signs the app, and uploads `.zip`, `.dmg`, and `SHA256SUMS.txt`. To cut a release, bump `MARKETING_VERSION` in `Maccy.xcodeproj/project.pbxproj`, merge it, then push a matching tag.

发布是自动化的：推送 `v*` tag（或使用 `workflow_dispatch` 输入）会触发 `.github/workflows/release.yml`，校验 tag 与 `MARKETING_VERSION` 一致、运行测试、构建并签名应用，然后上传 `.zip`、`.dmg` 与 `SHA256SUMS.txt`。发布时先在 `Maccy.xcodeproj/project.pbxproj` 中提升 `MARKETING_VERSION`，合并后再推送对应 tag。
