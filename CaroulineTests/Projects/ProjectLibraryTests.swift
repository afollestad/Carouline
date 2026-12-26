//
//  ProjectLibraryTests.swift
//  CaroulineTests
//

import Foundation
import Testing
@testable import Carouline

@MainActor
struct ProjectLibraryTests {
    private let temporary = TemporaryDirectory("ProjectLibraryTests")

    private var paths: ProjectPaths {
        ProjectPaths(
            root: temporary.url.appending(path: "Support", directoryHint: .isDirectory),
            temporary: temporary.url.appending(path: "tmp", directoryHint: .isDirectory)
        )
    }

    private func makeLibrary() async -> ProjectLibrary {
        let library = ProjectLibrary(store: ProjectStore(paths: paths))
        await library.load()
        return library
    }

    /// What a later launch reads back.
    private func reloaded() async -> [Project] {
        await ProjectStore(paths: paths).loadAll().projects
    }

    @Test func namesNewProjectsAfterTheFirstFreeNumber() async {
        let library = await makeLibrary()
        let first = library.createProject(aspectRatio: .portrait)
        let second = library.createProject(aspectRatio: .square)
        _ = library.createProject(aspectRatio: .story)
        library.delete(second.id)

        #expect(first.name == "Untitled")
        #expect(second.name == "Untitled 2")
        #expect(library.createProject(aspectRatio: .landscape).name == "Untitled 2")
        await library.flush()
    }

    @Test func savesChangesInTheOrderTheyWereMade() async {
        let library = await makeLibrary()
        let project = library.createProject(aspectRatio: .portrait)
        library.rename(project.id, to: "First")
        library.rename(project.id, to: "Second")
        await library.flush()

        #expect(await reloaded().map(\.name) == ["Second"])
    }

    @Test func trimsNamesAndIgnoresBlankOnes() async {
        let library = await makeLibrary()
        let project = library.createProject(aspectRatio: .portrait)
        library.rename(project.id, to: "  Lisbon \n")
        library.rename(project.id, to: "   ")

        #expect(library.project(project.id)?.name == "Lisbon")
        await library.flush()
    }

    @Test func keepsTheLatestChangeFirst() async {
        let library = await makeLibrary()
        let older = library.createProject(aspectRatio: .portrait)
        let newer = library.createProject(aspectRatio: .square)
        library.rename(older.id, to: "Changed")

        #expect(library.projects.map(\.id) == [older.id, newer.id])
        await library.flush()
    }

    @Test func deletingBeforeTheFirstSaveLandsLeavesNothing() async {
        let library = await makeLibrary()
        let project = library.createProject(aspectRatio: .portrait)
        library.rename(project.id, to: "Doomed")
        library.delete(project.id)
        await library.flush()

        #expect(library.projects.isEmpty)
        #expect(await reloaded().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: paths.folder(for: project.id).path(percentEncoded: false)))
    }

    @Test func deletesDroppedImagesOnceTheChangeIsSaved() async throws {
        let library = await makeLibrary()
        let project = library.createProject(aspectRatio: .portrait)
        let image = PlacedImage(assetIdentifier: nil, pixelWidth: 10, pixelHeight: 10)
        try FileManager.default.createDirectory(at: paths.imports, withIntermediateDirectories: true)
        let copy = paths.imports.appending(path: "copy.jpg")
        try Data([0xFF, 0xD8]).write(to: copy)
        await library.flush()
        #expect(try await library.store.adoptImage(at: copy, as: image.fileName, in: project.id))
        library.update(project.id) { $0.slides = [Slide(layout: .single, cells: [Cell(image: image)])] }

        library.update(project.id, deletingImages: [image]) { $0.slides = [] }
        await library.flush()

        #expect(await reloaded().first?.slides.isEmpty == true)
        #expect(!FileManager.default.fileExists(atPath: paths.imageFile(named: image.fileName, in: project.id).path(percentEncoded: false)))
    }

    /// Every window asks the library to load, and a second load would sweep again.
    @Test func loadsOnceHoweverManyWindowsAsk() async {
        let store = CountingStore()
        let library = ProjectLibrary(store: store)
        async let first: Void = library.load()
        async let second: Void = library.load()
        _ = await (first, second)
        await library.load()

        #expect(await store.loads == 1)
        #expect(library.isLoaded)
    }

    /// Placeholders stand in for the projects on disk until the library loads them.
    @Test func expectsTheProjectsOnDisk() async throws {
        let store = ProjectStore(paths: paths)
        try await store.save(Project(name: "First", aspectRatio: .portrait))
        try await store.save(Project(name: "Second", aspectRatio: .square))

        #expect(ProjectLibrary(store: ProjectStore(paths: paths)).expectedCount == 2)
    }

    /// A fresh install's first load adds the sample, with a placeholder standing in for it while
    /// it's drawn, and a later launch finds the same one rather than adding another.
    @Test func addsTheSampleOnFirstLoad() async {
        let sample = TestSample.project
        let library = ProjectLibrary(store: ProjectStore(paths: paths), makeSample: { sample })
        #expect(library.expectedCount == 1)

        await library.load()
        #expect(library.projects == [sample])

        let relaunched = ProjectLibrary(store: ProjectStore(paths: paths), makeSample: { sample })
        #expect(relaunched.expectedCount == 1)
        await relaunched.load()
        #expect(relaunched.projects == [sample])
    }

    @Test func expectsNoSampleOnceItsBeenAdded() async {
        let library = ProjectLibrary(store: ProjectStore(paths: paths), makeSample: { TestSample.project })
        await library.load()
        library.delete(TestSample.project.id)
        await library.flush()

        let relaunched = ProjectLibrary(store: ProjectStore(paths: paths), makeSample: { TestSample.project })
        #expect(relaunched.expectedCount == 0)
        await relaunched.load()
        #expect(relaunched.projects.isEmpty)
    }

    /// An update finds the user's projects, so it adds no sample beside them.
    @Test func addsNoSampleBesideProjects() async throws {
        try await ProjectStore(paths: paths).save(Project(name: "Mine", aspectRatio: .square))
        let library = ProjectLibrary(store: ProjectStore(paths: paths), makeSample: { TestSample.project })
        #expect(library.expectedCount == 1)

        await library.load()
        #expect(library.projects.map(\.name) == ["Mine"])
    }

    /// A sample that can't be written leaves the empty state, without an alert for something the
    /// user never asked for.
    @Test func loadsDespiteASampleThatFails() async {
        let library = ProjectLibrary(store: FailingStore(), makeSample: { TestSample.project })
        await library.load()

        #expect(library.isLoaded)
        #expect(library.projects.isEmpty)
        #expect(library.failures.isEmpty)
    }

    @Test func reportsAWriteThatFails() async {
        let library = ProjectLibrary(store: FailingStore(), projects: [])
        _ = library.createProject(aspectRatio: .portrait)
        await library.flush()

        #expect(library.failures.first?.kind == .write)
    }

    /// Otherwise the next launch loads what was on disk before the save that failed.
    @Test func aLaterSaveBringsAProjectWhoseSaveFailedUpToDate() async {
        let store = FailingStore()
        let library = ProjectLibrary(store: store, projects: [])
        let failed = library.createProject(aspectRatio: .portrait)
        library.rename(failed.id, to: "Renamed")
        let other = library.createProject(aspectRatio: .square)
        await library.flush()
        library.failures.forEach(library.dismiss)

        await store.setFailing(false)
        library.rename(other.id, to: "Other")
        await library.flush()

        #expect(await store.projects == Dictionary(uniqueKeysWithValues: library.projects.map { ($0.id, $0) }))
        #expect(library.projects.map(\.name) == ["Other", "Renamed"])
        #expect(library.failures.isEmpty)
    }

    /// As after making room on a full phone, with the alert still waiting behind another.
    @Test func saysNothingOfAFailedSaveOnceItsSaved() async {
        let store = FailingStore()
        let library = ProjectLibrary(store: store, projects: [])
        library.report(LibraryFailure(kind: .importPhoto, error: CocoaError(.fileWriteOutOfSpace)))
        _ = library.createProject(aspectRatio: .portrait)
        await library.flush()
        #expect(library.failures.map(\.kind) == [.importPhoto, .write])

        await store.setFailing(false)
        library.retryFailedWrites()
        await library.flush()

        #expect(library.failures.map(\.kind) == [.importPhoto])
    }

    @Test func neverSavesADeletedProjectAgain() async {
        let store = FailingStore()
        let library = ProjectLibrary(store: store, projects: [])
        let failed = library.createProject(aspectRatio: .portrait)
        library.delete(failed.id)
        await library.flush()

        await store.setFailing(false)
        library.retryFailedWrites()
        await library.flush()

        #expect(await store.saves == 0)
        #expect(await store.deletes == [failed.id])
    }

    @Test func triesAFailedDeleteOfAnUnreadableProjectAgain() async {
        let store = FailingStore()
        let id = UUID()
        let unreadable = UnreadableProject(folder: .temporaryDirectory.appending(path: id.uuidString), reason: .damaged)
        let library = ProjectLibrary(store: store, projects: [], unreadable: [unreadable])
        library.delete(unreadable)
        await library.flush()

        await store.setFailing(false)
        library.retryFailedWrites()
        await library.flush()

        #expect(await store.deletes == [id])
    }

    /// Otherwise the project comes back at the next launch. A retry that fails too says nothing.
    @Test func triesAFailedDeleteAgain() async {
        let store = FailingStore()
        let library = ProjectLibrary(store: store, projects: [])
        await store.setFailing(false)
        let project = library.createProject(aspectRatio: .portrait)
        await library.flush()
        await store.setFailing(true)
        library.delete(project.id)
        await library.flush()
        library.failures.forEach(library.dismiss)

        library.retryFailedWrites()
        await library.flush()
        #expect(await store.projects.count == 1)
        #expect(library.failures.isEmpty)

        await store.setFailing(false)
        library.retryFailedWrites()
        await library.flush()
        #expect(await store.projects.isEmpty)
    }
}

/// A store whose every write fails, as a full disk's would, until it's told otherwise.
private actor FailingStore: ProjectStoring {
    struct Failure: Error {}

    private(set) var projects: [UUID: Project] = [:]
    private(set) var saves = 0
    private(set) var deletes: [UUID] = []
    private var isFailing = true

    nonisolated let paths = ProjectPaths(root: .temporaryDirectory, temporary: .temporaryDirectory)
    nonisolated let storedProjectCount = 0
    nonisolated let isAwaitingSample = true

    func loadAll() -> StoredProjects {
        StoredProjects()
    }

    func addSample(_ make: @Sendable () -> Project) throws -> Project? {
        throw Failure()
    }

    func setFailing(_ isFailing: Bool) {
        self.isFailing = isFailing
    }

    func save(_ project: Project) throws {
        guard !isFailing else {
            throw Failure()
        }
        saves += 1
        projects[project.id] = project
    }

    func delete(projectID: UUID) throws {
        guard !isFailing else {
            throw Failure()
        }
        deletes.append(projectID)
        projects[projectID] = nil
    }

    func delete(_ unreadable: UnreadableProject) throws {
        throw Failure()
    }

    func adoptImage(at source: URL, as fileName: String, in projectID: UUID) throws -> Bool {
        throw Failure()
    }

    func cloneImage(named fileName: String, from sourceProjectID: UUID, as newFileName: String, in projectID: UUID) throws -> Bool {
        throw Failure()
    }

    func deleteImages(_ fileNames: [String], in projectID: UUID) {}
}
