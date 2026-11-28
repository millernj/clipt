import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import ClipCore

@Suite struct ImageTests {
    @Test func storesTIFFAsPNG() async throws {
        let f = try Fixture()
        let tiff = try makeImage(width: 4, height: 3, type: .tiff)

        guard case .captured(let id) = try await f.history.ingest(PasteboardSnapshot(
            representations: [.tiff: tiff], sourceBundleID: "com.apple.Preview"))
        else { Issue.record("not captured"); return }

        let payload = try await f.history.pasteboardPayload(for: id, plainText: false)
        #expect(payload[.tiff] == nil)
        let png = try #require(payload[.png])
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect((image.width, image.height) == (4, 3))
    }

    @Test func storesImagesAndLargeDataAsFilesOnDisk() async throws {
        let f = try Fixture()
        let png = try makeImage(width: 2, height: 2, type: .png)
        let large = String(repeating: "x", count: 300 * 1024)

        let imageID = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [.png: png], sourceBundleID: nil)).capturedID)
        let textID = try #require(try await f.history.ingest(.text(large)).capturedID)
        _ = try await f.capture("small text stays in the database")

        #expect(try f.blobFiles().count == 2)
        #expect(try await f.history.pasteboardPayload(for: imageID, plainText: false)[.png] == png)
        #expect(try await f.history.pasteboardPayload(for: textID, plainText: false)[.string] == Data(large.utf8))
    }
}

/// Encodes a solid-color test image in the given format.
func makeImage(width: Int, height: Int, type: UTType) throws -> Data {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try #require(context.makeImage())
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}
