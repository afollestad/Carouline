//
//  ProjectLibraryLayersTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

@MainActor
struct ProjectLibraryLayersTests {
    private let temporary = TemporaryDirectory("ProjectLibraryLayersTests")

    private var paths: ProjectPaths {
        ProjectPaths(
            root: temporary.url.appending(path: "Support", directoryHint: .isDirectory),
            temporary: temporary.url.appending(path: "tmp", directoryHint: .isDirectory)
        )
    }

    /// A library with a project holding one slide.
    private struct Fixture {
        let library: ProjectLibrary
        let projectID: UUID
        let slideID: UUID
    }

    private func makeLibrary(_ layout: SlideLayout = .single) async throws -> Fixture {
        let library = ProjectLibrary(store: ProjectStore(paths: paths))
        await library.load()
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(layout, to: projectID))
        return Fixture(library: library, projectID: projectID, slideID: slideID)
    }

    private func layers(_ library: ProjectLibrary, _ projectID: UUID, _ slideID: UUID) -> [Layer] {
        library.project(projectID)?.slides.first { $0.id == slideID }?.layers ?? []
    }

    private func text(_ string: String = "Hello", placement: LayerPlacement = LayerPlacement()) -> Layer {
        Layer(content: .text(TextLayer(text: string)), placement: placement)
    }

    /// A picture layer whose copy is in the project's folder, as an import leaves it.
    private func picture(in library: ProjectLibrary, projectID: UUID) async throws -> Layer {
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 40, pixelHeight: 20, fileFormat: .png)
        try FileManager.default.createDirectory(at: paths.imports, withIntermediateDirectories: true)
        let copy = paths.imports.appending(path: image.id.uuidString)
        try Data([0x89, 0x50]).write(to: copy)
        await library.flush()
        #expect(try await library.store.adoptImage(at: copy, as: image.fileName, in: projectID))
        return Layer(content: .image(ImageLayer(image: image)))
    }

    private func copyExists(_ image: PlacedImage?, in projectID: UUID) -> Bool {
        guard let image else {
            return false
        }
        return FileManager.default.fileExists(atPath: paths.imageFile(named: image.fileName, in: projectID).path(percentEncoded: false))
    }

    private func address(_ layer: Layer, _ projectID: UUID, _ slideID: UUID) -> LayerAddress {
        LayerAddress(projectID: projectID, slideID: slideID, layerID: layer.id)
    }

    @Test func addsLayersOnTopAndReplacesThemInPlace() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let first = text("First")
        let second = text("Second")

        #expect(library.saveLayer(first, in: slideID, of: projectID))
        #expect(library.saveLayer(second, in: slideID, of: projectID))
        var edited = first
        edited.content = .text(TextLayer(text: "Edited"))
        library.saveLayer(edited, in: slideID, of: projectID)

        #expect(layers(library, projectID, slideID) == [edited, second])
        await library.flush()
        #expect(await ProjectStore(paths: paths).loadAll().projects.first?.slides.first?.layers == [edited, second])
    }

    @Test func refusesASlideThatsGone() async throws {
        let fixture = try await makeLibrary()

        #expect(!fixture.library.saveLayer(text(), in: UUID(), of: fixture.projectID))
    }

    /// No text layer is ever saved without text: one left blank goes.
    @Test func blankTextDeletesItsLayer() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let layer = text()
        library.saveLayer(layer, in: slideID, of: projectID)

        library.setContent(.text(TextLayer(text: "  ")), at: address(layer, projectID, slideID))
        library.saveLayer(text(" "), in: slideID, of: projectID)

        #expect(layers(library, projectID, slideID).isEmpty)
    }

    /// Per the storage rules, a copy goes only once the JSON that stopped referring to it is saved.
    @Test func deletesAReplacedOrDeletedPicturesCopyOnceSaved() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let original = try await picture(in: library, projectID: projectID)
        library.saveLayer(original, in: slideID, of: projectID)
        let replacement = try await picture(in: library, projectID: projectID)
        var replaced = original
        replaced.content = replacement.content

        library.saveLayer(replaced, in: slideID, of: projectID)
        await library.flush()

        #expect(!copyExists(original.image, in: projectID))
        #expect(copyExists(replacement.image, in: projectID))
        library.deleteLayer(at: address(replaced, projectID, slideID))
        await library.flush()
        #expect(!copyExists(replacement.image, in: projectID))
        #expect(layers(library, projectID, slideID).isEmpty)
    }

    /// An editor changes a picture's border and blur, never which picture it shows, and never
    /// undoes a move made while it was open.
    @Test func newContentKeepsThePictureAndThePlacement() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let layer = try await picture(in: library, projectID: projectID)
        library.saveLayer(layer, in: slideID, of: projectID)
        let moved = LayerPlacement(centerX: 0.2, centerY: 0.3)
        library.setPlacement(moved, at: address(layer, projectID, slideID))
        let other = PlacedImage(assetIdentifier: nil, pixelWidth: 1, pixelHeight: 1)

        library.setContent(.image(ImageLayer(image: other, borderWidth: 0.05, blur: 0.02)), at: address(layer, projectID, slideID))

        let saved = try #require(layers(library, projectID, slideID).first)
        #expect(saved.image == layer.image)
        #expect(saved.placement == moved)
        guard case .image(let image) = saved.content else {
            Issue.record("Expected an image")
            return
        }
        #expect(image.borderWidth == 0.05)
        #expect(image.blur == 0.02)
        await library.flush()
        #expect(copyExists(layer.image, in: projectID))
    }

    @Test func keepsAPlacementOnTheSlideAndSkipsAnUnchangedOne() async throws {
        let store = CountingStore()
        let library = ProjectLibrary(store: store, projects: [])
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(.single, to: projectID))
        let layer = text()
        library.saveLayer(layer, in: slideID, of: projectID)
        await library.flush()
        let saves = await store.saves

        library.setPlacement(LayerPlacement(centerX: 3.25, scale: 9), at: address(layer, projectID, slideID))
        library.setPlacement(LayerPlacement(centerX: 1, scale: 4), at: address(layer, projectID, slideID))
        library.saveLayer(try #require(layers(library, projectID, slideID).first), in: slideID, of: projectID)
        await library.flush()

        #expect(layers(library, projectID, slideID).first?.placement == LayerPlacement(centerX: 1, scale: 4))
        // The second placement, the first's clamped twin, and the same layer saved again write nothing.
        #expect(await store.saves == saves + 1)
    }

    /// A placement smaller than the layer goes, as VoiceOver's Make Smaller can set, stops there.
    @Test func keepsAPlacementFromShrinkingTheLayerToNothing() async throws {
        let library = ProjectLibrary(store: CountingStore(), projects: [])
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(.single, to: projectID))
        let layer = text()
        library.saveLayer(layer, in: slideID, of: projectID)

        library.setPlacement(LayerPlacement(scale: 0.01), at: address(layer, projectID, slideID))
        await library.flush()

        #expect(layers(library, projectID, slideID).first?.placement.scale == LayerGeometry.scales(of: layer).lowerBound)
    }

    @Test func movesLayersWithinTheStack() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let bottom = text("Bottom")
        let top = text("Top")
        library.saveLayer(bottom, in: slideID, of: projectID)
        library.saveLayer(top, in: slideID, of: projectID)

        library.moveLayer(at: address(top, projectID, slideID), by: 1)
        #expect(layers(library, projectID, slideID).map(\.id) == [bottom.id, top.id])
        library.moveLayer(at: address(bottom, projectID, slideID), by: 1)
        #expect(layers(library, projectID, slideID).map(\.id) == [top.id, bottom.id])
        library.moveLayer(at: address(top, projectID, slideID), by: -1)
        #expect(layers(library, projectID, slideID).map(\.id) == [top.id, bottom.id])
    }

    /// A reorder from a list another window has since changed would lose or repeat layers.
    @Test func reordersOnlyByEveryLayerOnce() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let first = text("1")
        let second = text("2")
        let third = text("3")
        for layer in [first, second, third] {
            library.saveLayer(layer, in: slideID, of: projectID)
        }

        library.reorderLayers(in: slideID, of: projectID, to: [first.id, second.id])
        library.reorderLayers(in: slideID, of: projectID, to: [first.id, first.id, second.id])
        library.reorderLayers(in: slideID, of: projectID, to: [first.id, second.id, UUID()])
        #expect(layers(library, projectID, slideID).map(\.id) == [first.id, second.id, third.id])
        library.reorderLayers(in: slideID, of: projectID, to: [third.id, first.id, second.id])
        #expect(layers(library, projectID, slideID).map(\.id) == [third.id, first.id, second.id])
    }

    /// An empty panorama narrowed by two slides draws its middle in by one, and its layers with it.
    @Test func narrowingAPanoramaShiftsItsLayersWithIt() async throws {
        let fixture = try await makeLibrary(.panorama)
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        library.setSpan(5, of: slideID, in: projectID)
        let layer = text(placement: LayerPlacement(centerX: 3.5))
        library.saveLayer(layer, in: slideID, of: projectID)

        library.setSpan(3, of: slideID, in: projectID)

        #expect(layers(library, projectID, slideID).first?.placement.centerX == 2.5)
        await library.flush()
    }

    /// A panorama's photo, re-spread across a new width, takes its layers along.
    @Test func changingAPanoramasWidthShiftsItsLayersWithItsPhoto() async throws {
        let fixture = try await makeLibrary(.panorama)
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        library.update(projectID) { project in
            project.slides[0].cells[0].image = PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 1500)
        }
        library.setSpan(5, of: slideID, in: projectID)
        library.saveLayer(text(placement: LayerPlacement(centerX: 2.5)), in: slideID, of: projectID)

        library.setSpan(3, of: slideID, in: projectID)

        #expect(abs((layers(library, projectID, slideID).first?.placement.centerX ?? 0) - 1.5) < 1e-9)
        await library.flush()
    }

    /// A photo landing in an empty panorama spreads it out from its middle, and its layers with it.
    @Test func aPhotoLandingInAnEmptyPanoramaShiftsItsLayers() async throws {
        let fixture = try await makeLibrary(.panorama)
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        library.saveLayer(text(placement: LayerPlacement(centerX: 1)), in: slideID, of: projectID)
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 1500)

        library.place(image, at: CellAddress(projectID: projectID, slideID: slideID, index: 0))

        #expect(library.project(projectID)?.slides.first?.span == 5)
        #expect(abs((layers(library, projectID, slideID).first?.placement.centerX ?? 0) - 2.5) < 1e-9)
        await library.flush()
    }

    /// A photo moved into an empty panorama spreads it out as one landing there does, while the
    /// slide it left keeps its layers where they were.
    @Test func aPhotoMovedIntoAnEmptyPanoramaShiftsItsLayers() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let panoramaID = try #require(library.addSlide(.panorama, to: projectID))
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 1500)
        library.update(projectID) { project in
            project.slides[0].cells[0].image = image
        }
        library.saveLayer(text(placement: LayerPlacement(centerX: 0.3)), in: slideID, of: projectID)
        library.saveLayer(text(placement: LayerPlacement(centerX: 1)), in: panoramaID, of: projectID)

        library.movePhoto(
            from: CellAddress(projectID: projectID, slideID: slideID, index: 0),
            imageID: image.id,
            to: CellAddress(projectID: projectID, slideID: panoramaID, index: 0)
        )

        #expect(library.project(projectID)?.slides.last?.span == 5)
        #expect(abs((layers(library, projectID, panoramaID).first?.placement.centerX ?? 0) - 2.5) < 1e-9)
        #expect(layers(library, projectID, slideID).first?.placement.centerX == 0.3)
        await library.flush()
    }

    @Test func changingLayoutKeepsLayersBlurAndStyle() async throws {
        let fixture = try await makeLibrary(.panorama)
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        // A quarter slide right of an empty two-slide panorama's middle, which becomes the grid's.
        let layer = text(placement: LayerPlacement(centerX: 1.25))
        library.saveLayer(layer, in: slideID, of: projectID)
        let style = SlideStyle(spacing: 0.02, border: 0.03, background: .black)
        library.update(projectID) { project in
            project.slides[0].blur = 0.02
            project.slides[0].style = style
        }

        library.changeLayout(of: slideID, in: projectID, to: .grid)

        let slide = try #require(library.project(projectID)?.slides.first)
        #expect(slide.layers.map(\.id) == [layer.id])
        #expect(slide.layers.first?.placement.centerX == 0.75)
        #expect(slide.blur == 0.02)
        #expect(slide.style == style)
    }

    /// A slide's photo spreading across the panorama it turns into takes its layers along, over
    /// the same part of it, rather than leaving them on the panorama's first slide.
    @Test func turningASlidePanoramaShiftsItsLayersWithItsPhoto() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        library.update(projectID) { project in
            project.slides[0].cells[0].image = PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 1500)
        }
        library.saveLayer(text(), in: slideID, of: projectID)

        library.changeLayout(of: slideID, in: projectID, to: .panorama)

        let slide = try #require(library.project(projectID)?.slides.first)
        #expect(slide.span == 5)
        #expect(abs((slide.layers.first?.placement.centerX ?? 0) - 2.5) < 1e-9)
        await library.flush()
    }

    @Test func deletingASlideDeletesItsLayersCopies() async throws {
        let fixture = try await makeLibrary()
        let library = fixture.library
        let projectID = fixture.projectID
        let slideID = fixture.slideID
        let layer = try await picture(in: library, projectID: projectID)
        library.saveLayer(layer, in: slideID, of: projectID)

        library.deleteSlide(slideID, in: projectID)
        await library.flush()

        #expect(!copyExists(layer.image, in: projectID))
    }

    /// A slide's blur and style are kept in range, and an edit saves once, as it ends, and not
    /// at all when they're left where they were.
    @Test func stylesASlideOncePerEdit() async throws {
        let store = CountingStore()
        let library = ProjectLibrary(store: store, projects: [])
        let projectID = library.createProject(aspectRatio: .portrait).id
        let slideID = try #require(library.addSlide(.grid, to: projectID))
        await library.flush()
        let saves = await store.saves
        let session = LayerSession()
        func slide() throws -> Slide {
            try #require(library.project(projectID)?.slides.first { $0.id == slideID })
        }

        session.beginStyling(try slide())
        for step in 1...20 {
            session.slideBlur = Double(step) / 100
            session.slideStyle.spacing = Double(step) / 100
        }
        session.endStyling(to: library, projectID: projectID)
        await library.flush()

        #expect(try slide().blur == Slide.maximumBlur)
        #expect(try slide().style.spacing == SlideStyle.maximumSpacing)
        #expect(await store.saves == saves + 1)
        #expect(session.stylingSlideID == nil)

        // Left where it was, or never begun.
        session.beginStyling(try slide())
        session.endStyling(to: library, projectID: projectID)
        session.endStyling(to: library, projectID: projectID)
        await library.flush()
        #expect(await store.saves == saves + 1)

        // A color alone, as the picker leaves one.
        session.beginStyling(try slide())
        session.slideStyle.background = .black
        session.endStyling(to: library, projectID: projectID)
        await library.flush()
        #expect(try slide().style.background == .black)
        #expect(await store.saves == saves + 2)
    }
}
