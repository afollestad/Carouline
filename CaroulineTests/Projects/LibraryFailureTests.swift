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
    /// A full device isn't the photo's fault, and trying again there does nothing until there's room.
    @Test(arguments: [
        ImageImporter.ImportError.unwritable,
        CocoaError(.fileWriteOutOfSpace),
        POSIXError(.ENOSPC),
        PHPhotosError(.notEnoughSpace),
        CocoaError(.fileWriteUnknown, userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)])
    ] as [any Error])
    func saysWhenACopyCouldntBeSaved(_ error: any Error) {
        for kind in [LibraryFailure.Kind.importPhoto, .restorePhoto, .saveSlides] {
            #expect(LibraryFailure(kind: kind, error: error).message.contains("Free up some space"))
        }
    }

    @Test func saysWhenSlidesDidntReachPhotos() {
        let failure = LibraryFailure(kind: .saveSlides, error: CocoaError(.fileWriteUnknown))
        #expect(failure.title == "Couldn't Save Slides")
        #expect(failure.message == "Carouline couldn't save the slides to Photos. Try again.")
    }

    @Test(arguments: [ImageImporter.ImportError.unreadable, CocoaError(.fileReadUnknown), URLError(.notConnectedToInternet)] as [any Error])
    func saysWhenAPhotoCouldntBeRead(_ error: any Error) {
        #expect(LibraryFailure(kind: .importPhoto, error: error).message.contains("couldn't read that photo"))
        #expect(LibraryFailure(kind: .restorePhoto, error: error).message.contains("couldn't read the original"))
    }
}
