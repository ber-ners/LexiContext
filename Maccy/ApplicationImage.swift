import Defaults
import SwiftUI

class ApplicationImage {
  fileprivate static let fallbackImage = NSImage(
    systemSymbolName: "questionmark.app.dashed",
    accessibilityDescription: nil
  )!
  private static let retryInterval: TimeInterval = 60 * 60

  nonisolated let bundleIdentifier: String?

  /// 图标状态同时被主线程的 `nsImage`、文件监听回调和非隔离的成本估算访问，统一加锁。
  private nonisolated let lock = NSLock()
  private nonisolated(unsafe) var storedImage: NSImage?
  private nonisolated(unsafe) var storedLastChecked: Date?
  private nonisolated(unsafe) var storedEventSource: (any DispatchSourceFileSystemObject)?

  private nonisolated var image: NSImage? {
    get { lock.lock(); defer { lock.unlock() }; return storedImage }
    set { lock.lock(); defer { lock.unlock() }; storedImage = newValue }
  }
  private nonisolated var lastChecked: Date? {
    get { lock.lock(); defer { lock.unlock() }; return storedLastChecked }
    set { lock.lock(); defer { lock.unlock() }; storedLastChecked = newValue }
  }
  private nonisolated var eventSource: (any DispatchSourceFileSystemObject)? {
    get { lock.lock(); defer { lock.unlock() }; return storedEventSource }
    set { lock.lock(); defer { lock.unlock() }; storedEventSource = newValue }
  }

  nonisolated init(bundleIdentifier: String?, image: NSImage? = nil) {
    self.bundleIdentifier = bundleIdentifier
    self.storedImage = image
  }

  /// 缓存淘汰或应用退出时关闭图标监听的文件描述符，避免长期累积内核句柄。
  deinit {
    eventSource?.cancel()
  }

  /// NSCache 成本估算：未加载时记 1，加载后按位图像素字节数计算。
  /// 不触发图标加载，避免为了计量成本反而分配大块内存。
  nonisolated var estimatedCacheCost: Int {
    guard let image else { return 1 }
    if let bitmap = image.representations.lazy.compactMap({ $0 as? NSBitmapImageRep }).first {
      return max(1, bitmap.pixelsWide * bitmap.pixelsHigh * 4)
    }
    let size = image.size
    return max(1, Int(size.width * size.height * 4))
  }

  var isFallback: Bool {
    nsImage === Self.fallbackImage
  }

  var nsImage: NSImage {
    guard let bundleIdentifier else {
      return Self.fallbackImage
    }

    if let image {
      return image
    }

    // The image has been queried before but since the application has been deleted.
    // Check from time to time if the application has returned.
    if let lastChecked,
      Date().timeIntervalSince(lastChecked) < Self.retryInterval {
      return Self.fallbackImage
    }
    lastChecked = .now

    if let appURL = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: bundleIdentifier
    ) {
      let img = NSWorkspace.shared.icon(forFile: appURL.path)
      image = img

      let descriptor = open(appURL.path, O_EVTONLY)
      // 0 也是合法描述符；漏掉它会让该监听永不释放。
      if descriptor >= 0 {
        let source = DispatchSource.makeFileSystemObjectSource(
          fileDescriptor: descriptor,
          eventMask: [.write, .delete],
          queue: .main
        )
        eventSource = source
        source.setEventHandler { [weak self] in
          MainActor.assumeIsolated {
            let event = source.data
            if event.contains(.delete) {
              source.cancel()
              self?.image = nil
              self?.lastChecked = nil
            } else if event.contains(.write) {
              self?.image = NSWorkspace.shared.icon(forFile: appURL.path)
            }
          }
        }
        source.setCancelHandler {
          close(descriptor)
        }
        source.resume()
      }

      return img
    }

    return Self.fallbackImage
  }
}
