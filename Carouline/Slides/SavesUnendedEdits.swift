//
//  SavesUnendedEdits.swift
//  Carouline
//

import SwiftUI

/// Saves the zoom or size a slider left unsaved, as VoiceOver's adjustments do, when the screen or
/// the app goes before Done is tapped.
struct SavesUnendedEdits: ViewModifier {
    let library: ProjectLibrary
    let session: CropSession
    let layerSession: LayerSession
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onDisappear(perform: save)
            .onChange(of: scenePhase) { _, phase in
                if phase != .active {
                    save()
                }
            }
    }

    private func save() {
        session.saveLiveCrop(to: library)
        layerSession.saveLivePlacement(to: library)
    }
}
