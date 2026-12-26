//
//  StripScrollingTests.swift
//  CaroulineTests
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Carouline

/// Which item is in the middle of the strip, and where it scrolls to, for 300-point slides 20
/// apart around a panorama three slides wide.
struct StripScrollingTests {
    private let first = UUID()
    private let panorama = UUID()
    private let last = UUID()

    private var stops: StripStops {
        StripStops(
            items: [.slide(first), .slide(panorama), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 3, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )
    }

    /// What a layout moves isn't a scroll, so turning the screen can't be taken for one.
    @Test func tellsAScrollFromALayout() {
        func geometry(offset: CGFloat, content: CGFloat = 2000, width: CGFloat = 400) -> StripGeometry {
            StripGeometry(ScrollGeometry(
                contentOffset: CGPoint(x: offset, y: 0),
                contentSize: CGSize(width: content, height: 500),
                contentInsets: EdgeInsets(),
                containerSize: CGSize(width: width, height: 500)
            ))
        }

        let before = geometry(offset: 900)
        #expect(geometry(offset: 1000).isLaidOut(as: before))
        #expect(!geometry(offset: 600, content: 1000).isLaidOut(as: before))
        #expect(!geometry(offset: 900, width: 750).isLaidOut(as: before))
    }

    /// Anywhere along a panorama, it's the panorama, even at its first slide, where the slide
    /// before it is nearer the middle than the panorama's own middle is.
    @Test func findsThePanoramaAnywhereAlongIt() {
        #expect(stops.item(at: 320) == .slide(panorama))
        #expect(stops.item(at: 600) == .slide(panorama))
        #expect(stops.item(at: 920) == .slide(panorama))
    }

    @Test func findsTheNearestItemBetweenThem() {
        #expect(stops.item(at: 100) == .slide(first))
        #expect(stops.item(at: 1100) == .slide(last))
        #expect(stops.item(at: 1400) == .add)
    }

    @Test func restsOnAStopOrAlongAPanorama() {
        #expect(stops.rests(.slide(first), at: 0))
        #expect(stops.rests(.slide(panorama), at: 600))
        #expect(stops.rests(.add, at: 1438))
    }

    /// Stopped short of a slide, as a tap stopping the strip as it coasts leaves it.
    @Test func restsNowhereBetweenStops() {
        #expect(!stops.rests(.slide(first), at: 150))
        #expect(!stops.rests(.slide(panorama), at: 1000))
    }

    @Test func centersASlideOrAPanoramasMiddle() {
        #expect(stops.offset(centering: .slide(first)) == 0)
        #expect(stops.offset(centering: .slide(panorama)) == 620)
        #expect(stops.offset(centering: .add) == 1438)
    }

    /// Moved left past the first slide, the panorama keeps the part of it that was in the middle.
    @Test func keepsThePlaceAlongAPanoramaThatMoves() {
        let moved = StripStops(
            items: [.slide(panorama), .slide(first), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [3, 1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(moved.offset(keeping: .slide(panorama), at: 400, from: stops) == 80)
    }

    /// Narrowed to two slides, a place past its new end moves onto its last slide.
    @Test func keepsAPlaceAlongANarrowedPanoramaWithinIt() {
        let narrowed = StripStops(
            items: [.slide(first), .slide(panorama), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 2, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(narrowed.offset(keeping: .slide(panorama), at: 900, from: stops) == 620)
    }

    /// A slide added and moved to as one change rests in the middle, rather than where the strip
    /// was before it.
    @Test func centersANewSlideItWasMovedTo() {
        let added = UUID()
        let more = StripStops(
            items: [.slide(first), .slide(panorama), .slide(last), .slide(added), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 3, 1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(more.offset(keeping: .slide(added), at: 1438, from: stops) == 1560)
    }

    /// A layer held at the strip's edge scrolls it along a panorama only as far as it rests along it.
    @Test func movesAlongAPanoramaNoFurtherThanItRests() {
        #expect(stops.offset(movedBy: 50, along: .slide(panorama), from: 600) == 650)
        #expect(stops.offset(movedBy: 500, along: .slide(panorama), from: 600) == 920)
        #expect(stops.offset(movedBy: -500, along: .slide(panorama), from: 600) == 320)
    }

    /// Off a panorama's stretch, as while the strip is on its way to it, it doesn't jump onto it.
    @Test func leavesTheStripOffAPanoramaWhereItIs() {
        #expect(stops.offset(movedBy: 50, along: .slide(panorama), from: 100) == 100)
    }

    /// Once the slide in the middle is gone, the strip rests at the start of what took its place.
    @Test func restsOnWhatTakesTheFrontsPlace() {
        let deleted = StripStops(
            items: [.slide(panorama), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [3, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(deleted.offset(keeping: .slide(first), at: 0, from: stops) == 0)
    }

    /// The slide after a deleted one rests where it was, so no scroll reports it, and it takes the
    /// middle from the deleted one.
    @Test func handsTheFrontToTheSlideThatTakesItsPlace() {
        let middle = UUID()
        let three = StripStops(
            items: [.slide(first), .slide(middle), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )
        let deleted = StripStops(
            items: [.slide(first), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(deleted.offset(keeping: .slide(middle), at: 320, from: three) == 320)
        #expect(deleted.front(replacing: .slide(middle), from: three) == .slide(last))
    }

    /// A panorama deleted from along its middle or end hands the middle to the slide after it,
    /// rather than the stop nearest where the strip was, which is past that slide.
    @Test func handsADeletedPanoramasPlaceToTheSlideAfterIt() {
        let slides = [Slide(id: first, layout: .single), Slide(id: panorama, layout: .panorama, span: 3), Slide(id: last, layout: .single)]
        let old = StripState(position: nil, stops: stops, slides: slides, slideWidth: 300)
        let new = StripState(
            position: nil,
            stops: StripStops(
                items: [.slide(first), .slide(last), .add],
                stops: StripSnapping.stops(cards: .cards(spans: [1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
            ),
            slides: [slides[0], slides[2]],
            slideWidth: 300
        )

        for offset: CGFloat in [620, 920] {
            let rest = new.rest(from: old, at: offset, slideSize: AspectRatio.portrait.exportSize)
            #expect(rest.offset == 320)
            #expect(!rest.atOnce)
        }
        #expect(new.stops.front(replacing: .slide(panorama), from: stops) == .slide(last))
    }

    /// The last slide deleted hands the middle to the add button after it.
    @Test func handsTheLastSlidesPlaceToTheAddButton() {
        let deleted = StripStops(
            items: [.slide(first), .slide(panorama), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [1, 3]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(deleted.front(replacing: .slide(last), from: stops) == .add)
        #expect(deleted.offset(keeping: .slide(last), at: 1240, from: stops) == 1118)
    }

    /// A slide still in the strip keeps the middle, wherever the others went.
    @Test func keepsTheFrontWhileItStays() {
        let moved = StripStops(
            items: [.slide(panorama), .slide(first), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [3, 1, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(moved.front(replacing: .slide(first), from: stops) == nil)
    }

    /// Nothing hands the middle on without a front, or for one the strip never had.
    @Test func handsNothingOnWithoutAFront() {
        let deleted = StripStops(
            items: [.slide(panorama), .slide(last), .add],
            stops: StripSnapping.stops(cards: .cards(spans: [3, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
        )

        #expect(deleted.front(replacing: nil, from: stops) == nil)
        #expect(deleted.front(replacing: .slide(UUID()), from: stops) == nil)
    }

    /// A slide reshaping in the middle shifts the strip along it as far as its layers, no further
    /// than it rests along it, as from a single slide's rest to where its middle lands on a panorama.
    @Test func shiftsAlongAReshapedSlideNoFurtherThanItRests() {
        #expect(stops.offset(keeping: .slide(panorama), at: 320, from: stops, shiftedBy: 300) == 620)
        #expect(stops.offset(keeping: .slide(panorama), at: 320, from: stops, shiftedBy: -100) == 320)
        #expect(stops.offset(keeping: .slide(panorama), at: 900, from: stops, shiftedBy: 300) == 920)
    }

    /// The slide in the middle turned into a panorama moves the strip along it as far as its
    /// photo's middle moves, while one turned beside it leaves the strip where it is.
    @Test func followsTheSlideInTheMiddleAsItReshapes() {
        let photo = Cell(image: PlacedImage(assetIdentifier: nil, pixelWidth: 6000, pixelHeight: 1500))
        let ends = [Slide(id: first, layout: .single), Slide(id: last, layout: .single)]
        func state(_ middle: Slide) -> StripState {
            StripState(
                position: nil,
                stops: StripStops(
                    items: [.slide(first), .slide(panorama), .slide(last), .add],
                    stops: StripSnapping.stops(cards: .cards(spans: [1, middle.span, 1]), slideWidth: 300, spacing: 20, addButtonSize: 56)
                ),
                slides: [ends[0], middle, ends[1]],
                slideWidth: 300
            )
        }
        func reshaped(to span: Int) -> StripState {
            state(Slide(id: panorama, layout: .panorama, span: span, cells: [photo]))
        }
        let single = state(Slide(id: panorama, layout: .single, cells: [photo]))
        let wide = reshaped(to: 5)
        let size = AspectRatio.portrait.exportSize

        let middle = wide.rest(from: single, at: 320, slideSize: size)
        let beside = wide.rest(from: single, at: 0, slideSize: size)

        #expect(abs(middle.offset - 920) < 1e-9)
        #expect(middle.atOnce)
        #expect(beside.offset == 0)
        #expect(!beside.atOnce)
        // Narrowed, from its last slide to its last, and from the fourth of five to the third.
        #expect(abs(reshaped(to: 2).rest(from: reshaped(to: 3), at: 920, slideSize: size).offset - 620) < 1e-9)
        #expect(abs(reshaped(to: 3).rest(from: wide, at: 1220, slideSize: size).offset - 920) < 1e-9)
    }

    /// A swipe under way when a photo lands goes on from between the slides.
    @Test func leavesTheStripBetweenSlidesAsAPhotoLands() {
        var slides = [Slide(id: first, layout: .single), Slide(id: panorama, layout: .panorama, span: 3), Slide(id: last, layout: .single)]
        let old = StripState(position: nil, stops: stops, slides: slides, slideWidth: 300)
        slides[0].cells[0].image = PlacedImage(assetIdentifier: nil, pixelWidth: 1080, pixelHeight: 1350)
        let new = StripState(position: nil, stops: stops, slides: slides, slideWidth: 300)

        #expect(new.rest(from: old, at: 100, slideSize: AspectRatio.portrait.exportSize).offset == 100)
    }

    /// A caption measured wider than the first slide widens its card, which moves the strip along
    /// the panorama in the middle at once, keeping what's in view where it was.
    @Test func keepsTheMiddleStillAtOnceAsACaptionWidensACard() {
        let slides = [Slide(id: first, layout: .single), Slide(id: panorama, layout: .panorama, span: 3), Slide(id: last, layout: .single)]
        let cards = [StripCard(span: 1, width: 360)] + .cards(spans: [3, 1])
        let widened = StripStops(
            items: stops.items,
            stops: StripSnapping.stops(cards: cards, slideWidth: 300, spacing: 20, addButtonSize: 56)
        )
        let old = StripState(position: nil, stops: stops, slides: slides, slideWidth: 300)
        let new = StripState(position: nil, stops: widened, slides: slides, slideWidth: 300)

        let rest = new.rest(from: old, at: 400, slideSize: AspectRatio.portrait.exportSize)

        #expect(rest.offset == 430)
        #expect(rest.atOnce)
    }

    /// The slides' width changing, as on turning the screen, keeps the same slide of a panorama in
    /// the middle, moving the strip at once, as the slides change size.
    @Test func keepsThePlaceAlongAPanoramaAtANewSlideWidth() {
        let slides = [Slide(id: first, layout: .single), Slide(id: panorama, layout: .panorama, span: 3), Slide(id: last, layout: .single)]
        let narrower = StripStops(
            items: stops.items,
            stops: StripSnapping.stops(cards: .cards(spans: [1, 3, 1], slideWidth: 200), slideWidth: 200, spacing: 20, addButtonSize: 56)
        )
        let old = StripState(position: nil, stops: stops, slides: slides, slideWidth: 300)
        let new = StripState(position: nil, stops: narrower, slides: slides, slideWidth: 200)

        let size = AspectRatio.portrait.exportSize
        #expect(new.rest(from: old, at: 400, slideSize: size).atOnce)
        // The panorama's second slide and its last, and back.
        #expect(new.rest(from: old, at: 620, slideSize: size).offset == 420)
        #expect(new.rest(from: old, at: 920, slideSize: size).offset == 620)
        #expect(old.rest(from: new, at: 620, slideSize: size).offset == 920)
        // Not yet measured, it starts with nothing to scale from.
        let unmeasured = StripState(position: nil, stops: narrower, slides: slides, slideWidth: 0)
        #expect(old.rest(from: unmeasured, at: 0, slideSize: size).offset == 0)
    }
}
