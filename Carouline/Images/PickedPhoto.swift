//
//  PickedPhoto.swift
//  Carouline
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A photo from the picker, received as a file so a large original never has to fit in memory.
nonisolated struct PickedPhoto: Transferable {
    /// Its copy, or why it couldn't be made, which Core Transferable would replace with an error of
    /// its own that says nothing, not even that the device is full.
    let copy: Result<URL, any Error>

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            // The received file goes when this returns, so it's copied somewhere the launch
            // sweep empties, in case the import never finishes.
            PickedPhoto(copying: received.file, into: ProjectPaths.live.imports)
        }
    }

    init(copying file: URL, into folder: URL) {
        copy = Result {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: Self.copyName(for: file), directoryHint: .notDirectory)
            try FileManager.default.copyItem(at: file, to: url)
            return url
        }
    }

    /// Keeps only the extension, which ImageIO takes as a hint to the format, since a long name leaves no room for a UUID.
    static func copyName(for file: URL) -> String {
        let name = UUID().uuidString
        return file.pathExtension.isEmpty ? name : "\(name).\(file.pathExtension)"
    }
}
