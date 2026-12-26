//
//  ImageImporter.swift
//  Carouline
//

import ImageIO
import UIKit
import UniformTypeIdentifiers

/// A photo on its way into a project.
nonisolated enum PhotoSource: Sendable {
    /// A file, as the photo picker hands one over.
    case file(URL)
    /// A camera capture, which never reaches a file.
    case image(UIImage)
    /// A library original's data, as stored.
    case data(Data)
}

/// Makes the app's own copy of a photo: upright, no larger than its slides can use, as a JPEG,
/// or as a PNG for a layer's picture with transparency to keep.
nonisolated enum ImageImporter {
    /// Room for a full zoom into the smallest cells of a preset's 1080-pixel export, while a
    /// 48-megapixel photo's copy stays near a tenth of its size. A wider export's copies keep
    /// more, in step with its width, within `maximumPixels`.
    static let maximumPixelSize = 3072
    /// A layer's picture at its largest in a preset's export: its longer side half a slide at its
    /// natural size, `LayerGeometry.pictureSide`, times the largest scale, which is four. A wider
    /// export's keep more, as cells' copies do.
    static let maximumLayerPixelSize = 2160
    /// About 96 MB decoded, the most of a photo any copy keeps, so one nearer square isn't kept
    /// whole for a panorama or a wide export.
    static let maximumPixels = 24_000_000.0
    /// The most pixels a JPEG's side can have.
    private static let maximumJPEGSide = 65_535

    /// The most of a photo a copy keeps.
    struct CopyLimit: Hashable, Sendable {
        /// The export width of the project's slides, which every limit grows with.
        let slideWidth: Int
        /// The export height of the project's slides, which a panorama of the photo fills.
        let slideHeight: Int
        /// Whether the copy fills a panorama rather than a cell.
        let isPanorama: Bool

        /// The longer side of the copy of an upright `width` by `height` photo. A panorama's copy
        /// keeps up to the widest panorama's export, within `maximumPixels`. So does a cell's
        /// when the photo is too wide for a cell's usual copy to fill a panorama of these slides,
        /// so it stays sharp if the slide becomes one; any other cell's keeps
        /// `maximumPixelSize`. Both grow with slides wider than a preset's, a cell's within
        /// `maximumPixels` too, except for a photo of unknown size. A photo so tall that its copy
        /// would be narrower than a slide, as a full-page screenshot is, keeps up to
        /// `maximumPixels` whichever it fills.
        func longestSide(width: Int, height: Int) -> Int {
            let scale = ImageImporter.scale(forSlideWidth: slideWidth)
            let cellSide = Int(Double(maximumPixelSize) * scale)
            // As wide as the widest panorama's export.
            let panoramaSide = Int(Double(AspectRatio.presetWidth * Slide.panoramaSpans.upperBound) * scale)
            guard width > 0, height > 0 else {
                return isPanorama ? panoramaSide : cellSide
            }
            let budget = budgetedSide(width: width, height: height)
            let side = min(cellSide, budget)
            let isWide = width * slideHeight > height * side
            let usual = isPanorama || isWide ? min(panoramaSide, budget) : side
            let isNarrow = width * usual < slideWidth * height
            return isNarrow ? min(budget, maximumJPEGSide) : usual
        }
    }

    /// The longer side of a layer's copy of an upright `width` by `height` picture.
    static func layerLongestSide(width: Int, height: Int, slideWidth: Int) -> Int {
        let side = Int(Double(maximumLayerPixelSize) * scale(forSlideWidth: slideWidth))
        guard width > 0, height > 0 else {
            return side
        }
        return min(side, budgetedSide(width: width, height: height))
    }

    /// How many times a preset's width slides `slideWidth` pixels wide are, and never less than
    /// once, so a narrow export's copies stay as sharp as a preset's.
    private static func scale(forSlideWidth slideWidth: Int) -> Double {
        max(1, Double(slideWidth) / Double(AspectRatio.presetWidth))
    }

    /// The longer side that keeps an upright `width` by `height` image, both more than zero,
    /// within `maximumPixels`.
    private static func budgetedSide(width: Int, height: Int) -> Int {
        let aspect = Double(max(width, height)) / Double(min(width, height))
        return Int((maximumPixels * aspect).squareRoot())
    }

    enum ImportError: Error {
        case unreadable
        case unwritable
    }

    /// A copy written out: its pixel size, upright, and how it's encoded.
    struct Copy: Hashable, Sendable {
        let size: CGSize
        let format: ImageFileFormat
    }

    /// Writes `source`'s copy, within `limit`, to `destination`.
    @concurrent
    static func makeCopy(of source: PhotoSource, at destination: URL, limit: CopyLimit) async throws -> Copy {
        let image = try upright(source, longestSide: limit.longestSide)
        try write(image, to: destination, format: .jpeg)
        return Copy(size: CGSize(width: image.width, height: image.height), format: .jpeg)
    }

    /// Writes `source`'s copy for a layer to `destination`, no larger than a layer draws on slides
    /// `slideWidth` pixels wide: a PNG when a file or a library original has transparency to keep,
    /// as a sticker or a logo cut out of its background does, and otherwise a JPEG, which is far
    /// smaller. A camera capture has none to keep.
    @concurrent
    static func makeLayerCopy(of source: PhotoSource, at destination: URL, slideWidth: Int) async throws -> Copy {
        let image = try upright(source) { width, height in
            layerLongestSide(width: width, height: height, slideWidth: slideWidth)
        }
        let format: ImageFileFormat = hasTransparency(image) ? .png : .jpeg
        try write(image, to: destination, format: format)
        return Copy(size: CGSize(width: image.width, height: image.height), format: format)
    }

    /// Whether any of `image`'s pixels is less than opaque. An alpha channel alone doesn't say,
    /// since screenshots and many other opaque PNGs carry one.
    static func hasTransparency(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        default:
            break
        }
        let width = image.width
        let height = image.height
        // Color too, since an alpha-only context gets a 16-bit image's last pixel wrong.
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 4 * width,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return true
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else {
            return true
        }
        let bytes = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: 4 * width * height)
        return stride(from: 3, to: bytes.count, by: 4).contains { bytes[$0] < .max }
    }

    /// `source` decoded upright, its longer side no more than `longestSide` gives for its upright
    /// width and height.
    private static func upright(_ source: PhotoSource, longestSide: (Int, Int) -> Int) throws -> CGImage {
        let imageSource: CGImageSource? = switch source {
        case .file(let url):
            CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        case .image(let image):
            // JPEG data keeps the capture's orientation as EXIF, which the thumbnail below applies.
            image.jpegData(compressionQuality: 1).flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        case .data(let data):
            CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        }
        guard let imageSource else {
            throw ImportError.unreadable
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]
        let storedWidth = properties?[kCGImagePropertyPixelWidth] as? Int ?? 0
        let storedHeight = properties?[kCGImagePropertyPixelHeight] as? Int ?? 0
        // EXIF orientations 5 to 8 turn the photo a quarter, so it stands the other way up.
        let isTurned = (5...8).contains(properties?[kCGImagePropertyOrientation] as? Int ?? 1)
        let width = isTurned ? storedHeight : storedWidth
        let height = isTurned ? storedWidth : storedHeight
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Bakes the EXIF orientation into the pixels, so the copy needs none.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            // A copy left in an HDR color space changes brightness when it's blurred, since Core
            // Graphics and Core Image convert one differently.
            kCGImageSourceDecodeRequest: kCGImageSourceDecodeToSDR,
            kCGImageSourceThumbnailMaxPixelSize: longestSide(width, height)
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary) else {
            throw ImportError.unreadable
        }
        return image
    }

    /// Encodes `image` in `format`, keeping its color profile, so a wide-gamut photo stays wide.
    /// A PNG keeps its transparency; a JPEG has none, and ImageIO flattens it onto white.
    static func write(_ image: CGImage, to destination: URL, format: ImageFileFormat, quality: Double = 0.9) throws {
        let type = switch format {
        case .jpeg: UTType.jpeg
        case .png: UTType.png
        }
        guard let output = CGImageDestinationCreateWithURL(destination as CFURL, type.identifier as CFString, 1, nil) else {
            throw ImportError.unwritable
        }
        let options = format == .jpeg ? [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary : nil
        CGImageDestinationAddImage(output, image, options)
        guard CGImageDestinationFinalize(output) else {
            throw ImportError.unwritable
        }
    }
}
