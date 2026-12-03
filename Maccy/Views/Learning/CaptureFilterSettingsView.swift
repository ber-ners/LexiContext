import SwiftUI

/// 兼容旧引用的捕获过滤设置入口，已整合至设置系统 V2「捕获」独立页面。
struct CaptureFilterSettingsView: View {
  var body: some View {
    CaptureSettingsPage()
  }
}

#Preview(NSLocalizedString("Capture Settings", comment: "")) {
  CaptureFilterSettingsView()
    .frame(width: 780, height: 620)
}
