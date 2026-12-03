import Foundation

/// 应用图标是按需加载的轻量对象，但每个实例可能持有一个文件描述符监听。
/// 使用 NSCache 限制常驻数量，超出上限时系统会在内存压力下自动回收。
class ApplicationImageCache {
  static let shared = ApplicationImageCache()

  /// 菜单栏应用通常只会同时展示少量来源应用；256 个足以覆盖历史弹出框且避免无界增长。
  private static let countLimit = 256

  private let fallback = ApplicationImage(bundleIdentifier: nil)
  private let cache = NSCache<NSString, ApplicationImage>()

  init() {
    cache.countLimit = Self.countLimit
  }

  func getImage(bundleIdentifier: String?) -> ApplicationImage {
    guard let bundleIdentifier = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
          !bundleIdentifier.isEmpty else {
      return fallback
    }

    let key = bundleIdentifier as NSString
    if let image = cache.object(forKey: key) {
      return image
    }

    let image = ApplicationImage(bundleIdentifier: bundleIdentifier)
    cache.setObject(image, forKey: key)

    return image
  }
}
