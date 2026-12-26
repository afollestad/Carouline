//
//  PickedPhotoTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

struct PickedPhotoTests {
    @Test func copiesAPhotoWithALongName() {
        let file = URL(filePath: "/photos/" + String(repeating: "a", count: 246) + ".heic")

        let name = PickedPhoto.copyName(for: file)

        #expect(name.count == 41)
        #expect(name.hasSuffix(".heic"))
        #expect(PickedPhoto.copyName(for: file) != name)
    }

    @Test func copiesAPhotoWithoutAnExtension() {
        #expect(UUID(uuidString: PickedPhoto.copyName(for: URL(filePath: "/photos/IMG_1"))) != nil)
    }
}
