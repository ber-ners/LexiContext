import AppKit
import SwiftUI

@main
struct LexiContextApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  @State private var hiddenMenu: Bool = false

  init() {
    NSScrollView.suppressAllScrollbarsGlobally()
  }

  var body: some Scene {
    MenuBarExtra("", isInserted: $hiddenMenu) {
      EmptyView()
    }
  }
}
