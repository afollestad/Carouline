//
//  BackgroundTimeTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

@MainActor
struct BackgroundTimeTests {
    private let tasks = BackgroundTasks()

    @Test func oneTaskSpansOverlappingWork() {
        let time = tasks.time()

        time.hold()
        time.hold()
        time.release()
        #expect(tasks.begun == 1)
        #expect(tasks.isRunning)

        time.release()
        #expect(!tasks.isRunning)
        time.hold()
        #expect(tasks.begun == 2)
    }

    /// iOS closes an app that keeps a task past its end.
    @Test func endsATaskCutShortAndBeginsAnotherWithWorkStillPending() {
        let time = tasks.time()
        time.hold()

        tasks.expire?()
        #expect(!tasks.isRunning)
        time.hold()
        #expect(!tasks.isRunning)

        time.resume()
        #expect(tasks.isRunning)
        time.release()
        time.release()
        #expect(!tasks.isRunning)
        time.resume()
        #expect(tasks.begun == 2)
    }

    @Test func importsAndSavesHoldBackgroundTime() async {
        let project = Project(name: "Trip", aspectRatio: .square, slides: [Slide(layout: .single)])
        let library = ProjectLibrary(store: CountingStore(), projects: [project], backgroundTime: tasks.time())
        let cell = CellAddress(projectID: project.id, slideID: project.slides[0].id, index: 0)
        let load: @Sendable () async -> PhotoSource? = { [tasks] in
            await tasks.noteLoading()
            return nil
        }

        await library.importPhoto(into: cell, assetIdentifier: nil, from: load)
        await library.importToTray([IncomingPhoto(assetIdentifier: nil, load: load)], in: project.id)
        #expect(tasks.wasRunningWhileLoading == [true, true])
        #expect(!tasks.isRunning)

        let begun = tasks.begun
        await library.importToTray((1...12).map { _ in IncomingPhoto(assetIdentifier: nil) { nil } }, in: project.id)
        #expect(tasks.begun == begun + 1)

        library.rename(project.id, to: "Holiday")
        #expect(tasks.isRunning)
        await library.flush()
        #expect(!tasks.isRunning)
    }
}

/// Stands in for iOS's background tasks.
@MainActor
private final class BackgroundTasks {
    private(set) var begun = 0
    private(set) var isRunning = false
    private(set) var expire: (() -> Void)?
    private(set) var wasRunningWhileLoading: [Bool] = []

    func time() -> BackgroundTime {
        BackgroundTime { [self] expired in
            begun += 1
            isRunning = true
            expire = expired
            return { self.isRunning = false }
        }
    }

    func noteLoading() {
        wasRunningWhileLoading.append(isRunning)
    }
}
