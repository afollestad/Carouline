//
//  FailureAlertsTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

@MainActor
struct FailureAlertsTests {
    private let library = ProjectLibrary(store: MockProjectStore())
    private let screen = UUID()
    private let sheet = UUID()

    /// The alerts of a window with its screen up, and a failure to show.
    private func alerts() -> FailureAlerts {
        let alerts = FailureAlerts(library: library)
        alerts.appeared(screen)
        library.report(LibraryFailure(kind: .importPhoto, error: CocoaError(.fileReadUnknown)))
        return alerts
    }

    @Test func onlyWhatsOnTopShowsAFailure() {
        let alerts = alerts()
        #expect(alerts.failure(for: screen) != nil)

        alerts.appeared(sheet)
        #expect(alerts.failure(for: screen) == nil)
        #expect(alerts.failure(for: sheet) != nil)

        alerts.disappeared(sheet)
        #expect(alerts.failure(for: screen) != nil)
    }

    /// The screen under the camera goes as it opens, and appears again before it has closed.
    @Test func aHoldOutlastsTheScreenAppearingAgainUnderIt() {
        let alerts = alerts()
        let camera = UUID()
        alerts.hold(camera)
        alerts.disappeared(screen)

        alerts.appeared(screen)
        #expect(alerts.failure(for: screen) == nil)

        alerts.release(camera)
        #expect(alerts.failure(for: screen) != nil)
    }

    /// As on a full phone, where an import and the save after it can fail together.
    @Test func aSecondFailureWaitsForTheFirstToBeSeen() throws {
        let alerts = alerts()
        let first = try #require(alerts.failure(for: screen))
        library.report(LibraryFailure(kind: .write, error: CocoaError(.fileWriteOutOfSpace)))
        library.report(LibraryFailure(kind: .importPhoto, error: CocoaError(.fileReadUnknown)))
        #expect(alerts.failure(for: screen)?.id == first.id)

        library.dismiss(first)
        let second = try #require(alerts.failure(for: screen))
        #expect(second.kind == .write)

        library.dismiss(second)
        #expect(alerts.failure(for: screen) == nil)
    }

    @Test func aRepeatedAppearanceKeepsItsPlace() {
        let alerts = alerts()
        alerts.appeared(sheet)

        alerts.appeared(screen)
        #expect(alerts.failure(for: sheet) != nil)

        alerts.disappeared(sheet)
        #expect(alerts.failure(for: screen) != nil)
    }
}
