//
//  SlideExporter.swift
//  Carouline
//

import ImageIO
import UIKit

/// A slide written out for saving or sharing, with a small copy to preview it by.
nonisolated struct ExportedSlide: Identifiable, Sendable {
    let file: URL
    let thumbnail: CGImage?

    var id: URL { file }
}

/// A project's slides written out, and what they're missing.
nonisolated struct ExportResult: Sendable {
    let slides: [ExportedSlide]
    /// Cells with no photo, which export as the background.
    let emptyCells: Int
    /// Photos whose copies couldn't be read, which export as the background too.
    let missingPhotos: Int
    /// Layers' images whose copies couldn't be read, which are left out.
    let missingLayerImages: Int

    var files: [URL] {
        slides.map(\.file)
    }
}

/// Writes a project's slides out as images.
nonisolated protocol SlideExporting: Sendable {
    func export(_ project: Project) async throws -> ExportResult
}

/// Renders each slide at its shape's export size into a JPEG, a panorama into one for every slide
/// it spans, in a folder of its own under `ProjectPaths.exports`, named in order after the project.
nonisolated struct SlideExporter: SlideExporting {
    enum ExportError: Error {
        case unencodable
    }

    let paths: ProjectPaths
    /// Decodes a photo of a project at no more than a size, or nil when its copy is missing.
    let decode: @Sendable (PlacedImage, UUID, CGSize) -> CGImage?

    /// An exporter that reads photos from `paths`' copies.
    init(paths: ProjectPaths) {
        self.init(paths: paths) { image, projectID, size in
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(max(size.width, size.height).rounded(.up))
            ]
            let url = paths.imageFile(named: image.fileName, in: projectID)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
                return nil
            }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
    }

    init(paths: ProjectPaths, decode: @escaping @Sendable (PlacedImage, UUID, CGSize) -> CGImage?) {
        self.paths = paths
        self.decode = decode
    }

    @concurrent
    func export(_ project: Project) async throws -> ExportResult {
        // Earlier exports go now rather than when their sheet closed, since a share can still be
        // reading them after the sheet is gone.
        try? FileManager.default.removeItem(at: paths.exports)
        let folder = paths.exports.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Self.fileName(for: project.name)
        let digits = max(2, String(project.carouselSlideCount).count)
        var slides: [ExportedSlide] = []
        var missing = SlideRenderer.MissingImages()
        for slide in project.slides {
            try Task.checkCancellation()
            // One slide's decodes at a time, rather than all of them at once.
            try autoreleasepool {
                let rendered = try SlideRenderer.render(slide, size: project.aspectRatio.exportSize) { image, size in
                    decode(image, project.id, size)
                } piece: { image in
                    try Task.checkCancellation()
                    guard let data = image.jpegData(compressionQuality: 0.92) else {
                        throw ExportError.unencodable
                    }
                    // Numbered through the carousel, a panorama's pieces among the other slides.
                    let number = String(slides.count + 1).leftPadded(to: digits)
                    let file = folder.appending(path: "\(name) \(number).jpg", directoryHint: .notDirectory)
                    try data.write(to: file)
                    slides.append(ExportedSlide(file: file, thumbnail: Self.thumbnail(of: file)))
                }
                missing.photos += rendered.photos
                missing.layerImages += rendered.layerImages
            }
        }
        let emptyCells = project.slides.reduce(0) { count, slide in
            count + slide.cells.count { $0.image == nil }
        }
        return ExportResult(
            slides: slides,
            emptyCells: emptyCells,
            missingPhotos: missing.photos,
            missingLayerImages: missing.layerImages
        )
    }

    /// In UTF-16 units once decomposed, of which a file name holds 255. Fewer, since a unit can take
    /// three of the 1,024 bytes a whole path holds.
    private static let longestName = 160

    /// The project's name, safe as a file name, so shared files read as the project's.
    static func fileName(for name: String) -> String {
        // A leading dot hides a file.
        let leading = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        let visible = name
            .components(separatedBy: CharacterSet(charactersIn: "/:\\"))
            .joined(separator: "-")
            .unicodeScalars
            // A file can't be named with one iOS doesn't know, such as a newer version's emoji.
            .filter { $0.properties.generalCategory != .unassigned }
            .drop { leading.contains($0) }
        var length = 0
        let safe = String(visible)
            .prefix { character in
                // Foundation decomposes a file's name, which makes a Korean syllable up to three units.
                length += String(character).decomposedStringWithCanonicalMapping.utf16.count
                return length <= longestName
            }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return safe.isEmpty ? "Carouline" : safe
    }

    /// Large enough for the preview strip on a 3x screen.
    private static func thumbnail(of file: URL) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 480
        ]
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            return nil
        }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

nonisolated private extension String {
    func leftPadded(to width: Int) -> String {
        String(repeating: "0", count: max(0, width - count)) + self
    }
}
