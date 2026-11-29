import AppKit
import KeyboardShortcuts
import SwiftUI

@MainActor
final class GlobalHotKey {
  typealias Handler = @MainActor () -> Void

  private let name: KeyboardShortcuts.Name
  private let handler: Handler

  init(name: KeyboardShortcuts.Name, handler: @escaping Handler) {
    self.name = name
    self.handler = handler
    KeyboardShortcuts.onKeyDown(for: name) { [weak self] in
      Task { @MainActor in
        self?.handler()
      }
    }
  }

  deinit {
    let shortcutName = name
    Task { @MainActor in
      KeyboardShortcuts.disable(shortcutName)
    }
  }
}
