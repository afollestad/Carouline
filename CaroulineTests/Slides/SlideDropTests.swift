//
//  SlideDropTests.swift
//  CaroulineTests
//

import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Carouline

@MainActor
struct SlideDropTests {
    private func provider(of types: UTType...) -> NSItemProvider {
        let provider = NSItemProvider()
        for type in types {
            provider.registerDataRepresentation(for: type) { completion in
                completion(Data(), nil)
                return nil
            }
        }
        return provider
    }

    /// Photos dropped with a file of JSON beside them, as from Files, are still photos.
    @Test func takesImagesOverAnyJSONWithThem() throws {
        let (json, jpeg, heic) = (provider(of: .json), provider(of: .jpeg), provider(of: .heic))

        guard case .images(let images) = SlideDrop.Content([json, jpeg, heic]) else {
            Issue.record("Not taken as images")
            return
        }
        #expect(images == [jpeg, heic])
    }

    @Test func takesTheAppsOwnDragAsAPhotoToMove() {
        let own = NSItemProvider()
        own.register(HeldPhoto.tray(projectID: UUID(), photoID: UUID()))

        guard case .held(let held) = SlideDrop.Content([own]) else {
            Issue.record("Not taken as the app's own")
            return
        }
        #expect(held == own)
    }

    @Test func takesNothingElse() {
        if SlideDrop.Content([provider(of: .plainText)]) != nil {
            Issue.record("Taken")
        }
    }
}
