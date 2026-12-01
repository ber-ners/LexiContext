import AppKit
import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// 偏好设置「应用与正则过滤」页：统一使用原生 Grouped Form + Arc 液态玻璃语义反馈，
/// 替代旧版嵌套 TabView 与 Maccy 遗留黑话文案。
struct CaptureFilterSettingsView: View {
  @Default(.ignoredApps) private var ignoredApps
  @Default(.ignoreAllAppsExceptListed) private var ignoreAllAppsExceptListed
  @Default(.ignoreRegexp) private var ignoredRegexps
  @Default(.ignoredPasteboardTypes) private var ignoredPasteboardTypes

  @State private var isAddingAppFromFinder = false
  @State private var appImportErrorMessage: String? = nil

  @State private var newRegexInput = ""
  @State private var regexTestSample = ""

  @State private var isPrivacyExpanded = false
  @State private var newPasteboardTypeInput = ""

  var body: some View {
    Form {
      appFilterSection
      regexFilterSection
      privacyPasteboardSection
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .scrollIndicators(.hidden)
    .fileDialogDefaultDirectory(URL(fileURLWithPath: "/Applications"))
    .fileImporter(
      isPresented: $isAddingAppFromFinder,
      allowedContentTypes: [.application]
    ) { result in
      handleAppFileImport(result)
    }
  }

  // MARK: - 1. 应用范围过滤

  private var appFilterSection: some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Picker("工作模式", selection: $ignoreAllAppsExceptListed) {
          Text("黑名单 · 排除以下应用").tag(false)
          Text("白名单 · 仅在以下应用中捕获").tag(true)
        }
        .pickerStyle(.segmented)

        Text(
          ignoreAllAppsExceptListed
            ? "仅当你在下方列表中的应用内复制或按快捷键划词时才收录生词，其余应用一律忽略。"
            : "默认在所有应用中正常捕获生词；添加到下方列表的应用（如终端、代码编辑器）将被跳过。"
        )
        .font(.caption)
        .foregroundStyle(LearningTheme.secondaryText)
      }
      .padding(.vertical, 2)

      if ignoreAllAppsExceptListed && ignoredApps.isEmpty {
        LearningBanner(
          kind: .warning,
          message: "当前为白名单模式且列表为空，所有应用都不会捕获生词。请至少添加一个阅读或学习应用，或切回黑名单模式。"
        )
      }

      if let appImportErrorMessage {
        LearningBanner(
          kind: .error,
          message: appImportErrorMessage,
          onDismiss: { self.appImportErrorMessage = nil }
        )
      }

      if ignoredApps.isEmpty {
        HStack(spacing: 10) {
          Image(systemName: "app.dashed")
            .font(.title3)
            .foregroundStyle(LearningTheme.tertiaryText)
            .frame(width: 24)
          VStack(alignment: .leading, spacing: 2) {
            Text(ignoreAllAppsExceptListed ? "尚未指定允许捕获的应用" : "暂无排除的应用")
              .font(.callout.weight(.medium))
              .foregroundStyle(LearningTheme.secondaryText)
            Text(
              ignoreAllAppsExceptListed
                ? "点击下方按钮添加 Safari、Preview、Kindle 等常用阅读应用。"
                : "目前所有应用均允许捕获生词。"
            )
            .font(.caption)
            .foregroundStyle(LearningTheme.tertiaryText)
          }
        }
        .padding(.vertical, 4)
      } else {
        ForEach(ignoredApps, id: \.self) { bundleId in
          appRow(for: bundleId)
        }
      }

      HStack(spacing: 10) {
        Menu {
          let running = runningAddableApps
          if running.isEmpty {
            Text("当前没有可添加的其他运行中应用")
          } else {
            ForEach(running, id: \.processIdentifier) { app in
              Button {
                if let bundleId = app.bundleIdentifier {
                  addApp(bundleId: bundleId)
                }
              } label: {
                if let icon = Self.menuIcon(for: app) {
                  Label {
                    Text(app.localizedName ?? app.bundleIdentifier ?? "未知应用")
                  } icon: {
                    Image(nsImage: icon)
                  }
                } else {
                  Text(app.localizedName ?? app.bundleIdentifier ?? "未知应用")
                }
              }
            }
          }
        } label: {
          Label("从运行中应用添加", systemImage: "plus.circle.fill")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()

        Button {
          isAddingAppFromFinder = true
        } label: {
          Label("选择本地应用…", systemImage: "folder")
        }
        .buttonStyle(LearningGlassPillButtonStyle())

        Spacer()

        if !ignoredApps.isEmpty {
          Button("清空列表") {
            ignoredApps.removeAll()
          }
          .buttonStyle(.link)
          .font(.caption)
          .foregroundStyle(LearningTheme.secondaryText)
        }
      }
      .padding(.vertical, 2)
    } header: {
      Text("应用范围过滤")
    } footer: {
      Text("该规则同时作用于「被动复制监听」与「快捷键主动划词（⌘⇧L）」。")
    }
  }

  private func appRow(for bundleId: String) -> some View {
    let displayName = appDisplayName(for: bundleId)
    return HStack(spacing: 10) {
      SourceAppIconView(bundleId: bundleId, appName: displayName, size: 22)

      VStack(alignment: .leading, spacing: 1) {
        Text(displayName)
          .font(.body)
          .foregroundStyle(LearningTheme.primaryText)
        Text(bundleId)
          .font(.caption2.monospaced())
          .foregroundStyle(LearningTheme.secondaryText)
      }

      Spacer()

      Button {
        removeApp(bundleId)
      } label: {
        Image(systemName: "xmark.circle.fill")
          .font(.callout)
          .foregroundStyle(LearningTheme.secondaryText)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("移除此应用")
    }
    .padding(.vertical, 2)
  }

  // MARK: - 2. 文本内容过滤（正则表达式）

  private var regexFilterSection: some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Text("常用过滤模板（点击一键启用或取消）")
          .font(.callout)
          .foregroundStyle(LearningTheme.secondaryText)

        RegexPresetWrapLayout(spacing: 8) {
          ForEach(Self.regexPresets) { preset in
            let isEnabled = ignoredRegexps.contains(preset.pattern)
            Button {
              toggleRegexPreset(preset.pattern)
            } label: {
              HStack(spacing: 5) {
                Image(systemName: isEnabled ? "checkmark.circle.fill" : "plus.circle")
                  .font(.caption)
                Text(preset.title)
              }
            }
            .buttonStyle(
              LearningGlassPillButtonStyle(tint: isEnabled ? LearningTheme.accent : nil)
            )
          }
        }
      }
      .padding(.vertical, 2)

      if ignoredRegexps.isEmpty {
        HStack(spacing: 10) {
          Image(systemName: "text.magnifyingglass")
            .font(.title3)
            .foregroundStyle(LearningTheme.tertiaryText)
            .frame(width: 24)
          VStack(alignment: .leading, spacing: 2) {
            Text("暂无自定义正则规则")
              .font(.callout.weight(.medium))
              .foregroundStyle(LearningTheme.secondaryText)
            Text("系统已默认自动跳过网址、邮箱、文件路径、UUID 与纯数字。")
              .font(.caption)
              .foregroundStyle(LearningTheme.tertiaryText)
          }
        }
        .padding(.vertical, 4)
      } else {
        ForEach(Array(ignoredRegexps.enumerated()), id: \.offset) { index, pattern in
          regexRow(index: index, pattern: pattern)
        }
      }

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          TextField("输入正则表达式，例如 ^TODO: 或 \\bsecret\\b", text: $newRegexInput)
            .textFieldStyle(.roundedBorder)
            .font(.system(.callout, design: .monospaced))
            .onSubmit {
              addCustomRegex()
            }

          Button("添加规则") {
            addCustomRegex()
          }
          .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.brandCharcoal))
          .disabled(!canAddNewRegex)
        }

        if let validationError = newRegexValidationError {
          Label("正则语法无效：\(validationError)", systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(LearningTheme.coral)
        } else if isDuplicateNewRegex {
          Label("该正则表达式已在列表中", systemImage: "info.circle.fill")
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
        }
      }
      .padding(.vertical, 2)

      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
          Text("实时测试过滤效果")
            .font(.callout)
            .foregroundStyle(LearningTheme.secondaryText)
          Spacer()
          regexTestStatusBadge
        }

        TextField("输入任意文本试试，例如 PROJ-1024 或 serendipity", text: $regexTestSample)
          .textFieldStyle(.roundedBorder)
      }
      .padding(.vertical, 2)
    } header: {
      Text("文本内容过滤（正则表达式）")
    } footer: {
      Text("划词或复制的原始文本只要命中以下任意一条规则，就会直接跳过、不收入生词本。内置过滤器已自动处理网址、邮箱、路径、UUID 与纯数字。")
    }
  }

  private func regexRow(index: Int, pattern: String) -> some View {
    let syntaxError = Self.regexSyntaxError(for: pattern)
    let presetTitle = Self.regexPresets.first(where: { $0.pattern == pattern })?.title

    return HStack(spacing: 10) {
      Image(systemName: syntaxError == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
        .font(.callout)
        .foregroundStyle(syntaxError == nil ? LearningTheme.accent : LearningTheme.coral)

      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
          Text("#\(index + 1)")
            .font(.caption2.monospacedDigit().weight(.semibold))
            .foregroundStyle(LearningTheme.secondaryText)
          if let presetTitle {
            SubtleTagPill(presetTitle, tint: LearningTheme.softBlue)
          }
          if let syntaxError {
            SubtleTagPill("语法无效：\(syntaxError)", tint: LearningTheme.coral)
          }
        }

        Text(pattern)
          .font(.system(.callout, design: .monospaced))
          .foregroundStyle(LearningTheme.primaryText)
          .textSelection(.enabled)
      }

      Spacer()

      Button {
        removeRegex(at: index)
      } label: {
        Image(systemName: "xmark.circle.fill")
          .font(.callout)
          .foregroundStyle(LearningTheme.secondaryText)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("删除此规则")
    }
    .padding(.vertical, 2)
  }

  @ViewBuilder
  private var regexTestStatusBadge: some View {
    let trimmed = regexTestSample.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      Text("输入测试文本即可实时验证")
        .font(.caption)
        .foregroundStyle(LearningTheme.tertiaryText)
    } else if ignoredRegexps.isEmpty {
      SubtleTagPill("当前无正则规则 · 不会被拦截", tint: LearningTheme.accent, systemImage: "checkmark.circle")
    } else if let matchedIndex = firstMatchedRegexIndex(for: trimmed) {
      SubtleTagPill(
        "会被跳过 · 命中规则 #\(matchedIndex + 1)",
        tint: LearningTheme.amber,
        systemImage: "nosign"
      )
    } else {
      SubtleTagPill(
        "未命中规则 · 允许进入捕获",
        tint: LearningTheme.accent,
        systemImage: "checkmark.circle"
      )
    }
  }

  // MARK: - 3. 高级隐私保护（剪贴板敏感类型）

  private var privacyPasteboardSection: some View {
    Section {
      DisclosureGroup(isExpanded: $isPrivacyExpanded) {
        ForEach(ignoredPasteboardTypes.sorted(), id: \.self) { type in
          pasteboardTypeRow(type)
        }

        HStack(spacing: 8) {
          TextField("添加剪贴板类型标识（如 com.example.secret）", text: $newPasteboardTypeInput)
            .textFieldStyle(.roundedBorder)
            .font(.system(.callout, design: .monospaced))
            .onSubmit {
              addPasteboardType()
            }

          Button("添加") {
            addPasteboardType()
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .disabled(trimmedNewPasteboardType.isEmpty || ignoredPasteboardTypes.contains(trimmedNewPasteboardType))

          Button("恢复默认") {
            Defaults.reset(.ignoredPasteboardTypes)
          }
          .buttonStyle(LearningGlassPillButtonStyle())
          .disabled(ignoredPasteboardTypes == Defaults.Keys.ignoredPasteboardTypes.defaultValue)
        }
        .padding(.top, 4)
      } label: {
        HStack(spacing: 10) {
          Label("敏感剪贴板类型豁免列表", systemImage: "lock.shield.fill")
            .foregroundStyle(LearningTheme.primaryText)
          Spacer()
          SubtleTagPill(
            "已启用 \(ignoredPasteboardTypes.count) 项保护",
            tint: LearningTheme.accent
          )
        }
      }
    } header: {
      Text("高级隐私保护")
    } footer: {
      Text("除了系统默认的保密（concealed）、临时（transient）标记外，附带以上剪贴板类型（UTI）的内容在复制时会自动跳过，防止密码或输入法扩展片段被误收。")
    }
  }

  private func pasteboardTypeRow(_ type: String) -> some View {
    let info = Self.knownPasteboardTypes[type]
    return HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(info?.title ?? "自定义剪贴板类型")
          .font(.callout.weight(.medium))
          .foregroundStyle(LearningTheme.primaryText)

        if let detail = info?.detail {
          Text("\(detail) · \(type)")
            .font(.caption)
            .foregroundStyle(LearningTheme.secondaryText)
        } else {
          Text(type)
            .font(.caption.monospaced())
            .foregroundStyle(LearningTheme.secondaryText)
        }
      }

      Spacer()

      Button {
        ignoredPasteboardTypes.remove(type)
      } label: {
        Image(systemName: "xmark.circle.fill")
          .font(.callout)
          .foregroundStyle(LearningTheme.secondaryText)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("移除此类型")
    }
    .padding(.vertical, 2)
  }

  // MARK: - Helpers

  private var runningAddableApps: [NSRunningApplication] {
    let ownBundleId = Bundle.main.bundleIdentifier
    let existing = Set(ignoredApps)
    return NSWorkspace.shared.runningApplications
      .filter { app in
        guard app.activationPolicy == .regular,
              let bundleId = app.bundleIdentifier,
              !bundleId.isEmpty,
              bundleId != ownBundleId,
              !existing.contains(bundleId) else {
          return false
        }
        return true
      }
      .sorted { lhs, rhs in
        let lhsName = lhs.localizedName ?? lhs.bundleIdentifier ?? ""
        let rhsName = rhs.localizedName ?? rhs.bundleIdentifier ?? ""
        return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
      }
  }

  private func appDisplayName(for bundleId: String) -> String {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
      return NSWorkspace.shared.applicationName(url: url)
    }
    if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId }),
       let name = running.localizedName, !name.isEmpty {
      return name
    }
    return bundleId
  }

  private func addApp(bundleId: String) {
    let trimmed = bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !ignoredApps.contains(trimmed) else { return }
    ignoredApps.append(trimmed)
  }

  private func removeApp(_ bundleId: String) {
    ignoredApps.removeAll { $0 == bundleId }
  }

  private func handleAppFileImport(_ result: Result<URL, Error>) {
    switch result {
    case .success(let appURL):
      let isAccessing = appURL.startAccessingSecurityScopedResource()
      defer {
        if isAccessing {
          appURL.stopAccessingSecurityScopedResource()
        }
      }
      guard let bundle = Bundle(url: appURL),
            let bundleId = bundle.bundleIdentifier,
            !bundleId.isEmpty else {
        appImportErrorMessage = "无法读取「\(appURL.lastPathComponent)」的 Bundle Identifier，请选择有效的 macOS 应用程序（.app）。"
        return
      }
      appImportErrorMessage = nil
      addApp(bundleId: bundleId)
    case .failure(let error):
      appImportErrorMessage = "选择应用失败：\(error.localizedDescription)"
    }
  }

  private var trimmedNewRegex: String {
    newRegexInput.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var newRegexValidationError: String? {
    guard !trimmedNewRegex.isEmpty else { return nil }
    return Self.regexSyntaxError(for: trimmedNewRegex)
  }

  private var isDuplicateNewRegex: Bool {
    !trimmedNewRegex.isEmpty && ignoredRegexps.contains(trimmedNewRegex)
  }

  private var canAddNewRegex: Bool {
    !trimmedNewRegex.isEmpty && newRegexValidationError == nil && !isDuplicateNewRegex
  }

  private func addCustomRegex() {
    guard canAddNewRegex else { return }
    ignoredRegexps.append(trimmedNewRegex)
    newRegexInput = ""
  }

  private func toggleRegexPreset(_ pattern: String) {
    if ignoredRegexps.contains(pattern) {
      ignoredRegexps.removeAll { $0 == pattern }
    } else {
      ignoredRegexps.append(pattern)
    }
  }

  private func removeRegex(at index: Int) {
    guard ignoredRegexps.indices.contains(index) else { return }
    ignoredRegexps.remove(at: index)
  }

  private func firstMatchedRegexIndex(for text: String) -> Int? {
    let range = NSRange(text.startIndex..., in: text)
    for (index, pattern) in ignoredRegexps.enumerated() where !pattern.isEmpty {
      if let regex = try? NSRegularExpression(pattern: pattern),
         regex.firstMatch(in: text, range: range) != nil {
        return index
      }
    }
    return nil
  }

  private var trimmedNewPasteboardType: String {
    newPasteboardTypeInput.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func addPasteboardType() {
    let value = trimmedNewPasteboardType
    guard !value.isEmpty, !ignoredPasteboardTypes.contains(value) else { return }
    ignoredPasteboardTypes.insert(value)
    newPasteboardTypeInput = ""
  }

  private static func regexSyntaxError(for pattern: String) -> String? {
    do {
      _ = try NSRegularExpression(pattern: pattern)
      return nil
    } catch {
      return error.localizedDescription
    }
  }

  private static func menuIcon(for app: NSRunningApplication) -> NSImage? {
    guard let source = app.icon else { return nil }
    let targetSize = NSSize(width: 16, height: 16)
    let resized = NSImage(size: targetSize)
    resized.lockFocus()
    source.draw(
      in: NSRect(origin: .zero, size: targetSize),
      from: NSRect(origin: .zero, size: source.size),
      operation: .copy,
      fraction: 1.0
    )
    resized.unlockFocus()
    return resized
  }

  // MARK: - Presets & Metadata

  private struct RegexPreset: Identifiable {
    let id: String
    let title: String
    let pattern: String

    init(title: String, pattern: String) {
      self.id = pattern
      self.title = title
      self.pattern = pattern
    }
  }

  private static let regexPresets: [RegexPreset] = [
    RegexPreset(title: "工单 / Issue 编号", pattern: "^(?:JIRA|PROJ|ISSUE|BUG|TICKET)-\\d+$"),
    RegexPreset(title: "全大写常量 / Key", pattern: "^[A-Z][A-Z0-9_]{2,}$"),
    RegexPreset(title: "终端命令", pattern: "^(?:git|npm|pnpm|yarn|brew|docker|curl|ssh|cd|ls)\\s+"),
    RegexPreset(title: "Markdown / HTML 标签", pattern: "^(?:```|#{1,6}\\s|<[^>]+>$)")
  ]

  private static let knownPasteboardTypes: [String: (title: String, detail: String)] = [
    "com.agilebits.onepassword": (
      "1Password 密码数据",
      "防止复制密码或敏感字段时误触发捕获"
    ),
    "net.antelle.keeweb": (
      "KeeWeb 密码管理器",
      "防止复制密码或敏感字段时误触发捕获"
    ),
    "com.typeit4me.clipping": (
      "TypeIt4Me 文本扩展片段",
      "跳过自动输入替换工具生成的临时片段"
    ),
    "de.petermaurer.TransientPasteboardType": (
      "Transient 临时剪贴板通道",
      "部分效率工具标记为用后即弃的临时内容"
    ),
    "Pasteboard generator type": (
      "程序自动生成剪贴板标记",
      "由脚本或系统工具自动写入的非人工复制内容"
    )
  ]
}

/// 轻量流式标签布局，用于排列快捷正则模板按钮。
private struct RegexPresetWrapLayout: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let maxWidth = proposal.width ?? .infinity
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var totalWidth: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > maxWidth {
        x = 0
        y += rowHeight + spacing
        rowHeight = 0
      }
      totalWidth = max(totalWidth, x + size.width)
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
    return CGSize(width: proposal.width ?? totalWidth, height: y + rowHeight)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX
    var y = bounds.minY
    var rowHeight: CGFloat = 0

    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > bounds.minX && x + size.width > bounds.maxX {
        x = bounds.minX
        y += rowHeight + spacing
        rowHeight = 0
      }
      subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
  }
}

#Preview("应用与正则过滤") {
  CaptureFilterSettingsView()
    .frame(width: 720, height: 560)
}
