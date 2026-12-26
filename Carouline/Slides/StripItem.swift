//
//  StripItem.swift
//  Carouline
//

import Foundation

/// Something the strip can scroll to: a slide, or the button after the last one.
nonisolated enum StripItem: Hashable {
    case slide(UUID)
    case add
}

extension Project {
    /// The slide in the middle of the strip at `position`, which lights the backdrop.
    func frontSlide(at position: StripItem?) -> Slide? {
        switch position {
        case .slide(let slideID): slides.first { $0.id == slideID } ?? slides.first
        case .add: slides.last
        case nil: slides.first
        }
    }

    /// Whether slide `slideID` is in the middle of the strip at `position`, which with none set
    /// yet rests on the first slide.
    func isFront(_ slideID: UUID, at position: StripItem?) -> Bool {
        (position ?? slides.first.map { .slide($0.id) }) == .slide(slideID)
    }
}
