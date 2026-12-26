//
//  PhotoLibrarySource.swift
//  Carouline
//

import Photos
import SwiftUI
import UIKit

/// Reads originals back from the photo library, to restore a copy that went missing.
nonisolated protocol PhotoLibrarySource: Sendable {
    /// Whether the library can be read with nothing put up to ask, as after the user allowed full access.
    var canReadWithoutAsking: Bool { get }
    /// Asks for access if the user hasn't been asked, and returns whether reading is allowed.
    func requestReadAccess() async -> Bool
    /// The asset's photo, upright, no larger than `maxPixelSize` on its longer side. Throws a
    /// `RestoreError` when the library doesn't show the asset, and any other error when it can't be
    /// read, as when it won't download from iCloud.
    func image(for assetIdentifier: String, maxPixelSize: Int) async throws -> UIImage
    /// The asset's photo as the picker gave it, with any edits, and with transparency where it
    /// has any, which a picture layer's copy keeps, turned as Photos shows it. Throws as
    /// `image(for:maxPixelSize:)` does.
    func imageData(for assetIdentifier: String) async throws -> Data
}

/// The device's photo library through PhotoKit.
nonisolated struct PhotoKitLibrary: PhotoLibrarySource {
    var canReadWithoutAsking: Bool {
        // Not `.limited`, where the first read of each launch asks whether to select more photos.
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
    }

    func requestReadAccess() async -> Bool {
        [.authorized, .limited].contains(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

    func image(for assetIdentifier: String, maxPixelSize: Int) async throws -> UIImage {
        let asset = try asset(for: assetIdentifier)
        let options = PHImageRequestOptions()
        // High quality alone calls back once, never with a degraded image first, which the
        // continuation could only take once. The original may be in iCloud only.
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.resizeMode = .exact
        // No larger than the original, which an exact resize would otherwise scale up to.
        let scale = min(1, Double(maxPixelSize) / Double(max(asset.pixelWidth, asset.pixelHeight, 1)))
        let size = CGSize(width: Double(asset.pixelWidth) * scale, height: Double(asset.pixelHeight) * scale)
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                continuation.resume(with: Self.result(image, info: info))
            }
        }
    }

    /// Off the main actor, since turning a photo copies all of it.
    @concurrent
    func imageData(for assetIdentifier: String) async throws -> Data {
        let asset = try asset(for: assetIdentifier)
        let options = PHImageRequestOptions()
        // Once, with the original, which may be in iCloud only, as edited, as the picker gave it.
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.version = .current
        let (data, orientation) = try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, orientation, info in
                continuation.resume(with: Self.result(data.map { ($0, orientation) }, info: info))
            }
        }
        return Self.turned(data, to: orientation)
    }

    /// The asset, or why the library doesn't show it: with limited access, PhotoKit can't tell one
    /// deleted from one the user hasn't shared.
    private func asset(for assetIdentifier: String) throws -> PHAsset {
        if let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetIdentifier], options: nil).firstObject {
            return asset
        }
        throw PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited ? RestoreError.notShared : .originalGone
    }

    /// What a request gave, or why it gave nothing, as its `info` tells.
    private static func result<Value>(_ value: Value?, info: [AnyHashable: Any]?) -> Result<Value, any Error> {
        value.map { .success($0) } ?? .failure(info?[PHImageErrorKey] as? any Error ?? CocoaError(.fileReadUnknown))
    }

    /// `data` marked with `orientation`, which Photos gives apart from it, for the rare photo whose
    /// own metadata says otherwise, rewriting its metadata alone. As it was when it can't be.
    static func turned(_ data: Data, to orientation: CGImagePropertyOrientation) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) else {
            return data
        }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard properties?[kCGImagePropertyOrientation] as? UInt32 ?? 1 != orientation.rawValue else {
            return data
        }
        let output = NSMutableData()
        let options = [kCGImageDestinationOrientation: orientation.rawValue] as CFDictionary
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil),
              CGImageDestinationCopyImageSource(destination, source, options, nil) else {
            return data
        }
        return output as Data
    }
}

/// A library of drawn photos, for previews and tests.
nonisolated struct MockPhotoLibrary: PhotoLibrarySource {
    var canReadWithoutAsking = true
    /// What the user answers when asked.
    var grantsAccess = true
    /// Identifiers of assets that still exist.
    var assets: Set<String> = []
    /// Those of them cut out of their backgrounds, stored as PNGs with transparency.
    var cutouts: Set<String> = []
    /// Those of them in iCloud only, which won't download.
    var undownloadable: Set<String> = []
    /// Whether the user shared only some of their photos, those in `assets`.
    var isLimited = false

    func requestReadAccess() async -> Bool {
        canReadWithoutAsking || grantsAccess
    }

    func image(for assetIdentifier: String, maxPixelSize: Int) async throws -> UIImage {
        try check(assetIdentifier)
        return try drawn(SampleImages.image(for: UUID(), width: 1600, height: 1200, maxPixelSize: maxPixelSize).map { UIImage(cgImage: $0) })
    }

    func imageData(for assetIdentifier: String) async throws -> Data {
        try check(assetIdentifier)
        if cutouts.contains(assetIdentifier) {
            return try drawn(SampleImages.sticker(for: UUID(), width: 600, height: 600).flatMap { UIImage(cgImage: $0).pngData() })
        }
        let image = SampleImages.image(for: UUID(), width: 1600, height: 1200)
        return try drawn(image.flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.9) })
    }

    private func check(_ assetIdentifier: String) throws {
        guard assets.contains(assetIdentifier) else {
            throw isLimited ? RestoreError.notShared : .originalGone
        }
        guard !undownloadable.contains(assetIdentifier) else {
            throw URLError(.notConnectedToInternet)
        }
    }

    private func drawn<Value>(_ value: Value?) throws -> Value {
        guard let value else {
            throw CocoaError(.fileReadUnknown)
        }
        return value
    }
}

extension EnvironmentValues {
    /// Where missing photos are restored from.
    @Entry var photoLibrary: any PhotoLibrarySource = PhotoKitLibrary()
}
