//
//  PresentationQueueTests.swift
//  CaroulineTests
//

import Testing
@testable import Carouline

@MainActor
struct PresentationQueueTests {
    private enum Sheet: Hashable {
        case style
        case export
        case layout(Int)
    }

    private func queue(showing sheet: Sheet) -> PresentationQueue<Sheet> {
        var queue = PresentationQueue<Sheet>()
        queue.present(sheet)
        queue.appeared(sheet)
        return queue
    }

    @Test func opensRightAwayWhenNothingIsOpen() {
        var queue = PresentationQueue<Sheet>()

        queue.present(.style)

        #expect(queue.current == .style)
        #expect(queue.pending == nil)
    }

    /// Opening another while one is up would never show, so the open one closes first and the
    /// next waits until it has gone.
    @Test func closesWhatsOpenAndHoldsTheNextUntilItHasGone() {
        var queue = queue(showing: .style)

        queue.present(.export)
        #expect(queue.current == nil)
        queue.presentPending()
        #expect(queue.current == nil)
        #expect(queue.pending == .export)

        queue.disappeared(.style)
        #expect(queue.current == .export)
        #expect(queue.pending == nil)
    }

    /// As a tap beside a slide's layers closes them, with the slides in reach while they go.
    @Test func holdsWhatsAskedForWhileOneClosesOnItsOwn() {
        var queue = queue(showing: .style)
        queue.dismiss(.style)

        queue.present(.style)
        #expect(queue.current == nil)
        queue.present(.export)
        #expect(queue.current == nil)
        queue.present(.layout(1))
        queue.disappeared(.style)

        #expect(queue.current == .layout(1))
        #expect(queue.pending == nil)
    }

    @Test func reopensWhatsAskedForAsItCloses() {
        var queue = queue(showing: .style)
        queue.dismiss(.style)

        queue.present(.style)
        queue.disappeared(.style)

        #expect(queue.current == .style)
        #expect(queue.pending == nil)
    }

    @Test func askingForWhatsOpenChangesNothing() {
        var queue = queue(showing: .style)

        queue.present(.style)

        #expect(queue.current == .style)
        #expect(queue.pending == nil)
    }

    /// SwiftUI drops some, as one asked for while the photo picker is closing.
    @Test func whatNeverShowedHoldsNothingBackAndOpensWhenAskedForAgain() {
        var queue = PresentationQueue<Sheet>()
        queue.present(.style)

        queue.present(.style)
        #expect(queue.current == nil)
        queue.presentPending()
        #expect(queue.current == .style)

        queue.present(.export)
        #expect(queue.current == nil)
        queue.presentPending()
        #expect(queue.current == .export)
        #expect(queue.pending == nil)
    }

    /// SwiftUI can repeat an appearance, and leave out the dismissal, as when a slide goes with its
    /// layers open.
    @Test func goingClosesItWhateverSwiftUIReports() {
        var queue = queue(showing: .style)
        queue.appeared(.style)

        queue.disappeared(.style)
        #expect(queue.current == nil)
        queue.present(.export)

        #expect(queue.current == .export)
    }

    /// A dismissal reported late, after another opened, leaves the new one alone.
    @Test func dismissingClosesOnlyWhatsStillOpen() {
        var queue = queue(showing: .style)
        queue.present(.export)
        queue.disappeared(.style)

        queue.dismiss(.style)
        #expect(queue.current == .export)
        queue.dismiss(.export)
        #expect(queue.current == nil)
    }

    /// It reports whether it closed anything, so a tap can close what's open or else do its own work.
    @Test func dismissesByCase() {
        var queue = PresentationQueue<Sheet>()
        queue.present(.layout(2))

        let closedExport = queue.dismiss { $0 == .export }
        #expect(!closedExport)
        #expect(queue.current == .layout(2))
        let closedLayout = queue.dismiss { if case .layout = $0 { true } else { false } }
        #expect(closedLayout)
        #expect(queue.current == nil)
    }
}
