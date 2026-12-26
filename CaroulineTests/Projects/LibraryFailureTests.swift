//
//  LibraryFailureTests.swift
//  CaroulineTests
//

import Foundation
import Photos
import Testing
@testable import Carouline

@MainActor
struct LibraryFailureTests {
    /// A full device isn't the photo's fault, so neither message says it couldn't be read.
    @Test(arguments: [
        ImageImporter.ImportError.unwritable,
        CocoaError(.fileWriteOutOfSpace),
        POSIXError(.ENOSPC),
        PHPhotosError(.notEnoughSpace),
        CocoaError(.fileWriteUnknown, userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)])
    ] as [any Error])
    func saysWhenACopyCouldntBeSaved(_ error: any Error) {
        for kind in [LibraryFailure.Kind.importPhoto, .restorePhoto] {
            #expect(LibraryFailure(kind: kind, error: error).message.contains("Free up some space"))
        }
    }

    @Test(arguments: [ImageImporter.ImportError.unreadable, CocoaError(.fileReadUnknown), URLError(.notConnectedToInternet)] as [any Error])
    func saysWhenAPhotoCouldntBeRead(_ error: any Error) {
        #expect(LibraryFailure(kind: .importPhoto, error: error).message.contains("couldn't read that photo"))
        #expect(LibraryFailure(kind: .restorePhoto, error: error).message.contains("couldn't read the original"))
    }
}
