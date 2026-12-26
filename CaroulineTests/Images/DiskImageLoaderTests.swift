//
//  DiskImageLoaderTests.swift
//  CaroulineTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Carouline

struct DiskImageLoaderTests {
    private let temporary = TemporaryDirectory("DiskImageLoaderTests")

    private var paths: ProjectPaths {
        ProjectPaths(root: temporary.url, temporary: temporary.url.appending(path: "tmp", directoryHint: .isDirectory))
    }

    @Test func decodesACopyNoLargerThanAsked() async throws {
        let projectID = UUID()
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 3000, pixelHeight: 2000)
        try FileManager.default.createDirectory(at: paths.imagesFolder(for: projectID), withIntermediateDirectories: true)
        try TestImages.writeJPEG(width: 3000, height: 2000, to: paths.imageFile(named: image.fileName, in: projectID))
        let loader = DiskImageLoader(paths: paths)
        let request = ImageRequest(projectID: projectID, image: image, displayedPixels: 400)

        let decoded = try #require(await loader.image(request))

        #expect(request.maxPixelSize == 512)
        #expect(max(decoded.width, decoded.height) == 512)
        #expect(loader.cachedImage(request) != nil)
    }

    @Test func reportsAMissingCopyAsNothing() async {
        let image = PlacedImage(assetIdentifier: "A/B", pixelWidth: 10, pixelHeight: 10)
        let loader = DiskImageLoader(paths: paths)

        #expect(await loader.image(ImageRequest(projectID: UUID(), image: image, displayedPixels: 100)) == nil)
    }

    /// A photo zoomed in its cell decodes no larger than a preset's cell copy, unless it's so long
    /// that filling the cell alone takes more, and its copy has it.
    @Test func capsAZoomedDecodeAtACellCopyOrWhatFillsTheCell() {
        let photo = PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 4000)
        let long = PlacedImage(assetIdentifier: nil, pixelWidth: 9000, pixelHeight: 1500)
        let copy = PlacedImage(assetIdentifier: nil, pixelWidth: 3072, pixelHeight: 1728)

        #expect(ImageRequest(projectID: UUID(), image: photo, displayedPixels: 5000, fillPixels: 2200).maxPixelSize == 3072)
        #expect(ImageRequest(projectID: UUID(), image: copy, displayedPixels: 3200, fillPixels: 3200).maxPixelSize == 3072)
        #expect(ImageRequest(projectID: UUID(), image: long, displayedPixels: 8800, fillPixels: 8800).maxPixelSize == 12_288)
        #expect(ImageRequest(projectID: UUID(), image: long, displayedPixels: 35_200, fillPixels: 8800).maxPixelSize == 12_288)
    }

    /// A panorama's cell is several slides wide, so its photo decodes as wide as it's shown, in
    /// steps of about half again.
    @Test func decodesAPanoramaAsWideAsItsCell() {
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 9000, pixelHeight: 1500)

        #expect(ImageRequest(projectID: UUID(), image: image, displayedPixels: 4950, fillPixels: 4950).maxPixelSize == 6144)
        #expect(ImageRequest(projectID: UUID(), image: image, displayedPixels: 9900, fillPixels: 4950).maxPixelSize == 6144)
        #expect(ImageRequest(projectID: UUID(), image: image, displayedPixels: 20_000, fillPixels: 20_000).maxPixelSize == 12_288)
    }
}
