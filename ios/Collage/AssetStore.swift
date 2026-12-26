import CollageKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImportError: LocalizedError {
    case unreadable, noData
    var errorDescription: String? {
        switch self {
        case .unreadable: "This file is not an image the app can read."
        case .noData: "The photo could not be loaded. If it is in iCloud, check the connection."
        }
    }
}

/// The app's own copies of imported photos, one file each, in Application Support.
enum AssetStore {
    static let longSide = 3072

    static let folder: URL = {
        let u = URL.applicationSupportDirectory.appending(path: "Photos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    static func url(_ file: String) -> URL { folder.appending(path: file) }

    /// Reads an image file, turns it upright, measures it and keeps a copy without its metadata.
    static func ingest(_ data: Data, name: String) throws -> Asset {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0,
              let img = thumbnail(src, longSide) else { throw ImportError.unreadable }
        var info = Analyzer.analyze(img)
        details(src, into: &info)
        return Asset(id: UUID().uuidString, file: try keep(img), name: name, width: img.width, height: img.height, info: info)
    }
    /// Writes the app's own copy of an image and returns its file name.
    static func keep(_ img: CGImage) throws -> String {
        let clear = hasClearPixels(img)
        let file = UUID().uuidString + (clear ? ".png" : ".jpg")
        try encode(img, png: clear, quality: 0.92).write(to: url(file), options: [.atomic, .completeFileProtection])
        return file
    }

    static func load(_ file: String, side: Int) -> CGImage? {
        if file.hasPrefix(Asset.linkedMark) { return Library.image(String(file.dropFirst(Asset.linkedMark.count)), side: side) }
        guard let src = CGImageSourceCreateWithURL(url(file) as CFURL, nil) else { return nil }
        return thumbnail(src, side)
    }

    static func thumbnail(_ src: CGImageSource, _ side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(src, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // upright, whatever the EXIF rotation
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    /// A new file with the pixels only: no location, camera or date.
    static func encode(_ img: CGImage, png: Bool, quality: Double) throws -> Data {
        let out = NSMutableData()
        guard let dst = CGImageDestinationCreateWithData(out, (png ? UTType.png : .jpeg).identifier as CFString, 1, nil) else { throw ImportError.unreadable }
        CGImageDestinationAddImage(dst, img, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dst) else { throw ImportError.unreadable }
        return out as Data
    }

    /// Removes files that no project uses.
    static func clean(keeping used: Set<String>) {
        for u in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !used.contains(u.lastPathComponent) {
            try? FileManager.default.removeItem(at: u)
        }
    }

    private static func details(_ src: CGImageSource, into info: inout PhotoInfo) {
        guard let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return }
        let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        if let s = (exif[kCGImagePropertyExifDateTimeOriginal] ?? tiff[kCGImagePropertyTIFFDateTime]) as? String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy:MM:dd HH:mm:ss"
            info.taken = f.date(from: s)
        }
        info.screenshot = (exif[kCGImagePropertyExifUserComment] as? String)?.localizedCaseInsensitiveContains("screenshot") ?? false
    }

    /// Whether any pixel is see-through (a logo), looked for at a small size.
    private static func hasClearPixels(_ img: CGImage) -> Bool {
        switch img.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        guard let px = pixels(img, 64) else { return false }
        return stride(from: 3, to: px.bytes.count, by: 4).contains { px.bytes[$0] < 250 }
    }

    /// RGBA bytes in sRGB, rows from the top, at most `side` long.
    static func pixels(_ img: CGImage, _ side: Int) -> (bytes: [UInt8], width: Int, height: Int)? {
        let k = min(1, Double(side) / Double(max(img.width, img.height)))
        let w = max(1, Int(Double(img.width) * k)), h = max(1, Int(Double(img.height) * k))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let done = bytes.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .medium
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return done ? (bytes, w, h) : nil
    }
}
