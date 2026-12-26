//
//  PanoramaWidthTests.swift
//  CaroulineTests
//

import CoreGraphics
import Foundation
import Testing
@testable import Carouline

/// What isn't saved yet, as a photo landing in an empty panorama changes its width.
@MainActor
struct PanoramaWidthTests {
    private static let slideSize = CGSize(width: 1080, height: 1350)
    private let layer = Layer(content: .text(TextLayer(text: "Hi")), placement: LayerPlacement(centerX: 0.5, centerY: 0.5))

    /// An empty panorama `span` slides wide with `layers`, then as a photo `newSpan` wide leaves it.
    private func panoramas(layers: [Layer], from span: Int = 2, to newSpan: Int = 5) -> (old: Slide, new: Slide) {
        var old = Slide(layout: .panorama)
        old.setSpan(span)
        old.layers = layers
        var new = old
        new.cells[0].image = PlacedImage(assetIdentifier: nil, pixelWidth: 1080 * newSpan, pixelHeight: 1350)
        new.setSpan(newSpan)
        new.keepLayers(from: old, slideSize: Self.slideSize)
        return (old, new)
    }

    private func session(selecting layer: Layer, on slide: Slide) -> LayerSession {
        LayerSession(selection: LayerAddress(projectID: UUID(), slideID: slide.id, layerID: layer.id))
    }

    @Test func keepsAnUnsavedSizeWhereItsLayerWent() throws {
        let (old, new) = panoramas(layers: [layer])
        let session = session(selecting: layer, on: old)
        var placement = layer.placement
        placement.scale = 2
        session.livePlacement = placement

        session.follow([new], from: [old], slideSize: Self.slideSize)

        placement.centerX = try #require(new.layers.first).placement.centerX
        #expect(placement.centerX == 2)
        #expect(session.livePlacement == placement)
    }

    /// The gesture keeps the frame it began on, laid out 2 slides wide.
    @Test func keepsADragUnderTheFinger() throws {
        let (old, new) = panoramas(layers: [layer])
        let session = session(selecting: layer, on: old)
        let frame = SlideFrame(frame: CGRect(x: 0, y: 0, width: 400, height: 250), size: CGSize(width: 400, height: 250), span: 2)
        let drag = LayerGesture(drag: LayerDrag(start: CGPoint(x: 100, y: 125), translation: CGSize(width: 60, height: 0), pinchTranslation: nil))
        session.move(layer, by: drag, on: frame.canvas(of: old))
        let moved = try #require(session.livePlacement).centerX

        session.follow([new], from: [old], slideSize: Self.slideSize)
        session.move(try #require(new.layers.first), by: drag, on: frame.canvas(of: new))

        #expect(try #require(session.endMoving()).centerX == moved + 1.5)
    }

    /// Dragged from near the end, which holds the saved one back as its panorama narrows, to the
    /// middle, which has room to move as far as the photo.
    @Test func movesADraggedLayerFromWhereItIsAsItsPanoramaNarrows() {
        let (old, new) = panoramas(layers: [layer], from: 5, to: 2)
        let session = session(selecting: layer, on: old)
        var placement = layer.placement
        placement.centerX = 2.5
        session.livePlacement = placement

        session.follow([new], from: [old], slideSize: Self.slideSize)

        #expect(session.livePlacement?.centerX == 1)
    }

    @Test func movesNewTextWithItsPanorama() {
        let (old, new) = panoramas(layers: [])
        let session = session(selecting: layer, on: old)
        session.beginDraft(of: layer, on: old.id, isNew: true)

        session.follow([new], from: [old], slideSize: Self.slideSize)

        #expect(session.draft?.placement.centerX == 2)
    }

    @Test func leavesWhatsOnAnotherSlide() {
        let (old, new) = panoramas(layers: [])
        let other = Slide(layout: .single, layers: [layer])
        let session = session(selecting: layer, on: other)
        session.livePlacement = layer.placement

        session.follow([new, other], from: [old, other], slideSize: Self.slideSize)

        #expect(session.livePlacement == layer.placement)
    }
}
