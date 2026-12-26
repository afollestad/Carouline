//
//  BackgroundTime.swift
//  Carouline
//

import UIKit

/// Asks iOS to keep the app running while photos are on their way in, or changes or exported slides
/// are being saved, for the half minute or so it allows once the app leaves the screen. Suspended in
/// the middle of an import, and then closed, the app would lose the photo without a word.
final class BackgroundTime {
    /// Begins a background task, given what to run if iOS cuts it short. Returns what ends it, or
    /// nil if iOS refuses one.
    typealias Begin = (_ expired: @escaping @MainActor @Sendable () -> Void) -> (() -> Void)?

    private let begin: Begin
    private var pending = 0
    private var end: (() -> Void)?

    /// Does nothing unless given `begin`, as in previews and tests.
    init(begin: @escaping Begin = { _ in nil }) {
        self.begin = begin
    }

    static func live() -> BackgroundTime {
        BackgroundTime { expired in
            let task = UIApplication.shared.beginBackgroundTask(expirationHandler: expired)
            return task == .invalid ? nil : { UIApplication.shared.endBackgroundTask(task) }
        }
    }

    /// Counts one more thing pending, until `release()`.
    func hold() {
        pending += 1
        if pending == 1 {
            resume()
        }
    }

    func release() {
        pending -= 1
        if pending == 0 {
            stop()
        }
    }

    /// Begins another task if iOS cut the last one short with work still pending, which the app
    /// goes on with once it's back on screen.
    func resume() {
        guard pending > 0, end == nil else {
            return
        }
        end = begin { [weak self] in self?.stop() }
    }

    private func stop() {
        end?()
        end = nil
    }
}
