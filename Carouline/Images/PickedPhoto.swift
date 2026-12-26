//
//  PickedPhoto.swift
//  Carouline
//

import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A photo from the picker, received as a file so a large original never has to fit in memory.
nonisolated struct PickedPhoto: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            // The received file goes when this returns, so it's copied somewhere the launch
            // sweep empties, in case the import never finishes.
            let folder = ProjectPaths.live.imports
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: copyName(for: received.file), directoryHint: .notDirectory)
            try FileManager.default.copyItem(at: received.file, to: url)
            return PickedPhoto(url: url)
        }
    }

    /// Keeps only the extension, which ImageIO takes as a hint to the format, since a long name leaves no room for a UUID.
    static func copyName(for file: URL) -> String {
        let name = UUID().uuidString
        return file.pathExtension.isEmpty ? name : "\(name).\(file.pathExtension)"
    }
}
