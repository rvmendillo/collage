import CollageKit
import CoreGraphics
import ImageIO
import Photos
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import CollageApp

/// Images are drawn here. No photo is in the repository.
private func image(_ w: Int, _ h: Int, clear: Bool = false, _ draw: (CGContext) -> Void) -> CGImage {
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: (clear ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)!
    draw(c)
    return c.makeImage()!
}
/// Red on the left half, blue on the right half.
private func halves(_ w: Int, _ h: Int) -> CGImage {
    image(w, h) { c in
        c.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w / 2, height: h))
        c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); c.fill(CGRect(x: w / 2, y: 0, width: w - w / 2, height: h))
    }
}
private func plain(_ r: Double, _ g: Double, _ b: Double) -> CGImage {
    image(600, 600) { $0.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1)); $0.fill(CGRect(x: 0, y: 0, width: 600, height: 600)) }
}
private func file(_ img: CGImage, _ type: UTType, _ props: [CFString: Any] = [:]) -> Data {
    let d = NSMutableData()
    let dst = CGImageDestinationCreateWithData(d, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dst, img, props as CFDictionary)
    precondition(CGImageDestinationFinalize(dst))
    return d as Data
}
private struct Bitmap {
    let bytes: [UInt8], width: Int, height: Int
    init(_ img: CGImage) { let p = AssetStore.pixels(img, 100_000)!; bytes = p.bytes; width = p.width; height = p.height }
    subscript(x: Int, y: Int) -> [Int] { let i = (y * width + x) * 4; return (0..<3).map { Int(bytes[i + $0]) } }
}
private func near(_ a: [Int], _ b: [Int], _ by: Int = 12) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) <= by } }
private func decode(_ d: Data) -> CGImage { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(d as CFData, nil)!, 0, nil)! }
private func props(_ d: Data) -> [CFString: Any] { CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithData(d as CFData, nil)!, 0, nil) as! [CFString: Any] }

@Suite struct ImportTests {
    @Test(arguments: [UTType.jpeg, .png, .heic]) func readsEachFormat(_ t: UTType) throws {
        let a = try AssetStore.ingest(file(halves(800, 600), t), name: "x")
        #expect(a.width == 800 && a.height == 600 && a.file.hasSuffix(".jpg"))
        let b = Bitmap(try #require(AssetStore.load(a.file, side: 800)))
        #expect(near(b[100, 300], [255, 0, 0], 25) && near(b[700, 300], [0, 0, 255], 25))
    }
    @Test func turnsPhotosUpright() throws {
        // orientation 6: the camera was turned, so the left of the file is the top of the photo
        let a = try AssetStore.ingest(file(halves(800, 600), .jpeg, [kCGImagePropertyOrientation: 6]), name: "x")
        #expect(a.width == 600 && a.height == 800)
        let b = Bitmap(try #require(AssetStore.load(a.file, side: 800)))
        #expect(near(b[300, 100], [255, 0, 0], 25) && near(b[300, 700], [0, 0, 255], 25))
    }
    @Test func keepsTheDateButNotThePlace() throws {
        let d = file(halves(800, 600), .jpeg, [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:05:01 10:20:30"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 11.9, kCGImagePropertyGPSLatitudeRef: "N"],
        ])
        #expect(props(d)[kCGImagePropertyGPSDictionary] != nil, "the test photo has a place")
        let a = try AssetStore.ingest(d, name: "x")
        #expect(a.info.taken != nil)
        let kept = props(try Data(contentsOf: AssetStore.url(a.file)))
        #expect(kept[kCGImagePropertyGPSDictionary] == nil)
        #expect((kept[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal] == nil)
    }
    @Test func aLogoKeepsItsClearPixels() throws {
        let logo = image(600, 300, clear: true) { $0.setFillColor(CGColor(srgbRed: 0, green: 0.8, blue: 0.9, alpha: 1)); $0.fillEllipse(in: CGRect(x: 100, y: 50, width: 400, height: 200)) }
        #expect(try AssetStore.ingest(file(logo, .png), name: "logo").isLogo)
    }
    @Test @MainActor func oneBadFileDoesNotStopTheOthers() async throws {
        let good = file(halves(700, 700), .jpeg)
        let job = ImportJob()
        let a = await job.run([
            Incoming(name: "one") { good }, Incoming(name: "bad") { Data("not an image".utf8) },
            Incoming(name: "gone") { throw ImportError.noData }, Incoming(name: "two") { good },
        ])
        #expect(a.map(\.name) == ["one", "two"], "in the order picked")
        #expect(job.failures.map(\.item.name) == ["bad", "gone"] && job.failures.allSatisfy { !$0.reason.isEmpty })
        #expect(!job.running)
    }
    @Test @MainActor func readsAFileFromAnAddress() async throws {
        let u = URL.temporaryDirectory.appending(path: "a photo é.heic")
        try file(halves(700, 500), .heic).write(to: u)
        let a = await ImportJob().run([ImportJob.item(u)])
        #expect(a.first?.name == "a photo é.heic" && a.first?.width == 700)
    }
}

@Suite struct RenderTests {
    func project(_ frame: String, _ pictures: [CGImage]) throws -> Project {
        var p = Project(name: "t", size: CanvasSize("t", 600, 750), root: Collage(frame: frame))
        p.add(try pictures.map { try AssetStore.ingest(file($0, .png), name: "x") })
        return p
    }
    @Test func exportHasTheExactSizeAndWhiteInlineBorders() throws {
        let p = try project("columns-2", [plain(1, 0, 0), plain(0, 0, 1)])
        let d = try Renderer.export(p, scale: 2, png: true), b = Bitmap(decode(d))
        #expect(b.width == 1200 && b.height == 1500)
        #expect(near(b[600, 700], [255, 255, 255]), "the border between the photos")
        #expect(near(b[0, 0], [255, 0, 0]) && near(b[1199, 1499], [0, 0, 255]), "no border on the canvas edge")
        #expect(props(d)[kCGImagePropertyGPSDictionary] == nil)
        let j = try Renderer.export(p, scale: 1, png: false)
        #expect(decode(j).width == 600 && decode(j).height == 750)
    }
    @Test func noLineShowsWhenTheBorderIsOff() throws {
        var p = try project("diagonal-3", [plain(1, 0, 0), plain(1, 0, 0), plain(1, 0, 0)])
        var s = Style(); s.border = 0
        p.setStyle([], s)
        let b = Bitmap(decode(try Renderer.export(p, scale: 1, png: true)))
        var pale = 0
        for y in 0..<b.height { for x in 0..<b.width where b[x, y][1] > 20 { pale += 1 } }
        #expect(pale == 0)
    }
    @Test func roundCornersShowTheBorderColor() throws {
        var p = try project("grid-4", (0..<4).map { _ in plain(1, 0, 0) })
        var s = Style(); s.radius = 0.08; s.color = RGBA(0, 1, 0)
        p.setStyle([], s)
        let b = Bitmap(decode(try Renderer.export(p, scale: 1, png: true)))
        #expect(near(b[1, 1], [0, 255, 0]) && near(b[150, 180], [255, 0, 0]) && near(b[300, 375], [0, 255, 0]))
    }
    /// Every frame, as the preview draws it and as the export draws it.
    @Test(arguments: ["skew-6", "arcs-4", "barrel-6", "hexagons-3", "pyramid-3", "larger-2x2"]) @MainActor
    func previewMatchesExport(_ frame: String) async throws {
        var p = try project(frame, (0..<6).map { Samples.picture($0)! })
        if frame.hasPrefix("larger") { try p.nest([1], frame: "slashes-3") }
        p.look = Look(scope: .all, source: .preset(.warm), strength: 1)
        let bank = ImageBank(side: 1400)
        await bank.load(p, for: UUID())
        let pics = bank.images(p)
        let seen = image(600, 750) { c in
            c.translateBy(x: 0, y: 750); c.scaleBy(x: 1, y: -1)
            Renderer.draw(CollageScene(p, width: 600, height: 750), in: c, placeholders: false) { s, _, _ in pics[s]?.cg }
        }
        let a = Bitmap(seen), b = Bitmap(decode(try Renderer.export(p, scale: 1, png: true)))
        var sum = 0
        for i in a.bytes.indices { sum += abs(Int(a.bytes[i]) - Int(b.bytes[i])) }
        #expect(Double(sum) / Double(a.bytes.count) < 2.5, "mean difference per channel, of 255")
    }
    @Test func theColorSchemeChangesPhotosAndNotBorders() throws {
        var p = try project("columns-2", [plain(0.4, 0.5, 0.6), plain(0.6, 0.5, 0.4)])
        func gap(_ p: Project) throws -> (Int, [Int]) {
            let b = Bitmap(decode(try Renderer.export(p, scale: 1, png: true))), l = b[100, 300], r = b[500, 300]
            return (zip(l, r).reduce(0) { $0 + abs($1.0 - $1.1) }, b[300, 300])
        }
        let before = try gap(p)
        p.look = Look(scope: .all, strength: 1)
        let after = try gap(p)
        #expect(after.0 < before.0 / 2, "the photos are closer to each other")
        #expect(near(after.1, [255, 255, 255], 2))
    }
    @Test func aMissingPhotoStopsTheExport() throws {
        let p = try project("columns-2", [plain(1, 0, 0), plain(0, 0, 1)])
        try FileManager.default.removeItem(at: AssetStore.url(p.files.first!))
        #expect(throws: ExportError.self) { try Renderer.export(p, scale: 1, png: false) }
    }
}

@Suite @MainActor struct ThemeTests {
    /// Buttons are drawn in this color. An alpha of "1" in the asset file means 1 of 255.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func theAccentColorCanBeSeen(_ style: UIUserInterfaceStyle) throws {
        let c = try #require(UIColor(named: "AccentColor")).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        #expect(c.cgColor.alpha == 1)
    }
    @Test func theBrandIsInTheApp() throws {
        for name in ["BrandSky", "BrandSun"] { #expect(try #require(UIColor(named: name)).cgColor.alpha == 1) }
        // the launch screen stays blank, without an error, when it names a picture that is not there
        let launch = try #require(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        #expect(UIImage(named: try #require(launch["UIImageName"] as? String)) != nil)
    }
}

@Suite struct ScanTests {
    @Test func remembersWhatItMeasured() {
        let i = Library.Item(id: UUID().uuidString + "/L0/001", taken: nil, modified: Date(timeIntervalSince1970: 5), width: 9, height: 9, screenshot: false)
        var info = PhotoInfo()
        info.print = [0.5, -1.25, 3]; info.thumb = [1, 2]; info.faces = [Box(0.1, 0.2, 0.3, 0.4)]; info.hash = .max
        #expect(ScanCache.read(i) == nil)
        ScanCache.write(i, info)
        #expect(ScanCache.read(i) == info)
        let edited = Library.Item(id: i.id, taken: nil, modified: Date(timeIntervalSince1970: 6), width: 9, height: 9, screenshot: false)
        #expect(ScanCache.read(edited) == nil, "an edited photo is measured again")
    }
    @Test func aPhotoThatLeftTheLibraryStaysLinked() {
        let gone = Asset(id: "g", file: Asset.linkedMark + "none/L0/001", name: "g", width: 9, height: 9, info: PhotoInfo())
        var p = Project(name: "t", root: Collage(frame: "single"))
        p.add([gone])
        let (q, left) = Library.adopt(p)
        #expect(left == 1 && q == p)
        #expect(Library.list(since: nil).isEmpty)
        #expect(PHPhotoLibrary.authorizationStatus(for: .readWrite) == .notDetermined, "only the whole gallery mode asks")
    }
}

@Suite @MainActor struct StoreTests {
    @Test func savesReopensAndCopies() throws {
        let f = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let s = ProjectStore(folder: f, clean: false)
        var p = Project(name: s.freshName(), root: Collage(frame: "arcs-4"))
        p.look.scope = .each
        s.save(p)
        #expect(s.freshName() == "Collage 2")
        s.duplicate(p.id)
        let again = ProjectStore(folder: f, clean: false)
        #expect(again.projects.count == 2 && again.project(p.id)?.root == p.root && again.project(p.id)?.look == p.look)
        again.delete(p.id)
        #expect(ProjectStore(folder: f, clean: false).projects.count == 1)
    }
    @Test func aBrokenFileIsKeptAndCounted() throws {
        let f = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        let bad = f.appending(path: "bad.json")
        try Data("{".utf8).write(to: bad)
        #expect(ProjectStore(folder: f, clean: false).unreadable == 1 && FileManager.default.fileExists(atPath: bad.path))
    }
    @Test func undoAndRedo() throws {
        var p = Project(name: "t", root: Collage(frame: "grid-4"))
        p.add((0..<4).map { Asset(id: "a\($0)", file: "a\($0).jpg", name: "a", width: 900, height: 1200, info: PhotoInfo()) })
        var saves = 0
        let m = EditorModel(p) { _ in saves += 1 }
        m.tap([0]); m.swapping = true; m.tap([3])
        #expect(m.project.root.assets == ["a3", "a1", "a2", "a0"] && m.selection == [3])
        for z in [1.2, 1.6, 2.0] { m.live { $0.setPlacement([0], Placement(zoom: z)) } }
        m.settle()
        #expect(m.placement([0])?.zoom == 2 && m.undos.count == 2, "one undo for the whole pinch")
        m.undo(); #expect(m.placement([0])?.zoom == 1)
        m.undo(); #expect(m.project == p)
        m.redo(); m.redo(); #expect(m.placement([0])?.zoom == 2)
        #expect(saves == 6)
    }
}
