import AppKit
import SwiftHEXColors

class ColorImage {
  private static let cache: NSCache<NSString, NSImage> = {
    let cache = NSCache<NSString, NSImage>()
    cache.countLimit = 256
    return cache
  }()

  private static let swatchSize = NSSize(width: 12, height: 12)

  static func from(_ colorHex: String) -> NSImage? {
    let key = colorHex as NSString
    if let cached = cache.object(forKey: key) {
      return cached
    }

    guard let color = NSColor(hexString: colorHex) else {
      return nil
    }

    let size = swatchSize
    let image = NSImage(size: size, flipped: false) { rect in
      color.drawSwatch(in: rect)
      return true
    }
    cache.setObject(image, forKey: key)
    return image
  }
}
