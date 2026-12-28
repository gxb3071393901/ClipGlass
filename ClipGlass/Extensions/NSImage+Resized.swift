import AppKit.NSImage
import ImageIO

// Based on https://stackoverflow.com/questions/73062803/resizing-nsimage-keeping-aspect-ratio-reducing-the-image-size-while-trying-to-sc.
extension NSImage {
  /// Returns the pixel dimensions of the image.
  /// On Retina displays, this differs from `size` which returns logical points.
  var pixelSize: NSSize {
    if let bitmapRep = representations.first(where: { $0 is NSBitmapImageRep }) as? NSBitmapImageRep {
      return NSSize(width: CGFloat(bitmapRep.pixelsWide), height: CGFloat(bitmapRep.pixelsHigh))
    }
    // Fallback to logical size if no bitmap representation is available
    return size
  }

  /// Reads image pixel dimensions directly from the encoded header without
  /// decoding the full bitmap.
  static func pixelSize(from data: Data) -> NSSize? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
          let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
          width > 0, height > 0 else {
      return nil
    }
    if let orientation = properties[kCGImagePropertyOrientation] as? UInt32,
       (5...8).contains(orientation) {
      return NSSize(width: height, height: width)
    }
    return NSSize(width: width, height: height)
  }

  /// Decodes and downsamples encoded image data off the main thread via ImageIO,
  /// returning an `NSImage` backed by an eagerly rasterized `CGImage`.
  static func decodedImage(
    from data: Data,
    fitting maxPointSize: NSSize,
    scale: CGFloat = 2
  ) -> NSImage? {
    guard maxPointSize.width > 0, maxPointSize.height > 0 else {
      return NSImage(data: data)
    }

    if let source = CGImageSourceCreateWithData(data as CFData, nil),
       let pixelSize = pixelSize(from: data) {
      let maxPixelWidth = maxPointSize.width * max(scale, 1)
      let maxPixelHeight = maxPointSize.height * max(scale, 1)
      let ratio = min(maxPixelWidth / pixelSize.width, maxPixelHeight / pixelSize.height, 1)
      let targetMaxPixel = max(1, Int(ceil(max(pixelSize.width, pixelSize.height) * ratio)))

      let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: targetMaxPixel
      ]

      if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
        let pointSize = NSSize(
          width: CGFloat(cgImage.width) / max(scale, 1),
          height: CGFloat(cgImage.height) / max(scale, 1)
        )
        return NSImage(cgImage: cgImage, size: pointSize)
      }
    }

    return NSImage(data: data)?.resized(to: maxPointSize)
  }

  func resized(to newSize: NSSize) -> NSImage {
    guard size.width > 0, size.height > 0 else {
      return self
    }

    let ratioX = newSize.width / size.width
    let ratioY = newSize.height / size.height
    let ratio = ratioX < ratioY ? ratioX : ratioY
    let newHeight = size.height * ratio
    let newWidth = size.width * ratio
    let targetSize = NSSize(width: newWidth, height: newHeight)

    // Don't attempt to size up.
    if targetSize.height >= size.height {
      return self
    }

    return NSImage(size: targetSize, flipped: false) { destRect in
      if let context = NSGraphicsContext.current {
        context.imageInterpolation = .high
        self.draw(in: destRect, from: NSRect.zero, operation: .copy, fraction: 1)
      }

      return true
    }
  }
}
