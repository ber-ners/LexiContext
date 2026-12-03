import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  nonisolated static let isTesting = CommandLine.arguments.contains("enable-testing")

  private var statusItem: NSStatusItem!
  /// 首次展示菜单栏面板时才构建，避免启动阶段创建 SwiftUI 视图树与学习数据库。
  private var popover: NSPopover?
  private var mainWindow: NSWindow?
  private var navigationModel = MainWindowNavigationModel()

  private var captureHotKey: GlobalHotKey?
  private var openWindowHotKey: GlobalHotKey?
  private var statusItemVisibilityObserver: NSKeyValueObservation?

  func applicationWillFinishLaunching(_ notification: Notification) {
    NSScrollView.suppressAllScrollbarsGlobally()
    SettingsMigrationV2.migrateIfNeeded()
    setupSettingsShortcut()

    #if DEBUG
    if Storage.isPreview {
      return
    }
    if Self.isTesting {
      UserDefaults.standard.removePersistentDomain(forName: Defaults.Keys.testingSuiteName)
    }
    #endif

    setupStatusItem()
    if !Self.isTesting {
      setupHotKeys()
      CaptureCoordinator.shared.start()
      StudyTimeTracker.shared.startBackend()

      Task {
        for await _ in Defaults.updates(.clipboardCheckInterval, initial: false) {
          Clipboard.shared.restart()
        }
      }
    }

    #if DEBUG
    if Self.isTesting && CommandLine.arguments.contains("enable-study-time-preview") {
      StudyTimeTracker.shared.startBackend()
    }
    #endif

    Task {
      for await paused in Defaults.updates(.ignoreEvents) {
        statusItem.button?.appearsDisabled = paused
        updateStatusItemIcon(isPaused: paused)
      }
    }

    Task {
      for await visible in Defaults.updates(.showInStatusBar) {
        statusItem.isVisible = visible
      }
    }

    Task {
      for await style in Defaults.updates(.learningVisualStyle) {
        let appearance = Self.windowAppearance(for: style)
        mainWindow?.appearance = appearance
        popover?.appearance = appearance
      }
    }

    observeTransientCaptureFeedback()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    #if DEBUG
    if Storage.isPreview || Self.isTesting {
      return
    }
    #endif
    Notifier.authorize()
    Task { @MainActor in
      await LearningRepository.shared.reconcilePendingLexiconOperations()
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    openMainWindow(section: .vocabulary)
    return true
  }

  // MARK: - Setup

  private func setupStatusItem() {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.behavior = .removalAllowed
    statusItem.button?.action = #selector(handleStatusItemClick)
    statusItem.button?.target = self
    statusItem.button?.imagePosition = .imageLeft
    updateStatusItemIcon(isPaused: Defaults[.ignoreEvents])
    statusItem.button?.setAccessibilityLabel("RiC – Silent English Learning Assistant")

    statusItemVisibilityObserver = statusItem.observe(\.isVisible, options: .new) { _, change in
      Task { @MainActor in
        if let newValue = change.newValue, Defaults[.showInStatusBar] != newValue {
          Defaults[.showInStatusBar] = newValue
        }
      }
    }
  }

  private func ensurePopover() {
    guard popover == nil else { return }
    let panel = NSPopover()
    panel.behavior = .transient
    panel.animates = true
    panel.delegate = self
    panel.appearance = Self.windowAppearance(for: Defaults[.learningVisualStyle])
    panel.contentViewController = NSHostingController(
      rootView: MenuBarPopoverView(
        onOpenMainWindow: { [weak self] in
          self?.popover?.performClose(nil)
          self?.openMainWindow(section: .vocabulary)
        },
        onOpenReview: { [weak self] in
          self?.popover?.performClose(nil)
          self?.openMainWindow(section: .review)
        },
        onOpenLexicons: { [weak self] in
          self?.popover?.performClose(nil)
          self?.openMainWindow(section: .lexicons)
        },
        onOpenPreferences: { [weak self] in
          self?.popover?.performClose(nil)
          self?.openMainWindow(section: .settings)
        },
        onSelectVocabulary: { [weak self] vocabId in
          self?.popover?.performClose(nil)
          self?.openMainWindow(section: .vocabulary, vocabularyId: vocabId)
        },
        onQuit: {
          NSApp.terminate(nil)
        }
      )
    )
    popover = panel
  }

  private func setupHotKeys() {
    captureHotKey = GlobalHotKey(name: .captureSelection) {
      CaptureCoordinator.shared.triggerActiveSelectionCapture()
    }
    openWindowHotKey = GlobalHotKey(name: .openLearningWindow) { [weak self] in
      self?.openMainWindow(section: .vocabulary)
    }
  }

  /// 纯菜单栏（LSUIElement）应用没有可见主菜单，但仍用标准主菜单项承载 `⌘,`。
  /// 本地事件监听作为 SwiftUI / AppKit 在后续接管主菜单时的兜底，两者都走同一个幂等入口。
  private func setupSettingsShortcut() {
    let mainMenu = NSMenu()
    let appMenuItem = NSMenuItem()
    appMenuItem.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "RiC"
    let appMenu = NSMenu()
    let settingsItem = NSMenuItem(
      title: NSLocalizedString("Settings…", comment: ""),
      action: #selector(openSettings(_:)),
      keyEquivalent: ","
    )
    settingsItem.keyEquivalentModifierMask = .command
    settingsItem.target = self
    appMenu.addItem(settingsItem)
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)
    NSApp.mainMenu = mainMenu

    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard event.modifierFlags.contains(.command),
            event.characters(byApplyingModifiers: []) == "," else { return event }
      Task { @MainActor in self?.openMainWindow(section: .settings) }
      return nil
    }
  }

  @objc
  private func openSettings(_ sender: Any?) {
    openMainWindow(section: .settings)
  }

  private func updateStatusItemIcon(isPaused: Bool, highlight: Bool = false) {
    let symbolName: String
    if highlight {
      symbolName = "checkmark.circle.fill"
    } else if isPaused {
      symbolName = "book.closed"
    } else {
      symbolName = "book"
    }
    let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "RiC")
    image?.isTemplate = true
    statusItem.button?.image = image
  }

  private func observeTransientCaptureFeedback() {
    _ = withObservationTracking {
      CaptureCoordinator.shared.isShowingTransientFeedback
    } onChange: { [weak self] in
      Task { @MainActor [weak self] in
        guard let self else { return }
        let showing = CaptureCoordinator.shared.isShowingTransientFeedback
        self.updateStatusItemIcon(isPaused: Defaults[.ignoreEvents], highlight: showing)
        self.observeTransientCaptureFeedback()
      }
    }
  }

  @objc
  private func handleStatusItemClick() {
    let modifierFlags = (NSApp.currentEvent?.modifierFlags ?? [])
      .union(NSEvent.modifierFlags)
      .intersection(.deviceIndependentFlagsMask)

    // Option + 点击快速暂停/恢复捕获
    if modifierFlags.contains(.option) {
      Defaults[.ignoreEvents].toggle()
      return
    }

    guard let button = statusItem.button else { return }
    ensurePopover()
    guard let popover else { return }
    if popover.isShown {
      popover.performClose(nil)
    } else {
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
      popover.contentViewController?.view.window?.makeKey()
    }
  }

  func openMainWindow(section: MainNavigationSection, vocabularyId: UUID? = nil) {
    navigationModel.selectedSection = section
    if let vocabularyId {
      navigationModel.selectedVocabularyId = vocabularyId
    }

    if let existing = mainWindow {
      NSApp.setActivationPolicy(.regular)
      existing.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
      return
    }

    let rootView = MainLearningWindowContainer(model: navigationModel)
    let hostingController = NSHostingController(rootView: rootView)
    let window = NSWindow(contentViewController: hostingController)
    window.title = "RiC"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isOpaque = true
    window.appearance = Self.windowAppearance(for: Defaults[.learningVisualStyle])
    window.isMovableByWindowBackground = false
    window.setContentSize(NSSize(width: 1200, height: 760))
    window.minSize = NSSize(width: 980, height: 640)
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    window.center()
    window.isReleasedWhenClosed = false
    window.delegate = self

    mainWindow = window
    NSApp.setActivationPolicy(.regular)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  private static func windowAppearance(for style: LearningVisualStyle) -> NSAppearance? {
    NSAppearance(named: style.isDarkCanvas ? .darkAqua : .aqua)
  }
}

extension AppDelegate {
  func popoverDidClose(_ notification: Notification) {
    // 面板隐藏后释放整棵 SwiftUI 视图树及其查词/统计缓存，回到纯菜单栏的常驻内存基线。
    guard (notification.object as? NSPopover) === popover else { return }
    popover?.contentViewController = nil
    popover = nil
  }
}

extension AppDelegate: NSWindowDelegate {
  func windowWillClose(_ notification: Notification) {
    // 关闭主窗口后释放整棵主窗口视图树并恢复纯菜单栏静默模式，显著降低常驻内存
    if (notification.object as? NSWindow) === mainWindow {
      StudyTimeTracker.shared.setMainWindowActiveSection(nil)
      mainWindow?.delegate = nil
      mainWindow?.contentViewController = nil
      mainWindow = nil
      NSApp.setActivationPolicy(.accessory)
    }
  }
}

@MainActor
@Observable
final class MainWindowNavigationModel {
  var selectedSection: MainNavigationSection = .vocabulary
  var selectedVocabularyId: UUID? = nil
}

private struct MainLearningWindowContainer: View {
  @Bindable var model: MainWindowNavigationModel

  var body: some View {
    MainLearningWindowView(
      selectedSection: $model.selectedSection,
      selectedVocabularyId: $model.selectedVocabularyId
    )
  }
}
