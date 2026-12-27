//
//  SystemPresenter.swift
//  Carouline
//

import SwiftUI

extension View {
    /// Shows `presentation`'s system controller from this view, as a popover pointing at it where
    /// there's room, holding failures back meanwhile. For the share sheet and the color picker, which
    /// `ShareLink` and `ColorPicker` open without a word, so a failure's alert would close them.
    /// `make` is given what to call once the controller finishes by itself, which the controller has
    /// to keep.
    func presentsSystem(
        _ presentation: SystemPresentation,
        make: @escaping (_ finish: @escaping () -> Void) -> UIViewController
    ) -> some View {
        background { SystemPresenter(presentation: presentation, isPresented: presentation.isPresented, make: make) }
    }
}

/// A system controller asked for, then up. Kept by the view that asks for it, not the one it shows
/// from, which a list can hold two copies of at accessibility text sizes: only one may present, as
/// the other's, turned down, would close it.
@Observable
final class SystemPresentation: NSObject, UIPopoverPresentationControllerDelegate {
    private(set) var isPresented = false
    @ObservationIgnored fileprivate var alerts: FailureAlerts?
    @ObservationIgnored private weak var anchor: UIViewController?
    @ObservationIgnored private weak var shown: UIViewController?
    /// Which controller is up, while one is, so one that has closed can't end the next. Holds
    /// failures back itself, since `holdsFailures(while:)` lets go as a list's row scrolls out of
    /// view, which unfolding an iPhone can do with the row's controller still up.
    @ObservationIgnored private var opening: UUID?

    func present() {
        isPresented = true
    }

    func open(from anchor: UIViewController, _ make: (_ finish: @escaping () -> Void) -> UIViewController) {
        guard isPresented, opening == nil else {
            return
        }
        let id = UUID()
        opening = id
        alerts?.hold(id)
        // Keeps this too, to let go of failures once the controller closes after its view has gone.
        let lifetime = Lifetime { self.gone(id) }
        let controller = make { lifetime.onEnd() }
        controller.modalPresentationStyle = .popover
        controller.popoverPresentationController?.sourceView = anchor.view
        controller.popoverPresentationController?.delegate = self
        self.anchor = anchor
        shown = controller
        anchor.present(controller, animated: true)
    }

    /// Closes what was shown from `anchor`, which has gone.
    func close(from anchor: UIViewController) {
        if self.anchor === anchor {
            shown?.dismiss(animated: true)
        }
    }

    /// Swiped down, or closed by a tap outside its popover, which the color picker never says.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if let opening, presentationController.presentedViewController === shown {
            gone(opening)
        }
    }

    private func gone(_ id: UUID) {
        alerts?.release(id)
        guard opening == id else {
            return
        }
        opening = nil
        shown = nil
        isPresented = false
    }

    /// Lives as long as the controller, which holds it through `finish`. The system can drop one
    /// that's slow to start, as the color picker's own process can be, without showing it or saying so.
    private final class Lifetime {
        let onEnd: () -> Void

        init(onEnd: @escaping () -> Void) {
            self.onEnd = onEnd
        }

        isolated deinit {
            onEnd()
        }
    }
}

private struct SystemPresenter: UIViewControllerRepresentable {
    let presentation: SystemPresentation
    /// Only so a change to it updates this.
    let isPresented: Bool
    let make: (_ finish: @escaping () -> Void) -> UIViewController
    @Environment(\.failureAlerts) private var alerts

    func makeCoordinator() -> SystemPresentation {
        presentation
    }

    func makeUIViewController(context: Context) -> UIViewController {
        let anchor = UIViewController()
        // Behind the button it points at, which takes the taps.
        anchor.view.isUserInteractionEnabled = false
        anchor.view.accessibilityElementsHidden = true
        return anchor
    }

    func updateUIViewController(_ anchor: UIViewController, context: Context) {
        presentation.alerts = alerts
        presentation.open(from: anchor, make)
    }

    static func dismantleUIViewController(_ anchor: UIViewController, coordinator: SystemPresentation) {
        coordinator.close(from: anchor)
    }
}

#Preview {
    @Previewable @State var sharing = SystemPresentation()
    Button("Share") {
        sharing.present()
    }
    .presentsSystem(sharing) { finish in
        let activities = UIActivityViewController(activityItems: ["Carouline"], applicationActivities: nil)
        activities.completionWithItemsHandler = { _, _, _, _ in finish() }
        return activities
    }
}
