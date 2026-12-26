//
//  TrailingClipTests.swift
//  CaroulineTests
//

import SwiftUI
import Testing
@testable import Carouline

struct TrailingClipTests {
    @Test(arguments: [1, 0.5])
    func endsAtTheTrailingEdgeOnceScaled(scale: CGFloat) {
        let rect = CGRect(x: 0, y: 0, width: 400, height: 200)
        let edge = TrailingClip(isClipping: true, scale: scale).path(in: rect).boundingRect.maxX
        #expect((edge - rect.midX) * scale + rect.midX == rect.maxX)
    }
}
