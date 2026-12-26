//
//  StripScrolling.swift
//  Carouline
//

import SwiftUI

/// The strip's items in order, with where each rests, which the strip scrolls between and finds
/// the one in its middle from.
nonisolated struct StripStops: Equatable {
    let items: [StripItem]
    let stops: [ClosedRange<CGFloat>]

    /// The item the strip rests on at `offset`: the one whose stop is nearest. Along a panorama,
    /// that's the panorama, however far off its own middle is, which a scroll view finding the
    /// item whose middle is nearest its own would miss for a slide beside it.
    func item(at offset: CGFloat) -> StripItem? {
        StripSnapping.nearest(to: offset, among: stops).map { items[$0] }
    }

    /// Whether the strip at `offset` rests with `item` in the middle: on its stop, or anywhere
    /// along a panorama's, rather than stopped short of it. Within a point counts, as a rest can
    /// land that near.
    func rests(_ item: StripItem, at offset: CGFloat) -> Bool {
        self.item(at: offset) == item && abs(StripSnapping.rest(for: offset, among: stops) - offset) <= 1
    }

    /// The offset that rests `item` in the middle: a slide's stop, or a panorama's middle.
    func offset(centering item: StripItem) -> CGFloat? {
        items.firstIndex(of: item).map { (stops[$0].lowerBound + stops[$0].upperBound) / 2 }
    }

    /// `offset` moved by `distance`, no further than `item` rests along its stop, or as it is
    /// off it, short of jumping onto it. Within a point counts, as a rest can land that near.
    func offset(movedBy distance: CGFloat, along item: StripItem, from offset: CGFloat) -> CGFloat {
        guard let stop = items.firstIndex(of: item).map({ stops[$0] }),
              (stop.lowerBound - 1)...(stop.upperBound + 1) ~= offset else {
            return offset
        }
        return min(max(offset + distance, stop.lowerBound), stop.upperBound)
    }

    /// The offset that keeps `item`, at `offset` in `old`'s layout, where it was along its stop,
    /// scaled by `scale` as the slides are, moved by `shift` and no further than it rests, as
    /// slides come, go, move or change width around it. A new item, which the strip was moved to
    /// as it was added, rests in the middle, and once the item's gone, the one that took its place
    /// rests at its start, rather than the stop nearest `offset`, which past a deleted panorama's
    /// middle is beyond the slide after it.
    func offset(
        keeping item: StripItem?,
        at offset: CGFloat,
        from old: StripStops,
        scaledBy scale: CGFloat = 1,
        shiftedBy shift: CGFloat = 0
    ) -> CGFloat {
        guard let item, let index = items.firstIndex(of: item) else {
            if let next = front(replacing: item, from: old), let nextIndex = items.firstIndex(of: next) {
                return stops[nextIndex].lowerBound
            }
            return StripSnapping.rest(for: offset, among: stops)
        }
        let stop = stops[index]
        guard let oldIndex = old.items.firstIndex(of: item) else {
            return (stop.lowerBound + stop.upperBound) / 2
        }
        let moved = (offset - old.stops[oldIndex].lowerBound) * scale + shift + stop.lowerBound
        return min(max(moved, stop.lowerBound), stop.upperBound)
    }

    /// What takes `front`'s place once it's gone from `old`: the item now where it was, or the add
    /// button after the last slide. Nil while `front` is still here, or wasn't in `old`.
    func front(replacing front: StripItem?, from old: StripStops) -> StripItem? {
        guard let front, !items.contains(front), let oldIndex = old.items.firstIndex(of: front), !items.isEmpty else {
            return nil
        }
        return items[min(oldIndex, items.count - 1)]
    }
}

/// Scrolls the strip by offset rather than by its items' IDs, which a scroll view finds the
/// middle one of by the nearest middle, so it reports the slide beside a panorama wider than the
/// screen rather than the panorama along it. Writes the item in the middle to `position` as the
/// strip moves, and moves it to an item something else writes there. Keeps the item in the middle
/// where it is as slides come, go or change width around it, and moves along it as far as its
/// layers shift as it reshapes, so what was in view stays. Animated, as everything that moves it
/// or its slides from elsewhere is, since a scroll position takes no animation from the change that
/// set it, except following a slide reshaping, a caption widening its card, or the strip or its
/// slides changing size, which happen at once.
struct StripScrolling: ViewModifier {
    @Binding var position: StripItem?
    @Binding var scroll: ScrollPosition
    let stops: StripStops
    let snapping: StripSnapping
    let tracked: TrackedScroll
    /// The project's slides, whose reshaping the strip follows.
    let slides: [Slide]
    /// A slide's export size, which a slide's shift is measured on.
    let slideSize: CGSize
    /// One slide's width on screen, and the strip's.
    let slideWidth: CGFloat
    let stripWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .scrollTargetBehavior(snapping)
            .scrollPosition($scroll)
            .onScrollGeometryChange(for: StripGeometry.self) { geometry in
                StripGeometry(geometry)
            } action: { old, new in
                let offset = new.offset
                tracked.shown = offset
                // Moved by the layout rather than a scroll, as when the screen turns and a wider
                // strip can't stay as far along its slides at their old width. `move` puts it back.
                guard new.isLaidOut(as: old) else {
                    return
                }
                tracked.offset = offset
                // Within a point counts, as a rest can land that near.
                if let destination = tracked.destination, abs(offset - destination) <= 1 {
                    tracked.destination = nil
                }
                report(stops.item(at: offset))
            }
            .onScrollPhaseChange { _, phase in
                tracked.isTouched = phase == .interacting
                // Settled, or taken by a finger, wherever it was headed.
                if phase == .idle || phase == .interacting {
                    tracked.destination = nil
                }
            }
            // One handler, so a position written from elsewhere and the slides changing with it are
            // settled in one order.
            .onChange(of: StripState(position: position, stops: stops, slides: slides, slideWidth: slideWidth, stripWidth: stripWidth)) { old, new in
                move(from: old, to: new)
            }
    }

    /// Brings an item written to `position` from elsewhere to the middle, or else keeps the item in
    /// the middle where it is as the slides change, moved along it as far as its layers shift. Once
    /// that item's gone, hands the middle to what took its place, which often rests where it was,
    /// so no scroll reports it.
    private func move(from old: StripState, to new: StripState) {
        // Only an item written from elsewhere, not one the strip reported.
        if new.position != old.position, let item = new.position, item != tracked.front,
           let offset = new.stops.offset(centering: item) {
            tracked.front = item
            scroll(to: offset, animated: true)
            return
        }
        guard new.stops != old.stops || new.slides != old.slides || new.stripWidth != old.stripWidth else {
            return
        }
        // Where an animated scroll is headed, rather than wherever it's got to and whatever it's
        // passing, which `tracked.front` follows.
        let base = tracked.destination ?? tracked.offset
        let rest = new.rest(from: old, at: base, slideSize: slideSize)
        // Even where it rests the same, since the new size may have moved it. Never animated, as a
        // strip the layout moved as the animation starts overshoots by as far.
        let isResized = new.slideWidth != old.slideWidth || new.stripWidth != old.stripWidth
        if rest.offset != base || isResized {
            // At once with a slide or a card reshaping at once, unless the strip is already on its way.
            scroll(to: rest.offset, animated: !isResized && (!rest.atOnce || tracked.destination != nil))
        }
        // The front `rest` kept, should it be gone, which the strip rests on at `base`.
        if let next = new.stops.front(replacing: old.stops.item(at: base), from: old.stops) {
            report(next)
        }
    }

    /// Animated in step with the slides moving around the one in front, or at once with whatever
    /// changes shape at once, so what's in view holds still.
    private func scroll(to offset: CGFloat, animated: Bool) {
        // At once, too, where the strip already is, which it never moves to reach, so a destination
        // there would never clear.
        guard animated, abs(offset - tracked.shown) > 1 else {
            // Ahead of the scroll's report, so a change before it builds on it.
            tracked.offset = offset
            tracked.destination = nil
            scroll.scrollTo(x: offset)
            return
        }
        tracked.destination = offset
        withAnimation {
            scroll.scrollTo(x: offset)
        }
    }

    private func report(_ item: StripItem?) {
        guard item != tracked.front else {
            return
        }
        tracked.front = item
        if position != item {
            position = item
        }
    }
}

/// Where the strip is and what's in its middle, as it last moved, which a scroll writes every
/// frame, so it redraws nothing.
nonisolated final class TrackedScroll {
    /// Where it was last scrolled to.
    var offset: CGFloat = 0
    /// Where it is, which a layout can move it from `offset`, until it's scrolled back.
    var shown: CGFloat = 0
    var front: StripItem?
    /// Where an animated scroll is headed, until the strip gets there, settles or a finger takes it,
    /// so a change while it moves builds on where it's going rather than where it's got to.
    var destination: CGFloat?
    /// Whether a finger is on it.
    var isTouched = false
}

/// Where the strip is, and what it's laid out in.
nonisolated struct StripGeometry: Equatable {
    let offset: CGFloat
    private let width: CGFloat
    private let contentWidth: CGFloat

    init(_ geometry: ScrollGeometry) {
        offset = geometry.contentOffset.x
        width = geometry.containerSize.width
        contentWidth = geometry.contentSize.width
    }

    func isLaidOut(as other: StripGeometry) -> Bool {
        (width, contentWidth) == (other.width, other.contentWidth)
    }
}

/// What moves the strip from elsewhere: an item written to its position, and the slides, whose
/// stops change with them, as they do with the slides' width on screen and their captions'.
nonisolated struct StripState: Equatable {
    let position: StripItem?
    let stops: StripStops
    let slides: [Slide]
    /// One slide's width on screen, and the strip's, which a layout can move the strip for alone.
    let slideWidth: CGFloat
    var stripWidth: CGFloat = 0

    /// Where the strip rests once the slides or their stops change from `old`'s, from `base` among
    /// those: the same part of the item there kept in the middle, whatever the slides' width, and
    /// moved along it as far as its layers shift if it reshaped, on slides that export at
    /// `slideSize`. Whether it moves there at once: as the slide reshapes, or as the layout alone
    /// changes, as a caption widens its card or the screen turns, which all happen at once.
    func rest(from old: StripState, at base: CGFloat, slideSize: CGSize) -> (offset: CGFloat, atOnce: Bool) {
        // Nothing moved, as when a photo lands, so a swipe under way goes on, rather than back to
        // the slide it's nearest.
        guard stops != old.stops || stripWidth != old.stripWidth else {
            return (base, true)
        }
        let front = old.stops.item(at: base) ?? old.stops.items.first
        let shift = layerShift(of: front, from: old, slideSize: slideSize)
        // The strip has no width until it's measured.
        let scale = old.slideWidth > 0 && slideWidth > 0 ? slideWidth / old.slideWidth : 1
        let offset = stops.offset(keeping: front, at: base, from: old.stops, scaledBy: scale, shiftedBy: (shift ?? 0) * slideWidth)
        return (offset, shift != nil || slides == old.slides)
    }

    /// How far across `item`'s layers shift as it reshapes from `old`'s, in slides, or nil when it
    /// isn't a slide that reshaped.
    private func layerShift(of item: StripItem?, from old: StripState, slideSize: CGSize) -> CGFloat? {
        guard case .slide(let slideID) = item,
              let before = old.slides.first(where: { $0.id == slideID }),
              let after = slides.first(where: { $0.id == slideID }) else {
            return nil
        }
        return after.shift(from: before, slideSize: slideSize)?.dx
    }
}
