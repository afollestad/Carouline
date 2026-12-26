//
//  DeletionMessages.swift
//  Carouline
//

import Foundation

extension [PlacedImage] {
    /// What's left of these photos once their copies are deleted, or nil without any, or where
    /// `tray`, which stays, has its own copy of each that isn't in the library.
    func originalsNote(keeping tray: [TrayPhoto] = []) -> String? {
        let originals = compactMap(\.assetIdentifier)
        if contains(where: { image in image.assetIdentifier == nil && !tray.contains { $0.matches(image) } }) {
            return "Photos that aren't in your library may have no other copy."
        }
        guard !originals.isEmpty, originals.count == count else {
            return nil
        }
        // Says "photo", since it can follow a sentence about a layer, and counts each once, since
        // the tray and the slides can hold copies of the same one.
        return Set(originals).count == 1 ? "The original photo stays in your library." : "The original photos stay in your library."
    }
}

extension Project {
    var deletionMessage: String {
        ["Its slides and the copies of its photos are deleted.", images.originalsNote()].compactMap(\.self).joined(separator: " ")
    }

    func deletionMessage(for slide: Slide) -> String {
        let photos = slide.cells.compactMap(\.image).count
        let layers = slide.layers.count
        guard photos > 0 || layers > 0 else {
            return slide.layout == .panorama ? "This panorama has no photo yet." : "This slide has no photos yet."
        }
        let photosText: String? = switch photos {
        case 0: nil
        case 1: "Its photo is removed."
        default: "Its \(photos) photos are removed."
        }
        let also = photos == 0 ? "" : " too"
        let layersText: String? = switch layers {
        case 0: nil
        case 1: "Its layer is deleted\(also)."
        default: "Its \(layers) layers are deleted\(also)."
        }
        return [photosText, layersText, slide.images.originalsNote(keeping: tray)].compactMap(\.self).joined(separator: " ")
    }
}

extension Layer {
    /// Nil for text, which has nothing more to say than the question does.
    var deletionMessage: String? {
        image.flatMap { [$0].originalsNote() }.map { "Its picture is removed from the project. \($0)" }
    }
}
