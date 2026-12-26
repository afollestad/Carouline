//
//  FailureAlerts.swift
//  Carouline
//

import SwiftUI

/// Which of a window's screen, sheets and popovers shows the library's failures: the one on top.
/// SwiftUI closes a sheet to show an alert from what's under it, and shows none at all from under
/// a popover on a wide screen, after which later ones never show either.
@Observable
final class FailureAlerts {
    let library: ProjectLibrary
    /// What could show one, from the screen up.
    private var hosts: [UUID] = []
    /// What holds them all back. Apart from `hosts`, since a cover, as the camera's, makes the
    /// screen under it appear again as it closes, which would put the screen on top of it.
    private var holds: Set<UUID> = []

    init(library: ProjectLibrary) {
        self.library = library
    }

    func appeared(_ host: UUID) {
        // SwiftUI can repeat an appearance.
        if !hosts.contains(host) {
            hosts.append(host)
        }
    }

    func disappeared(_ host: UUID) {
        hosts.removeAll { $0 == host }
    }

    func hold(_ id: UUID) {
        holds.insert(id)
    }

    func release(_ id: UUID) {
        holds.remove(id)
    }

    /// The failure `host` shows, if it's on top and nothing holds failures back.
    func failure(for host: UUID) -> LibraryFailure? {
        holds.isEmpty && hosts.last == host ? library.failure : nil
    }
}

extension EnvironmentValues {
    @Entry var failureAlerts: FailureAlerts?
}

extension View {
    /// Shows `library`'s failures over this window's screen, or whichever `showsFailures()` is on
    /// top of it.
    func showsFailures(of library: ProjectLibrary) -> some View {
        modifier(WindowFailures(library: library))
    }

    /// Shows the library's failures while this view, a sheet's or popover's content, is on top.
    func showsFailures() -> some View {
        modifier(ShowsFailures())
    }

    /// Holds failures back while `isCovered`, by a system picker or an alert with no content of ours
    /// to show them, which would close, and lose what's picked or typed so far.
    func holdsFailures(while isCovered: Bool) -> some View {
        modifier(HoldsFailures(isCovered: isCovered))
    }
}

private struct WindowFailures: ViewModifier {
    @State private var alerts: FailureAlerts

    init(library: ProjectLibrary) {
        _alerts = State(initialValue: FailureAlerts(library: library))
    }

    func body(content: Content) -> some View {
        content
            .showsFailures()
            .environment(\.failureAlerts, alerts)
    }
}

private struct ShowsFailures: ViewModifier {
    @State private var id = UUID()
    @Environment(\.failureAlerts) private var alerts

    func body(content: Content) -> some View {
        let failure = alerts?.failure(for: id)
        content
            .onAppear { alerts?.appeared(id) }
            .onDisappear { alerts?.disappeared(id) }
            .alert(failure?.title ?? "", isPresented: .constant(failure != nil), presenting: failure) { _ in
                // Let go of only here, not as SwiftUI takes the alert down, which it does too when
                // what showed it closes. What's under that shows it then.
                Button("OK", role: .cancel) {
                    alerts?.library.failure = nil
                }
            } message: { failure in
                Text(failure.message)
            }
    }
}

private struct HoldsFailures: ViewModifier {
    let isCovered: Bool
    @State private var id = UUID()
    @Environment(\.failureAlerts) private var alerts

    func body(content: Content) -> some View {
        content
            .onChange(of: isCovered, initial: true) { _, isCovered in
                if isCovered {
                    alerts?.hold(id)
                } else {
                    alerts?.release(id)
                }
            }
            .onDisappear { alerts?.release(id) }
    }
}
