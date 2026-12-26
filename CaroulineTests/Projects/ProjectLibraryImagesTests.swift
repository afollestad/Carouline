//
//  ProjectLibraryImagesTests.swift
//  CaroulineTests
//

import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import Carouline

@MainActor
struct ProjectLibraryImagesTests {
    private let temporary = TemporaryDirectory("ProjectLibraryImagesTests")

    private var paths: ProjectPaths {
        ProjectPaths(
            root: temporary.url.appending(path: "Support", directoryHint: .isDirectory),
            temporary: temporary.url.appending(path: "tmp", directoryHint: .isDirectory)
        )
    }

    /// A library with one portrait project of one slide in `layout`, and the first cell's address.
    private func makeLibrary(layout: SlideLayout = .twoColumns) async throws -> (ProjectLibrary, CellAddress) {
        let library = ProjectLibrary(store: ProjectStore(paths: paths))
        await library.load()
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(layout, to: projectID))
        return (library, CellAddress(projectID: projectID, slideID: slideID, index: 0))
    }

    /// A picked photo's file, as the picker leaves one for the import.
    private func pickedPhoto(width: Int = 1200, height: Int = 800) throws -> URL {
        let folder = temporary.url.appending(path: "Picked", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(UUID().uuidString).jpg")
        try TestImages.writeJPEG(width: width, height: height, to: url)
        return url
    }

    private func copyExists(_ image: PlacedImage?, in projectID: UUID) -> Bool {
        guard let image else {
            return false
        }
        return FileManager.default.fileExists(atPath: paths.imageFile(named: image.fileName, in: projectID).path(percentEncoded: false))
    }

    @Test func importsAPhotoIntoItsCellAndKeepsItsLibraryIdentifier() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()

        await library.importPhoto(into: address, assetIdentifier: "ABC/L0/001") { .file(picked) }
        await library.flush()

        let image = try #require(library.photo(at: address))
        #expect(image.assetIdentifier == "ABC/L0/001")
        #expect(image.pixelSize == CGSize(width: 1200, height: 800))
        #expect(copyExists(image, in: address.projectID))
        #expect(!FileManager.default.fileExists(atPath: picked.path(percentEncoded: false)))
        #expect(library.importingCells.isEmpty)
        #expect(await ProjectStore(paths: paths).loadAll().projects.first?.images == [image])
    }

    @Test func replacingAPhotoDeletesTheOldCopy() async throws {
        let (library, address) = try await makeLibrary()
        let first = try pickedPhoto()
        await library.importPhoto(into: address, assetIdentifier: nil) { .file(first) }
        let old = library.photo(at: address)
        let second = try pickedPhoto()

        await library.importPhoto(into: address, assetIdentifier: nil) { .file(second) }
        await library.flush()

        let new = library.photo(at: address)
        #expect(new != nil && new?.id != old?.id)
        #expect(copyExists(new, in: address.projectID))
        #expect(!copyExists(old, in: address.projectID))
    }

    @Test func aPhotoFillingAPanoramaSpreadsItAcrossTheSlidesItFills() async throws {
        let (library, address) = try await makeLibrary(layout: .panorama)
        let picked = try pickedPhoto(width: 6000, height: 1500)

        await library.importPhoto(into: address, assetIdentifier: nil) { .file(picked) }
        await library.flush()

        #expect(library.photo(at: address)?.pixelSize == CGSize(width: 6000, height: 1500))
        #expect(library.project(address.projectID)?.slides.first?.span == 5)
    }

    /// A wide photo keeps enough to fill a panorama, so its slide can become one and stay sharp.
    @Test func aWidePhotoInACellKeepsEnoughForAPanorama() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto(width: 6000, height: 1500)

        await library.importPhoto(into: address, assetIdentifier: nil) { .file(picked) }
        library.changeLayout(of: address.slideID, in: address.projectID, to: .panorama)
        await library.flush()

        let slide = try #require(library.project(address.projectID)?.slides.first)
        #expect(slide.span == 5)
        #expect(slide.cells.first?.image?.pixelSize == CGSize(width: 6000, height: 1500))
    }

    @Test func aPanoramaKeepsItsWidthWhenItsPhotoIsReplacedOrRestored() async throws {
        let (library, address) = try await makeLibrary(layout: .panorama)
        let first = try pickedPhoto(width: 6000, height: 1500)
        await library.importPhoto(into: address, assetIdentifier: nil) { .file(first) }
        library.setSpan(3, of: address.slideID, in: address.projectID)
        let span = { library.project(address.projectID)?.slides.first?.span }

        let second = try pickedPhoto()
        await library.importPhoto(into: address, assetIdentifier: "A/L0/001") { .file(second) }
        #expect(span() == 3)
        await library.flush()
        let image = try #require(library.photo(at: address))
        try FileManager.default.removeItem(at: paths.imageFile(named: image.fileName, in: address.projectID))
        let outcome = await library.restorePhoto(at: address, from: MockPhotoLibrary(assets: ["A/L0/001"]), asking: false)
        await library.flush()

        #expect(outcome == .restored)
        #expect(span() == 3)
    }

    @Test func removingAPhotoDeletesItsCopy() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()
        await library.importPhoto(into: address, assetIdentifier: nil) { .file(picked) }
        let image = library.photo(at: address)

        library.removePhoto(at: address)
        await library.flush()

        #expect(library.photo(at: address) == nil)
        #expect(!copyExists(image, in: address.projectID))
    }

    @Test func picksForAnEmptyCellFillTheSlidesEmptyCells() async throws {
        let library = ProjectLibrary(store: ProjectStore(paths: paths))
        await library.load()
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(.threeRows, to: projectID))
        let cells = (0..<3).map { CellAddress(projectID: projectID, slideID: slideID, index: $0) }
        let picked = try pickedPhoto()
        await library.importPhoto(into: cells[1], assetIdentifier: nil) { .file(picked) }
        await library.flush()

        #expect(library.pickLimit(for: cells[2]) == 2)
        #expect(library.pickLimit(for: cells[1]) == 1)
        #expect(library.cellsToFill(from: cells[2], count: 2) == [cells[0], cells[2]])
        #expect(library.cellsToFill(from: CellAddress(projectID: projectID, slideID: UUID(), index: 0), count: 2).isEmpty)
        // A photo still on its way into the first cell keeps a second pick out of it.
        library.importingCells.insert(cells[0])
        #expect(library.pickLimit(for: cells[2]) == 1)
        #expect(library.cellsToFill(from: cells[2], count: 2) == [cells[2]])
    }

    @Test func savesANewCropAndIgnoresAnUnchangedOne() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()
        await library.importPhoto(into: address, assetIdentifier: nil) { .file(picked) }
        let modified = library.project(address.projectID)?.modifiedAt
        let crop = ImageCrop(scale: 2, centerX: 0.4, centerY: 0.5)

        library.setCrop(ImageCrop(), at: address)
        #expect(library.project(address.projectID)?.modifiedAt == modified)
        library.setCrop(crop, at: address)
        await library.flush()

        #expect(library.photo(at: address)?.crop == crop)
        #expect(await ProjectStore(paths: paths).loadAll().projects.first?.images.first?.crop == crop)
    }

    @Test func anImportIntoADeletedSlideLeavesNoCopy() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()

        await library.importPhoto(into: address, assetIdentifier: nil) {
            library.deleteSlide(address.slideID, in: address.projectID)
            return .file(picked)
        }
        await library.flush()

        #expect(contents(of: paths.imagesFolder(for: address.projectID)).isEmpty)
    }

    @Test func anImportIntoADeletedProjectLeavesNoFolder() async throws {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()

        await library.importPhoto(into: address, assetIdentifier: nil) {
            library.delete(address.projectID)
            return .file(picked)
        }
        await library.flush()

        #expect(!FileManager.default.fileExists(atPath: paths.folder(for: address.projectID).path(percentEncoded: false)))
    }

    /// The photo picked last wins, even when the one before it finishes later.
    @Test func aNewerImportReplacesOneStillRunning() async throws {
        let (library, address) = try await makeLibrary()
        let slow = try pickedPhoto(width: 1000, height: 1000)
        let fast = try pickedPhoto(width: 600, height: 900)
        let (gate, opener) = AsyncStream<Void>.makeStream()

        async let first: Void = library.importPhoto(into: address, assetIdentifier: "slow") {
            for await _ in gate {
                break
            }
            return .file(slow)
        }
        // Starts the second import only once the first holds the cell.
        while !library.importingCells.contains(address) {
            await Task.yield()
        }
        await library.importPhoto(into: address, assetIdentifier: "fast") { .file(fast) }
        opener.yield()
        await first
        await library.flush()

        #expect(library.photo(at: address)?.assetIdentifier == "fast")
        #expect(contents(of: paths.imagesFolder(for: address.projectID)).count == 1)
        #expect(library.importingCells.isEmpty)
    }

    @Test func reportsAPhotoItCantRead() async throws {
        let (library, address) = try await makeLibrary()
        let broken = try pickedPhoto()
        try Data("not an image".utf8).write(to: broken)

        await library.importPhoto(into: address, assetIdentifier: nil) { .file(broken) }
        await library.flush()

        #expect(library.photo(at: address) == nil)
        #expect(library.failures.first?.kind == .importPhoto)
        #expect(library.importingCells.isEmpty)
    }

    // MARK: Restoring

    /// A library whose cell at `address` holds `missing`, a photo from asset "A/L0/001" whose
    /// copy was deleted.
    private struct MissingCopy {
        let library: ProjectLibrary
        let address: CellAddress
        let missing: PlacedImage
    }

    private func makeLibraryMissingACopy() async throws -> MissingCopy {
        let (library, address) = try await makeLibrary()
        let picked = try pickedPhoto()
        await library.importPhoto(into: address, assetIdentifier: "A/L0/001") { .file(picked) }
        library.setCrop(ImageCrop(scale: 2, centerX: 0.3, centerY: 0.5), at: address)
        await library.flush()
        let image = try #require(library.photo(at: address))
        try FileManager.default.removeItem(at: paths.imageFile(named: image.fileName, in: address.projectID))
        return MissingCopy(library: library, address: address, missing: image)
    }

    @Test func restoresAMissingCopyKeepingItsFraming() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library, address = copy.address, missing = copy.missing

        let outcome = await library.restorePhoto(at: address, from: MockPhotoLibrary(assets: ["A/L0/001"]), asking: false)
        await library.flush()

        let restored = try #require(library.photo(at: address))
        #expect(outcome == .restored)
        #expect(restored.id != missing.id)
        #expect(restored.assetIdentifier == "A/L0/001")
        #expect(restored.crop == missing.crop)
        #expect(copyExists(restored, in: address.projectID))
    }

    /// A photo removed while its restore was out stays removed.
    @Test func aRestoreLeavesARemovedPhotoRemoved() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library, address = copy.address

        await library.importPhoto(into: address, assetIdentifier: "A/L0/001", replacing: copy.missing.id) {
            library.removePhoto(at: address)
            return .image(UIImage(cgImage: try #require(SampleImages.image(for: UUID(), width: 100, height: 100))))
        }
        await library.flush()

        #expect(library.photo(at: address) == nil)
        #expect(contents(of: paths.imagesFolder(for: address.projectID)).isEmpty)
    }

    @Test func restoringOnSightNeverAsksForAccess() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library, address = copy.address, missing = copy.missing
        let photos = MockPhotoLibrary(canReadWithoutAsking: false, assets: ["A/L0/001"])

        #expect(await library.restorePhoto(at: address, from: photos, asking: false) == .needsAccess)
        #expect(library.photo(at: address) == missing)
        #expect(library.failures.isEmpty)
    }

    @Test func reportsAccessTheUserRefused() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library, address = copy.address
        let photos = MockPhotoLibrary(canReadWithoutAsking: false, grantsAccess: false, assets: ["A/L0/001"])

        #expect(await library.restorePhoto(at: address, from: photos, asking: true) == .denied)
        #expect(library.failures.first?.kind == .restorePhoto)
    }

    @Test func reportsAGoneOriginalOnlyWhenAsked() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library, address = copy.address, missing = copy.missing

        #expect(await library.restorePhoto(at: address, from: MockPhotoLibrary(), asking: false) == .unavailable)
        #expect(library.failures.isEmpty)
        #expect(await library.restorePhoto(at: address, from: MockPhotoLibrary(), asking: true) == .unavailable)
        #expect(library.failures.first?.kind == .restorePhoto)
        #expect(library.photo(at: address) == missing)
    }

    /// An original not shared with the app, or one that won't download, isn't called gone, which
    /// asks the user to give up on the photo.
    @Test func tellsAGoneOriginalFromOneItCantReach() async throws {
        let copy = try await makeLibraryMissingACopy()
        let library = copy.library
        func message(from photos: MockPhotoLibrary) async -> String? {
            library.failures.forEach(library.dismiss)
            #expect(await library.restorePhoto(at: copy.address, from: photos, asking: true) == .unavailable)
            return library.failures.first?.message
        }

        #expect(await message(from: MockPhotoLibrary())?.contains("no longer in your photo library") == true)
        #expect(await message(from: MockPhotoLibrary(isLimited: true))?.contains("Allow it in Settings") == true)
        #expect(await message(from: MockPhotoLibrary(assets: ["A/L0/001"], undownloadable: ["A/L0/001"]))?.contains("Try again later") == true)
    }

    private func contents(of folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
    }
}
