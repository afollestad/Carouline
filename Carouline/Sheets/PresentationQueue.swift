//
//  PresentationQueue.swift
//  Carouline
//

import SwiftUI

/// The one thing open over a screen, and what opens once it's gone. A presentation asked for
/// while another is up, or still on its way out, never shows, and its state stays set. That can
/// happen behind a sheet that leaves the screen in reach, so an ask closes what's open first, and
/// waits for its content to go.
struct PresentationQueue<Item: Hashable> {
    /// What's open, or opening.
    private(set) var current: Item?
    /// What opens once nothing is on screen.
    private(set) var pending: Item?
    /// Whose content is on screen, on its way out included. A set rather than a count, since
    /// SwiftUI can repeat an appearance.
    private var onScreen: Set<Item> = []

    /// Opens `item`, or, while another is open or closing, closes that and holds `item` back until
    /// it has gone, in place of any held back already. Asking for what's open changes nothing, and
    /// asking again for what never showed opens it afresh. Whatever replaces one that never showed
    /// waits for the screen to call `presentPending()` as `pending` changes, once SwiftUI has seen
    /// the old one closed.
    mutating func present(_ item: Item) {
        guard current != item || !onScreen.contains(item) else {
            return
        }
        if current == nil, onScreen.isEmpty {
            current = item
            pending = nil
        } else {
            pending = item
            current = nil
        }
    }

    /// Opens what `present(_:)` held back, unless something is still on screen.
    mutating func presentPending() {
        guard onScreen.isEmpty, let pending else {
            return
        }
        self.pending = nil
        current = pending
    }

    mutating func appeared(_ item: Item) {
        onScreen.insert(item)
    }

    /// Whether something that matches is on screen, on its way out included.
    func isShowing(where matches: (Item) -> Bool) -> Bool {
        onScreen.contains(where: matches)
    }

    /// Closes `item`, however it went, since SwiftUI doesn't always say so, then opens what waited
    /// for it.
    mutating func disappeared(_ item: Item) {
        onScreen.remove(item)
        dismiss(item)
        presentPending()
    }

    /// Closes `item` as its presentation is dismissed, leaving alone one opened since.
    mutating func dismiss(_ item: Item) {
        dismiss { $0 == item }
    }

    /// Closes what's open if `matches` says it's the presentation being dismissed, reporting
    /// whether it did, so a tap can close what's open or else do what it otherwise would.
    @discardableResult
    mutating func dismiss(where matches: (Item) -> Bool) -> Bool {
        guard let current, matches(current) else {
            return false
        }
        self.current = nil
        return true
    }
}

extension View {
    /// Tells `presenter` while this view, `item`'s content, is on screen.
    func reports<Item: Hashable>(_ item: Item, to presenter: Binding<PresentationQueue<Item>>) -> some View {
        onAppear { presenter.wrappedValue.appeared(item) }
            .onDisappear { presenter.wrappedValue.disappeared(item) }
    }
}
