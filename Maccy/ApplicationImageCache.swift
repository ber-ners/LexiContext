import Foundation

/// 应用图标按需加载；每个实例首次访问 `nsImage` 时会持有一个文件描述符监听。
/// 缓存同时限制实例数量与估算像素内存，并保证同一 bundleId 只创建一个实例，
/// 避免长期驻留的菜单栏进程累积图标与内核句柄。
final class ApplicationImageCache: @unchecked Sendable {
  static let shared = ApplicationImageCache()

  /// 菜单栏应用通常只会同时展示少量来源应用；128 个足以覆盖历史弹出框。
  private static let countLimit = 128

  /// 与数量上限共同生效，先达到者触发回收，防止大尺寸图标占满内存。
  private static let costLimit = 64 * 1024 * 1024

  /// NSCache 不是 Sendable，但所有访问都经下面的锁保护。
  private nonisolated let fallback = ApplicationImage(bundleIdentifier: nil)
  private nonisolated(unsafe) let cache = NSCache<NSString, ApplicationImage>()

  /// NSCache 本身线程安全，但“查询未命中 → 创建 → 写入”需要串行化，
  /// 否则并发访问会为同一 bundleId 创建多个实例并各自打开图标监听。
  private nonisolated let lock = NSLock()

  init() {
    cache.countLimit = Self.countLimit
    cache.totalCostLimit = Self.costLimit
  }

  nonisolated func getImage(bundleIdentifier: String?) -> ApplicationImage {
    guard let bundleIdentifier = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
          !bundleIdentifier.isEmpty else {
      return fallback
    }

    let key = bundleIdentifier as NSString
    lock.lock()
    defer { lock.unlock() }

    let image: ApplicationImage
    if let cached = cache.object(forKey: key) {
      image = cached
    } else {
      image = ApplicationImage(bundleIdentifier: bundleIdentifier)
    }
    // 图标可能是惰性加载的；每次访问都用当前估算成本重新登记，
    // 让 NSCache 在大图标加载后按内存占用而不是对象数量回收。
    cache.setObject(image, forKey: key, cost: image.estimatedCacheCost)

    return image
  }
}
