import CollageKit
import Foundation
import Photos
import UIKit

/// The photo library, read only when the user asks for collages of the whole gallery. Nothing in it is ever changed.
/// These functions wait for their answer: call them away from the main thread.
enum Library {
    struct Item: Sendable {
        let id: String
        let taken, modified: Date?
        let width, height: Int
        let screenshot: Bool
    }
    private final class Box<T>: @unchecked Sendable { var value: T? }

    @concurrent static func authorize() async -> PHAuthorizationStatus { await PHPhotoLibrary.requestAuthorization(for: .readWrite) }

    /// Looking anything up before the user decided would make iOS ask for access by itself, at the wrong moment.
    private static var open: Bool { [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    /// The photos the user lets the app see, newest first. Hidden photos are not among them.
    static func list(since: Date?) -> [Item] {
        guard open else { return [] }
        let o = PHFetchOptions()
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        if let since { o.predicate = NSPredicate(format: "creationDate >= %@", since as NSDate) }
        let r = PHAsset.fetchAssets(with: .image, options: o)
        return (0..<r.count).map { i in
            let a = r.object(at: i)
            return Item(id: a.localIdentifier, taken: a.creationDate, modified: a.modificationDate, width: a.pixelWidth, height: a.pixelHeight,
                        screenshot: a.mediaSubtypes.contains(.photoScreenshot))
        }
    }
    private static func find(_ id: String) -> PHAsset? { open ? PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject : nil }

    static func image(_ id: String, side: Int) -> CGImage? {
        guard let a = find(id) else { return nil }
        let o = PHImageRequestOptions()
        o.isSynchronous = true; o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .exact
        let k = min(1, Double(side) / Double(max(1, max(a.pixelWidth, a.pixelHeight))))
        let size = CGSize(width: (Double(a.pixelWidth) * k).rounded(), height: (Double(a.pixelHeight) * k).rounded())
        let got = Box<UIImage>()
        PHImageManager.default().requestImage(for: a, targetSize: size, contentMode: .aspectFit, options: o) { img, _ in got.value = img }
        guard let img = got.value else { return nil }
        if img.imageOrientation == .up { return img.cgImage }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }

    /// Copies a project's library photos into the app, so that it no longer depends on the library. Photos that cannot be
    /// read now stay linked. Returns the project and how many are still linked.
    static func adopt(_ p: Project) -> (Project, left: Int) {
        var p = p, left = 0
        for a in p.assets.values where a.isLinked {
            autoreleasepool {
                if let img = AssetStore.load(a.file, side: AssetStore.longSide), let file = try? AssetStore.keep(img) {
                    p.relink(a.id, file: file, width: img.width, height: img.height)
                } else { left += 1 }
            }
        }
        return (p, left)
    }

    /// Measures one photo from a small picture of it. The result is kept, so that the next scan is quick.
    static func measure(_ i: Item) -> Asset? {
        autoreleasepool {
            var info: PhotoInfo
            if let known = ScanCache.read(i) { info = known } else {
                guard let img = image(i.id, side: 640) else { return nil }
                info = Analyzer.analyze(img)
                ScanCache.write(i, info)
            }
            info.taken = i.taken
            info.screenshot = i.screenshot
            let name = i.taken.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Photo"
            return Asset(id: i.id, file: Asset.linkedMark + i.id, name: name, width: i.width, height: i.height, info: info)
        }
    }
}

/// What was measured in library photos, one small file each, in Caches.
enum ScanCache {
    /// Change the number when the measuring changes.
    static let folder: URL = {
        let u = URL.cachesDirectory.appending(path: "Scan-1", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }()
    private struct Entry: Codable { var modified: Date?; var info: PhotoInfo; var print, thumb: Data }

    private static func url(_ i: Library.Item) -> URL { folder.appending(path: i.id.replacingOccurrences(of: "/", with: "_") + ".plist") }
    private static func bytes(_ f: [Float]) -> Data { f.withUnsafeBytes { Data($0) } }
    private static func floats(_ d: Data) -> [Float] { d.withUnsafeBytes { b in (0..<d.count / 4).map { b.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) } } }

    static func read(_ i: Library.Item) -> PhotoInfo? {
        guard let d = try? Data(contentsOf: url(i)), let e = try? PropertyListDecoder().decode(Entry.self, from: d), e.modified == i.modified else { return nil }
        var info = e.info
        info.print = floats(e.print); info.thumb = floats(e.thumb)
        return info
    }
    static func write(_ i: Library.Item, _ info: PhotoInfo) {
        var e = Entry(modified: i.modified, info: info, print: bytes(info.print), thumb: bytes(info.thumb))
        e.info.print = []; e.info.thumb = []
        let enc = PropertyListEncoder()
        enc.outputFormat = .binary
        try? enc.encode(e).write(to: url(i), options: [.atomic, .completeFileProtection])
    }
}
