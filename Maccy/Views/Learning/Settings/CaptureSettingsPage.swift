import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

/// 设置页面 2：捕获（捕获方式、收录规则、应用范围、内容过滤、高级选项）。
struct CaptureSettingsPage: View {
  @Environment(\.learningVisualStyle) private var visualStyle

  // A. 捕获方式
  @Default(.ignoreEvents) private var ignoreEvents
  @Default(.activeSelectionCaptureEnabled) private var activeSelectionCaptureEnabled
  @Default(.passiveClipboardCaptureEnabled) private var passiveClipboardCaptureEnabled

  // B. 收录规则
  @Default(.captureIntakeMode) private var captureIntakeMode
  @Default(.captureWholeSentenceOnTier2) private var captureWholeSentenceOnTier2
  @Default(.autoExtractWordsFromPhrases) private var autoExtractWordsFromPhrases
  @Default(.capturePolicyMode) private var capturePolicyMode

  // C. 应用范围（黑/白名单独立列表）
  @Default(.ignoreAllAppsExceptListed) private var ignoreAllAppsExceptListed
  @Default(.ignoredApps) private var blacklistedApps
  @Default(.whitelistedApps) private var whitelistedApps

  // D. 内容过滤
  @Default(.filterURLsAndEmails) private var filterURLsAndEmails
  @Default(.filterFilePaths) private var filterFilePaths
  @Default(.filterTerminalCommands) private var filterTerminalCommands
  @Default(.filterCodeTokens) private var filterCodeTokens
  @Default(.filterSensitiveInfo) private var filterSensitiveInfo
  @Default(.customRegexRules) private var customRegexRules

  // E. 高级选项
  @Default(.clipboardCheckInterval) private var clipboardCheckInterval
  @Default(.ignoredPasteboardTypes) private var ignoredPasteboardTypes

  @State private var isAccessibilityTrusted = Accessibility.isTrusted
  @State private var isAddingAppFromFinder = false
  @State private var appImportErrorMessage: String? = nil

  @State private var newRegexName = ""
  @State private var newRegexPattern = ""
  @State private var regexTestSample = ""

  @State private var isAdvancedExpanded = false
  @State private var newPasteboardTypeInput = ""
  @State private var diagnosticInput = ""

  var body: some View {
    SettingsPageScrollContainer {
      captureMethodsSection
      intakeRulesSection
      appScopeSection
      contentFilterSection
      advancedOptionsSection
    }
    .onAppear {
      isAccessibilityTrusted = Accessibility.isTrusted
      SettingsMigrationV2.migrateIfNeeded()
      SettingsMigrationV2.syncEnabledRegexRules(customRegexRules)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      isAccessibilityTrusted = Accessibility.isTrusted
    }
    .onChange(of: customRegexRules) { _, updated in
      SettingsMigrationV2.syncEnabledRegexRules(updated)
    }
    .fileDialogDefaultDirectory(URL(fileURLWithPath: "/Applications"))
    .fileImporter(
      isPresented: $isAddingAppFromFinder,
      allowedContentTypes: [.application]
    ) { result in
      handleAppFileImport(result)
    }
  }

  // MARK: - A. 捕获方式

  private var captureMethodsSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Capture Mode", comment: ""),
      subtitle: NSLocalizedString("The two methods can be toggled independently: shortcut selection capture is best for precise words and original sentences, while clipboard monitoring automatically collects English text you copy with ⌘C.", comment: ""),
      infoText: NSLocalizedString("Global selection capture reads the current selection and its sentence via macOS Accessibility (falling back to a seamless clipboard snapshot when the app does not support it). Clipboard monitoring passively watches English text you copy with ⌘C and does not require a shortcut.", comment: "")
    ) {
      SettingsStatusPill(
        text: ignoreEvents ? NSLocalizedString("All Capture Paused", comment: "") : NSLocalizedString("Capture Running", comment: ""),
        tone: ignoreEvents ? .warning : .positive
      )
    } content: {
      SettingsToggleRow(
        title: NSLocalizedString("Pause All Capture", comment: ""),
        subtitle: NSLocalizedString("Temporarily pause shortcut capture and clipboard monitoring; stays in sync with the sidebar and menu bar status", comment: ""),
        isOn: $ignoreEvents
      )

      SettingsRowDivider()

      SettingsRow(
        title: NSLocalizedString("Global Selection Capture", comment: ""),
        subtitle: NSLocalizedString("Trigger with the shortcut after selecting text; the full original sentence is extracted first without touching the clipboard", comment: ""),
        infoText: NSLocalizedString("Workflow: Tier 1 reads the selection and its sentence directly via Accessibility → Tier 2 reads the selection → Tier 3 quietly simulates ⌘C and restores the original clipboard afterwards.", comment: "")
      ) {
        HStack(spacing: 8) {
          if let shortcut = KeyboardShortcuts.getShortcut(for: .captureSelection) {
            KeycapBadge(shortcut.description)
          } else {
            SubtleTagPill("No Shortcut Set", tint: LearningTheme.amber)
          }

          SettingsStatusPill(
            text: isAccessibilityTrusted ? NSLocalizedString("Permission Ready", comment: "") : NSLocalizedString("Needs Accessibility", comment: ""),
            tone: isAccessibilityTrusted ? .positive : .warning
          )

          Toggle("", isOn: $activeSelectionCaptureEnabled)
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .disabled(ignoreEvents)
        }
      }
      .opacity(ignoreEvents ? 0.58 : 1.0)

      if activeSelectionCaptureEnabled && !isAccessibilityTrusted {
        HStack(spacing: 8) {
          Text("Accessibility permission is not granted, so global selection capture cannot read selections in other apps.")
            .font(.caption)
            .foregroundStyle(LearningTheme.amber)
          Spacer()
          Button("Grant Access") {
            Accessibility.openSystemSettings()
          }
          .buttonStyle(.link)
          .font(.caption)
        }
        .padding(.bottom, 6)
      }

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Clipboard Monitoring", comment: ""),
        subtitle: NSLocalizedString("Copying English text in a reading app (⌘C) automatically runs the filter and collection flow, skipping copies made within the app itself and non-text data", comment: ""),
        isOn: $passiveClipboardCaptureEnabled,
        isDisabled: ignoreEvents
      )
    }
  }

  // MARK: - B. 收录规则

  private var intakeRulesSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Collection Rules", comment: ""),
      subtitle: NSLocalizedString("Controls how captured words, phrases and sentences enter the vocabulary, avoiding a flood of meaningless entries from a single copy.", comment: "")
    ) {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("Detection Mode")
            .font(.system(size: 13, weight: .medium))
          Spacer()
          Picker("Detection Mode", selection: $captureIntakeMode) {
            ForEach(CaptureIntakeMode.allCases) { mode in
              Text(mode == .smart ? "Smart Detection (Recommended)" : mode.displayName).tag(mode)
            }
          }
          .labelsHidden()
          .pickerStyle(.segmented)
          .frame(maxWidth: 360)
        }

        Text(captureIntakeMode.summary)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.vertical, 8)

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Keep Original Sentence Context", comment: ""),
        subtitle: NSLocalizedString("Full-sentence selections and long text keep the complete sentence and link it to recognized entries (duplicates are merged automatically)", comment: ""),
        isOn: $captureWholeSentenceOnTier2
      )

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Automatically extract content words from phrases and sentences", comment: ""),
        subtitle: NSLocalizedString("When off, phrases are kept intact by default instead of being split into separate entries. When on, function words are filtered out and content words are extracted automatically.", comment: ""),
        isOn: $autoExtractWordsFromPhrases,
        isDisabled: captureIntakeMode == .wordOnly
      )

      SettingsRowDivider()

      SettingsToggleRow(
        title: NSLocalizedString("Only words in enabled lexicons", comment: ""),
        subtitle: NSLocalizedString("When on, only English entries found in installed local lexicons are collected; unmatched entries are skipped", comment: ""),
        isOn: Binding(
          get: { capturePolicyMode == .lexiconOnly },
          set: { capturePolicyMode = $0 ? .lexiconOnly : .allEnglishWords }
        )
      )
    }
  }

  // MARK: - C. 应用范围

  private var activeAppList: [String] {
    ignoreAllAppsExceptListed ? whitelistedApps : blacklistedApps
  }

  private var appScopeSection: some View {
    SettingsSectionCard(
      NSLocalizedString("App Scope", comment: ""),
      subtitle: NSLocalizedString("Blocklist and allowlist are saved separately; switching modes never loses your configured apps.", comment: "")
    ) {
      SettingsStatusPill(
        text: ignoreAllAppsExceptListed
          ? String(format: "Allowlist · %@ apps", String(describing: whitelistedApps.count))
          : String(format: "Blocklist · %@ apps", String(describing: blacklistedApps.count)),
        tone: ignoreAllAppsExceptListed && whitelistedApps.isEmpty ? .warning : .accent
      )
    } content: {
      VStack(alignment: .leading, spacing: 8) {
        Picker("Working Mode", selection: $ignoreAllAppsExceptListed) {
          Text("Blocklist · Exclude Listed Apps").tag(false)
          Text("Allowlist · Only Listed Apps").tag(true)
        }
        .labelsHidden()
        .pickerStyle(.segmented)

        Text(
          ignoreAllAppsExceptListed
            ? NSLocalizedString("Only apps in the list below may trigger selection and clipboard capture; all other apps are ignored.", comment: "")
            : NSLocalizedString("All apps are allowed by default; apps added to the list below (e.g. Terminal, code editors) are excluded.", comment: "")
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }
      .padding(.vertical, 8)

      if ignoreAllAppsExceptListed && whitelistedApps.isEmpty {
        LearningBanner(
          kind: .warning,
          message: NSLocalizedString("The allowlist is empty, so no app is captured. Add your reading apps or switch to blocklist mode.", comment: "")
        )
        .padding(.bottom, 8)
      }

      if let appImportErrorMessage {
        LearningBanner(
          kind: .error,
          message: appImportErrorMessage,
          onDismiss: { self.appImportErrorMessage = nil }
        )
        .padding(.bottom, 8)
      }

      if activeAppList.isEmpty {
        HStack(spacing: 10) {
          Image(systemName: "app.dashed")
            .font(.title3)
            .foregroundStyle(.tertiary)
            .frame(width: 22)
          Text(ignoreAllAppsExceptListed ? "No apps added to the allow list" : "No excluded apps; capture is allowed in all apps")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
      } else {
        VStack(spacing: 0) {
          ForEach(Array(activeAppList.enumerated()), id: \.element) { index, bundleId in
            if index > 0 { SettingsRowDivider() }
            appRow(for: bundleId)
          }
        }
      }

      SettingsRowDivider()

      HStack(spacing: 10) {
        Menu {
          let running = runningAddableApps
          if running.isEmpty {
            Text("No running apps available to add")
          } else {
            ForEach(running, id: \.processIdentifier) { app in
              Button {
                if let bundleId = app.bundleIdentifier {
                  addApp(bundleId: bundleId)
                }
              } label: {
                if let icon = Self.menuIcon(for: app) {
                  Label {
                    Text(app.localizedName ?? app.bundleIdentifier ?? "Unknown App")
                  } icon: {
                    Image(nsImage: icon)
                  }
                } else {
                  Text(app.localizedName ?? app.bundleIdentifier ?? "Unknown App")
                }
              }
            }
          }
        } label: {
          Label("Add from Running Apps", systemImage: "plus.circle.fill")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()

        Button {
          isAddingAppFromFinder = true
        } label: {
          Label("Choose a Local App…", systemImage: "folder")
        }
        .buttonStyle(LearningGlassPillButtonStyle())

        Spacer()

        if !activeAppList.isEmpty {
          Button("Clear Current List") {
            if ignoreAllAppsExceptListed {
              whitelistedApps.removeAll()
            } else {
              blacklistedApps.removeAll()
            }
          }
          .buttonStyle(.link)
          .font(.caption)
          .foregroundStyle(.secondary)
        }
      }
      .padding(.vertical, 8)
    }
  }

  private func appRow(for bundleId: String) -> some View {
    let displayName = appDisplayName(for: bundleId)
    return HStack(spacing: 10) {
      SourceAppIconView(bundleId: bundleId, appName: displayName, size: 22)

      VStack(alignment: .leading, spacing: 1) {
        Text(displayName)
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(.primary)
        Text(bundleId)
          .font(.caption2.monospaced())
          .foregroundStyle(.secondary)
      }

      Spacer()

      Button {
        removeApp(bundleId)
      } label: {
        Image(systemName: "xmark.circle.fill")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(String(format: "Remove %@", String(describing: displayName)))
    }
    .padding(.vertical, 6)
  }

  // MARK: - D. 内容过滤

  private var contentFilterSection: some View {
    SettingsSectionCard(
      NSLocalizedString("Content Filtering", comment: ""),
      subtitle: NSLocalizedString("Built-in filter rules and custom regular expressions are managed separately. Text matching any enabled rule is skipped.", comment: "")
    ) {
      // 1. 内置过滤规则
      VStack(alignment: .leading, spacing: 0) {
        Text("Built-in Filter Rules")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .padding(.top, 6)
          .padding(.bottom, 4)

        SettingsToggleRow(
          title: NSLocalizedString("URLs & Emails", comment: ""),
          subtitle: NSLocalizedString("Filter http(s) links, domains and email addresses", comment: ""),
          isOn: $filterURLsAndEmails
        )
        SettingsRowDivider()
        SettingsToggleRow(
          title: NSLocalizedString("File Path", comment: ""),
          subtitle: NSLocalizedString("Filter Unix / Windows paths and file references with extensions", comment: ""),
          isOn: $filterFilePaths
        )
        SettingsRowDivider()
        SettingsToggleRow(
          title: NSLocalizedString("Terminal Command", comment: ""),
          subtitle: NSLocalizedString("Filter shell prompts, package-manager commands and terminal error logs", comment: ""),
          isOn: $filterTerminalCommands
        )
        SettingsRowDivider()
        SettingsToggleRow(
          title: NSLocalizedString("Code Snippet", comment: ""),
          subtitle: NSLocalizedString("Filter code syntax, snake_case/camelCase identifiers and CLI arguments", comment: ""),
          isOn: $filterCodeTokens
        )
        SettingsRowDivider()
        SettingsToggleRow(
          title: NSLocalizedString("Sensitive Information", comment: ""),
          subtitle: NSLocalizedString("Filter password prompts, auth errors and clipboard content flagged by password managers", comment: ""),
          isOn: $filterSensitiveInfo
        )
      }

      SettingsCardDivider()
        .padding(.vertical, 8)

      // 2. 自定义正则表达式
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("Custom Regular Expressions")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Spacer()
          Text(String(format: "%@ / %@ enabled", String(describing: customRegexRules.filter(\.isEnabled).count), String(describing: customRegexRules.count)))
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }

        // 快捷预设模板
        WrappingFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
          ForEach(Self.regexPresets) { preset in
            let exists = customRegexRules.contains { $0.pattern == preset.pattern }
            Button {
              toggleRegexPreset(preset)
            } label: {
              HStack(spacing: 4) {
                Image(systemName: exists ? "checkmark.circle.fill" : "plus.circle")
                  .font(.caption2)
                Text(preset.title)
              }
            }
            .buttonStyle(
              LearningGlassPillButtonStyle(tint: exists ? LearningTheme.sectionAccent(for: visualStyle) : nil)
            )
          }
        }

        if customRegexRules.isEmpty {
          Text("No custom regex rules yet. Enter one below to add it.")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.vertical, 4)
        } else {
          VStack(spacing: 0) {
            ForEach(Array(customRegexRules.enumerated()), id: \.element.id) { index, rule in
              if index > 0 { SettingsRowDivider() }
              regexRuleRow(index: index, rule: rule)
            }
          }
        }

        // 添加自定义规则输入区
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 8) {
            TextField("Rule Note (Optional)", text: $newRegexName)
              .textFieldStyle(.roundedBorder)
              .frame(width: 132)

            TextField("Regular expression, e.g. ^TODO: or \\\\bsecret\\\\b", text: $newRegexPattern)
              .textFieldStyle(.roundedBorder)
              .font(.system(.callout, design: .monospaced))
              .onSubmit { addCustomRegex() }

            Button("Add Rule") {
              addCustomRegex()
            }
            .buttonStyle(LearningGlassPillButtonStyle(tint: LearningTheme.sectionAccent(for: visualStyle)))
            .disabled(!canAddNewRegex)
          }

          if let validationError = newRegexValidationError {
            Label(String(format: "Invalid regular expression: %@", String(describing: validationError)), systemImage: "exclamationmark.triangle.fill")
              .font(.caption)
              .foregroundStyle(LearningTheme.coral)
          } else if isDuplicateNewRegex {
            Label("This regular expression is already in the list", systemImage: "info.circle.fill")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }

        // 实时测试区
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 8) {
            Text("Test Filter Rules Live")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
            Spacer()
            regexTestResultBadge
          }

          TextField("Enter any text to test (e.g. https://example.com, PROJ-1024 or serendipity)", text: $regexTestSample)
            .textFieldStyle(.roundedBorder)
        }
        .padding(.top, 4)
      }
      .padding(.bottom, 6)
    }
  }

  private func regexRuleRow(index: Int, rule: CustomRegexFilterRule) -> some View {
    let syntaxError = Self.regexSyntaxError(for: rule.pattern)

    return HStack(spacing: 10) {
      Toggle("", isOn: Binding(
        get: { rule.isEnabled },
        set: { newValue in
          guard customRegexRules.indices.contains(index) else { return }
          customRegexRules[index].isEnabled = newValue
        }
      ))
      .labelsHidden()
      .toggleStyle(.switch)
      .controlSize(.mini)

      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          if !rule.name.isEmpty {
            Text(rule.name)
              .font(.caption.weight(.semibold))
              .foregroundStyle(.primary)
          }
          if let syntaxError {
            SubtleTagPill(String(format: "Invalid syntax: %@", String(describing: syntaxError)), tint: LearningTheme.coral)
          }
        }
        Text(rule.pattern)
          .font(.system(.caption, design: .monospaced))
          .foregroundStyle(rule.isEnabled ? .primary : .secondary)
          .textSelection(.enabled)
      }
      .opacity(rule.isEnabled ? 1.0 : 0.6)

      Spacer()

      Button {
        customRegexRules.removeAll { $0.id == rule.id }
      } label: {
        Image(systemName: "trash")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Delete Rule")
    }
    .padding(.vertical, 6)
  }

  @ViewBuilder
  private var regexTestResultBadge: some View {
    let trimmed = regexTestSample.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      Text("Type text to see matching results instantly")
        .font(.caption2)
        .foregroundStyle(.tertiary)
    } else if let matchedRule = firstMatchedCustomRule(for: trimmed) {
      let label = matchedRule.name.isEmpty ? NSLocalizedString("Custom Rules", comment: "") : matchedRule.name
      SettingsStatusPill(text: String(format: "Blocked · Matched %@", String(describing: label)), tone: .warning, systemImage: "nosign")
    } else {
      let outcome = CaptureCoordinator.shared.runFilterDiagnostic(for: trimmed)
      switch outcome {
      case .accepted(let cand):
        SettingsStatusPill(
          text: String(format: "Allow Collection · %@", String(describing: Self.textKindLabel(cand.textKind))),
          tone: .positive,
          systemImage: "checkmark.circle.fill"
        )
      case .skipped(let reason):
        SettingsStatusPill(
          text: String(format: "Blocked · %@", String(describing: reason.localizedDescription)),
          tone: .warning,
          systemImage: "nosign"
        )
      }
    }
  }

  // MARK: - E. 高级选项（默认折叠）

  private var advancedOptionsSection: some View {
    SettingsSectionCard(NSLocalizedString("Advanced Options", comment: ""), subtitle: NSLocalizedString("Low-level clipboard settings, privacy type exemptions and filter pipeline diagnostics.", comment: "")) {
      DisclosureGroup(isExpanded: $isAdvancedExpanded) {
        VStack(alignment: .leading, spacing: 12) {
          // 1. 剪贴板轮询间隔
          VStack(alignment: .leading, spacing: 6) {
            HStack {
              Text("Clipboard Poll Interval")
                .font(.system(size: 13, weight: .medium))
              Spacer()
              Text(String(format: "%.1f sec", clipboardCheckInterval))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            Slider(value: $clipboardCheckInterval, in: 0.2...2.0, step: 0.1)
            Text("Shorter intervals respond faster; the default 0.5 s balances responsiveness with minimal CPU usage.")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }

          SettingsRowDivider()

          // 2. 敏感剪贴板类型（UTI）豁免
          VStack(alignment: .leading, spacing: 8) {
            HStack {
              Text("Sensitive Clipboard Types (UTI) Exemptions")
                .font(.system(size: 13, weight: .medium))
              Spacer()
              Button("Restore Defaults") {
                Defaults.reset(.ignoredPasteboardTypes)
              }
              .buttonStyle(.link)
              .font(.caption)
              .disabled(ignoredPasteboardTypes == Defaults.Keys.ignoredPasteboardTypes.defaultValue)
            }

            ForEach(ignoredPasteboardTypes.sorted(), id: \.self) { type in
              HStack(spacing: 8) {
                Text(type)
                  .font(.system(.caption, design: .monospaced))
                  .foregroundStyle(.secondary)
                Spacer()
                Button {
                  ignoredPasteboardTypes.remove(type)
                } label: {
                  Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
              }
            }

            HStack(spacing: 8) {
              TextField("Add UTI Identifier (e.g. com.example.secret)", text: $newPasteboardTypeInput)
                .textFieldStyle(.roundedBorder)
                .font(.system(.caption, design: .monospaced))
                .onSubmit { addPasteboardType() }

              Button("Add") {
                addPasteboardType()
              }
              .buttonStyle(LearningGlassPillButtonStyle())
              .disabled(trimmedNewPasteboardType.isEmpty || ignoredPasteboardTypes.contains(trimmedNewPasteboardType))
            }
          }

          SettingsRowDivider()

          // 3. 捕获与过滤管线诊断
          VStack(alignment: .leading, spacing: 6) {
            Text("Capture Filter Pipeline Diagnostics")
              .font(.system(size: 13, weight: .medium))
            TextField("Paste sample text to see real filter pipeline output (lemmatization / POS / skip reasons)", text: $diagnosticInput)
              .textFieldStyle(.roundedBorder)

            if !diagnosticInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
              diagnosticSummaryView(for: diagnosticInput)
            }
          }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
      } label: {
        HStack {
          Text(isAdvancedExpanded ? "Collapse Advanced Settings & Diagnostics" : "Expand clipboard detection settings, privacy types and filter diagnostics")
            .font(.callout)
            .foregroundStyle(.secondary)
          Spacer()
          SubtleTagPill(String(format: "%@ · %@ privacy filters", String(describing: String(format: "%.1fs", clipboardCheckInterval)), String(describing: ignoredPasteboardTypes.count)))
        }
        .padding(.vertical, 4)
      }
    }
  }

  @ViewBuilder
  private func diagnosticSummaryView(for sample: String) -> some View {
    let result = CaptureCoordinator.shared.runFilterDiagnostic(for: sample)
    let boxShape = RoundedRectangle(cornerRadius: 8, style: .continuous)

    Group {
      switch result {
      case .accepted(let cand):
        VStack(alignment: .leading, spacing: 4) {
          Text(String(format: "Verdict: Passed (%@)", String(describing: Self.textKindLabel(cand.textKind))))
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color(red: 0.34, green: 0.72, blue: 0.52))
          Text(String(format: "Surface: %@  |  Lemma: %@  |  Inferred POS: %@", String(describing: cand.surfaceForm), String(describing: cand.lemma ?? cand.normalizedWord), String(describing: cand.inferredPartOfSpeech ?? "—")))
            .font(.caption2.monospaced())
            .foregroundStyle(.secondary)
        }
      case .skipped(let reason):
        VStack(alignment: .leading, spacing: 4) {
          Text(String(format: "Verdict: Skipped (%@)", String(describing: reason.localizedDescription)))
            .font(.caption.weight(.semibold))
            .foregroundStyle(LearningTheme.amber)
          Text(String(format: "Reason code: %@", String(describing: reason.rawValue)))
            .font(.caption2.monospaced())
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(LearningTheme.nestedSurfaceFill(for: visualStyle), in: boxShape)
  }

  // MARK: - Helpers

  private var runningAddableApps: [NSRunningApplication] {
    let ownBundleId = Bundle.main.bundleIdentifier
    let existing = Set(activeAppList)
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
      .sorted { ($0.localizedName ?? $0.bundleIdentifier ?? "")
        .localizedCaseInsensitiveCompare($1.localizedName ?? $1.bundleIdentifier ?? "") == .orderedAscending }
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
    guard !trimmed.isEmpty else { return }
    if ignoreAllAppsExceptListed {
      guard !whitelistedApps.contains(trimmed) else { return }
      whitelistedApps.append(trimmed)
    } else {
      guard !blacklistedApps.contains(trimmed) else { return }
      blacklistedApps.append(trimmed)
    }
  }

  private func removeApp(_ bundleId: String) {
    if ignoreAllAppsExceptListed {
      whitelistedApps.removeAll { $0 == bundleId }
    } else {
      blacklistedApps.removeAll { $0 == bundleId }
    }
  }

  private func handleAppFileImport(_ result: Result<URL, Error>) {
    switch result {
    case .success(let appURL):
      let isAccessing = appURL.startAccessingSecurityScopedResource()
      defer { if isAccessing { appURL.stopAccessingSecurityScopedResource() } }
      guard let bundle = Bundle(url: appURL),
            let bundleId = bundle.bundleIdentifier,
            !bundleId.isEmpty else {
        appImportErrorMessage = String(format: "Could not read the bundle identifier of “%@”. Select a valid .app application.", String(describing: appURL.lastPathComponent))
        return
      }
      appImportErrorMessage = nil
      addApp(bundleId: bundleId)
    case .failure(let error):
      appImportErrorMessage = String(format: "Failed to select app: %@", String(describing: error.localizedDescription))
    }
  }

  private var trimmedNewPattern: String {
    newRegexPattern.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var newRegexValidationError: String? {
    guard !trimmedNewPattern.isEmpty else { return nil }
    return Self.regexSyntaxError(for: trimmedNewPattern)
  }

  private var isDuplicateNewRegex: Bool {
    !trimmedNewPattern.isEmpty && customRegexRules.contains { $0.pattern == trimmedNewPattern }
  }

  private var canAddNewRegex: Bool {
    !trimmedNewPattern.isEmpty && newRegexValidationError == nil && !isDuplicateNewRegex
  }

  private func addCustomRegex() {
    guard canAddNewRegex else { return }
    let rule = CustomRegexFilterRule(
      name: newRegexName.trimmingCharacters(in: .whitespacesAndNewlines),
      pattern: trimmedNewPattern,
      isEnabled: true
    )
    customRegexRules.append(rule)
    newRegexName = ""
    newRegexPattern = ""
  }

  private func toggleRegexPreset(_ preset: RegexPreset) {
    if let idx = customRegexRules.firstIndex(where: { $0.pattern == preset.pattern }) {
      customRegexRules.remove(at: idx)
    } else {
      customRegexRules.append(CustomRegexFilterRule(name: preset.title, pattern: preset.pattern, isEnabled: true))
    }
  }

  private func firstMatchedCustomRule(for text: String) -> CustomRegexFilterRule? {
    let range = NSRange(text.startIndex..., in: text)
    for rule in customRegexRules where rule.isEnabled && !rule.pattern.isEmpty {
      if let regex = try? NSRegularExpression(pattern: rule.pattern),
         regex.firstMatch(in: text, range: range) != nil {
        return rule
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

  private static func textKindLabel(_ kind: CaptureTextKind) -> String {
    switch kind {
    case .word: return NSLocalizedString("Word", comment: "")
    case .phrase: return NSLocalizedString("Phrase", comment: "")
    case .sentence: return NSLocalizedString("Sentence", comment: "")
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
    RegexPreset(title: NSLocalizedString("Ticket / Issue Number", comment: ""), pattern: "^(?:JIRA|PROJ|ISSUE|BUG|TICKET)-\\d+$"),
    RegexPreset(title: NSLocalizedString("All-Caps Constant", comment: ""), pattern: "^[A-Z][A-Z0-9_]{2,}$"),
    RegexPreset(title: NSLocalizedString("Markdown / HTML Tags", comment: ""), pattern: "^(?:```|#{1,6}\\s|<[^>]+>$)")
  ]
}
