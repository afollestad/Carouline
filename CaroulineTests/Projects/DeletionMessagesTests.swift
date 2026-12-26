//
//  DeletionMessagesTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

@MainActor
struct DeletionMessagesTests {
    private let library = PlacedImage(assetIdentifier: "original", pixelWidth: 100, pixelHeight: 100)
    private let camera = PlacedImage(assetIdentifier: nil, pixelWidth: 100, pixelHeight: 100)
    private let text = Layer(content: .text(TextLayer(text: "Lisbon")))

    private func picture(_ image: PlacedImage) -> Layer {
        Layer(content: .image(ImageLayer(image: image)))
    }

    private func slide(photos: [PlacedImage] = [], layers: [Layer] = []) -> Slide {
        Slide(layout: photos.count > 1 ? .twoColumns : .single, cells: photos.isEmpty ? nil : photos.map { Cell(image: $0) }, layers: layers)
    }

    private func project(_ slides: Slide..., tray: [TrayPhoto] = []) -> Project {
        var project = Project(name: "Trip", aspectRatio: .square, slides: slides)
        project.tray = tray
        return project
    }

    @Test func promisesOriginalsOnlyToPhotosFromTheLibrary() {
        let another = PlacedImage(assetIdentifier: "another", pixelWidth: 100, pixelHeight: 100)

        #expect([PlacedImage]().originalsNote() == nil)
        #expect([library, library].originalsNote() == "The original photo stays in your library.")
        #expect([library, another].originalsNote() == "The original photos stay in your library.")
        #expect([library, camera].originalsNote() == "Photos that aren't in your library may have no other copy.")
    }

    @Test func aProjectTakesItsTraysPhotosWithIt() {
        #expect(project(slide(photos: [library]), tray: [TrayPhoto(image: camera)]).deletionMessage
            == "Its slides and the copies of its photos are deleted. Photos that aren't in your library may have no other copy.")
    }

    @Test func aSlideLeavesTheTraysCopies() {
        let kept = TrayPhoto(image: camera)
        var clone = camera
        clone.trayPhotoID = kept.id
        let slide = slide(photos: [clone])
        let mixed = self.slide(photos: [library, clone])

        #expect(project(slide, tray: [kept]).deletionMessage(for: slide) == "Its photo is removed.")
        #expect(project(mixed, tray: [kept]).deletionMessage(for: mixed) == "Its 2 photos are removed.")
        #expect(project(slide).deletionMessage(for: slide)
            == "Its photo is removed. Photos that aren't in your library may have no other copy.")
    }

    @Test(arguments: [
        (0, 0, "This slide has no photos yet."),
        (1, 0, "Its photo is removed. The original photo stays in your library."),
        (2, 1, "Its 2 photos are removed. Its layer is deleted too. The original photo stays in your library."),
        (0, 2, "Its 2 layers are deleted.")
    ])
    func aSlideCountsItsPhotosAndLayers(photos: Int, layers: Int, message: String) {
        let slide = slide(photos: Array(repeating: library, count: photos), layers: Array(repeating: text, count: layers))

        #expect(project(slide).deletionMessage(for: slide) == message)
    }

    @Test func anEmptyPanoramaSaysSo() {
        let panorama = Slide(layout: .panorama)

        #expect(project(panorama).deletionMessage(for: panorama) == "This panorama has no photo yet.")
    }

    @Test func aSlideCountsThePicturesInItsLayers() {
        let slide = slide(photos: [library], layers: [picture(camera)])

        #expect(project(slide).deletionMessage(for: slide)
            == "Its photo is removed. Its layer is deleted too. Photos that aren't in your library may have no other copy.")
    }

    @Test func onlyAPictureLayerHasMoreToSay() {
        #expect(text.deletionMessage == nil)
        #expect(picture(library).deletionMessage
            == "Its picture is removed from the project. The original photo stays in your library.")
    }
}
