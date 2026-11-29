import KeyboardShortcuts

extension KeyboardShortcuts.Name {
  /// 主动静默划词捕获快捷键（默认 ⌘⇧L）
  static let captureSelection = Self("captureSelection", initial: Shortcut(.l, modifiers: [.command, .shift]))
  /// 打开主学习窗口快捷键（默认 ⌘⇧E）
  static let openLearningWindow = Self("openLearningWindow", initial: Shortcut(.e, modifiers: [.command, .shift]))
}
