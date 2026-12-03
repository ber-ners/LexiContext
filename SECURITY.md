# Security Policy / 安全政策

## Supported versions / 支持版本

| Version | Supported / 是否支持 |
| --- | --- |
| v0.2.x (including v0.2.2) | Yes / 是 |
| v0.1.x and earlier / 更早版本 | No — please upgrade / 否，请升级 |

## Reporting a vulnerability / 报告漏洞

Please **do not open a public issue** for a security vulnerability. Instead:

请勿通过公开 issue 报告安全漏洞。请改用以下方式：

1. Use GitHub's private **"Report a vulnerability"** button on the repository's **Security** tab (a private security advisory), or contact the maintainers through the contact channel listed on the project page.
   使用仓库 **Security** 标签页中的 **"Report a vulnerability"** 私有通道提交安全公告，或通过项目页面列出的维护者联系方式联系。
2. Include: affected version/commit, a description and impact, step-by-step reproduction, and a proof of concept if available.
   请提供：受影响版本或 commit、问题描述与影响、复现步骤，如有可能请附概念验证。
3. We aim to acknowledge within 7 days and will coordinate disclosure with you before any public fix. Please give us a reasonable window to patch before publishing details.
   我们力争在 7 天内确认收到，并在公开修复前与你协调披露时间；请在发布细节前留出合理的修复窗口。

Please do not exploit a vulnerability against other users, and do not include real personal data or API keys in a report.

请不要利用漏洞攻击其他用户，也不要在报告中包含真实个人数据或 API 密钥。

## Security boundary / 安全边界

- **Local-first by design.** Capture, lexicon matching, and FSRS review run locally. RiC has no account, no server-side storage, and no bundled telemetry. See [PRIVACY.md](PRIVACY.md) for the full data inventory.
  **本地优先。** 收录、词库匹配与 FSRS 复习均在本地完成；RiC 没有账号、服务端存储或内置遥测。完整数据清单见 [PRIVACY.md](PRIVACY.md)。
- **Permissions.** RiC uses macOS Accessibility only to read selected text, its surrounding sentence, and the source window title; it may synthesize `⌘C` and restore the clipboard when Accessibility cannot expose text. macOS TCC is the enforcement boundary — revoking permission immediately stops the reads.
  **权限。** RiC 仅在辅助功能授权下读取选中文本、所在原句和来源窗口标题；辅助功能不可用时可能合成 `⌘C` 并恢复剪贴板。macOS 的 TCC 是强制边界，撤销授权会立即停止读取。
- **Secrets.** The optional DeepSeek API key is stored in the macOS Keychain with `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` and is sent only as an `Authorization` header to the endpoint **you configure** (default `https://api.deepseek.com`).
  **密钥。** 可选的 DeepSeek API 密钥以 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` 级别保存在 macOS 钥匙串中，仅作为 `Authorization` 头发送至**你配置的**接口（默认 `https://api.deepseek.com`）。
- **Third-party endpoints.** Pointing the base URL at another host, or using plain `http://`, means your text and key are exposed to that endpoint's operator and to the network. RiC cannot control a third-party service's retention or security practices.
  **第三方接口。** 将接口地址指向其他主机或使用明文 `http://`，意味着你的文本与密钥会暴露给该接口运营方及传输链路。RiC 无法控制第三方服务的留存与安全实践。
- **Local storage.** `Learning.sqlite` and `Lexicon.sqlite` under `~/Library/Application Support/LexiContext/` are **not encrypted at rest**; anyone with access to your macOS user account or backups can read them. Use FileVault and appropriate file permissions if this matters to you.
  **本地存储。** `~/Library/Application Support/LexiContext/` 下的 `Learning.sqlite` 与 `Lexicon.sqlite` **未做静态加密**；能访问你的 macOS 账户或备份的人可以读取它们。如有需要，请启用 FileVault 并妥善设置文件权限。
- **Release integrity.** Every release is produced by [`.github/workflows/release.yml`](.github/workflows/release.yml) on `macos-26` and ships with `SHA256SUMS.txt`. Verify downloads with `shasum -a 256 -c SHA256SUMS.txt` before opening them.
  **发布完整性。** 每个版本都由 [`release.yml`](.github/workflows/release.yml) 在 `macos-26` 上构建，并附带 `SHA256SUMS.txt`。打开前请用 `shasum -a 256 -c SHA256SUMS.txt` 校验。
- **Update checks.** RiC never checks for updates automatically on launch or in the background. A check runs only when you press "Check for Updates" in Settings → Version & Update; it reads release metadata from `https://api.github.com/repos/ber-ners/LexiContext/releases/latest` over HTTPS. Downloading an installer is a second explicit action that fetches the `.dmg`/`.zip` and `SHA256SUMS.txt` from the GitHub Releases asset URLs over HTTPS and verifies SHA-256 before saving to Downloads. Neither request carries vocabulary, clipboard, or database content, and there is no telemetry.
  **更新检查。** RiC 不会在启动或后台自动检查更新。只有在「设置 → 版本与更新」中点击「检查更新」时，才会通过 HTTPS 从 `https://api.github.com/repos/ber-ners/LexiContext/releases/latest` 读取发布信息。下载安装包是第二次显式操作，通过 HTTPS 从 GitHub Releases 资源地址获取 `.dmg`/`.zip` 与 `SHA256SUMS.txt`，校验 SHA-256 后才保存到「下载」文件夹。两个请求都不会携带词库、剪贴板或数据库内容，也没有遥测。
- **Signing.** When the stable signing secrets (`MACOS_SIGN_P12_BASE64`, `MACOS_SIGN_P12_PASSWORD`) are configured, releases reuse the same Developer ID identity so macOS keeps previously granted Accessibility permission. Without them the workflow emits a `::warning::` and builds ad-hoc; ad-hoc builds may require re-authorizing Accessibility after an update.
  **签名。** 配置稳定签名密钥（`MACOS_SIGN_P12_BASE64`、`MACOS_SIGN_P12_PASSWORD`）后，发布版本复用同一 Developer ID 签名，从而保留已授予的辅助功能权限；未配置时工作流会发出 `::warning::` 并使用 ad-hoc 签名，更新后可能需要重新授权辅助功能。
- **Third-party components.** RiC derives from Maccy and bundles ECDICT-based lexicons; see [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) and [LICENSE](LICENSE).
  **第三方组件。** RiC 基于 Maccy，并内置基于 ECDICT 的词库；见 [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) 与 [LICENSE](LICENSE)。

## Out of scope / 不在范围内

- Vulnerabilities in macOS itself, in the upstream Maccy app, or in third-party AI providers.
  macOS 本身、上游 Maccy 或第三方 AI 服务商的漏洞。
- Issues caused by a user-configured endpoint, a compromised local machine, or sharing an account/key with untrusted parties.
  由用户自行配置的接口、本机已被入侵、或与不可信方共享账户/密钥引发的问题。
- Feature requests and non-security bugs — please use the issue templates instead.
  功能请求与非安全类 bug，请使用 issue 模板提交。
