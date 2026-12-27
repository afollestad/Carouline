//
//  SystemPresentationTests.swift
//  CaroulineTests
//

@testable import Carouline
import Testing
import UIKit

@MainActor
struct SystemPresentationTests {
    private let presentation = SystemPresentation()

    @Test func onlyOneCopyOfARowPresents() {
        let first = Anchor()
        let second = Anchor()
        presentation.present()
        presentation.open(from: first) { Controller(finish: $0) }
        presentation.open(from: second) { Controller(finish: $0) }

        #expect(first.controller != nil)
        #expect(second.controller == nil)
        #expect(presentation.isPresented)
    }

    @Test func presentsAgainOnceTheLastHasFinished() throws {
        let anchor = Anchor()
        presentation.present()
        presentation.open(from: anchor) { Controller(finish: $0) }
        let first = try #require(anchor.controller)
        first.finish()
        #expect(!presentation.isPresented)

        presentation.present()
        presentation.open(from: anchor) { Controller(finish: $0) }
        #expect(anchor.controller !== first)
        #expect(presentation.isPresented)
    }

    /// As iOS does when the color picker's own process is slow to answer. Runs out of time if it fails.
    @Test(.timeLimit(.minutes(1))) func canPresentAgainAfterOneIsDroppedUnseen() async {
        presentation.present()
        presentation.open(from: DroppingAnchor()) { Controller(finish: $0) }

        for await isPresented in Observations({ [presentation] in presentation.isPresented }) where !isPresented {
            break
        }
    }
}

/// Keeps what it's asked to present, with no window to show it in.
private final class Anchor: UIViewController {
    private(set) var controller: Controller?

    override func present(_ controller: UIViewController, animated: Bool, completion: (() -> Void)? = nil) {
        self.controller = controller as? Controller
    }
}

private final class DroppingAnchor: UIViewController {
    override func present(_: UIViewController, animated _: Bool, completion _: (() -> Void)? = nil) {}
}

private final class Controller: UIViewController {
    let finish: () -> Void

    init(finish: @escaping () -> Void) {
        self.finish = finish
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
