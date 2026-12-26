//
//  ClosingReader.swift
//  Carouline
//

import SwiftUI

/// Tells `onClosing` as soon as the popover it's in starts to close, from UIKit's own word, where
/// SwiftUI's `isPresented` and `onDisappear` only say so once it has gone, half a second after a tap
/// outside it.
struct ClosingReader: UIViewControllerRepresentable {
    let onClosing: () -> Void

    final class Controller: UIViewController {
        var onClosing: () -> Void = {}

        override func viewDidLoad() {
            super.viewDidLoad()
            // Behind the popover's content, where it would only take touches meant for it.
            view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            var presented: UIViewController = self
            while let parent = presented.parent {
                presented = parent
            }
            // Not one covered or changing to a sheet as its window narrows, nor swiped down as that
            // sheet, which can still be let go of.
            if presented.isBeingDismissed, transitionCoordinator?.isInteractive != true {
                onClosing()
            }
        }
    }

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onClosing = onClosing
    }
}

#Preview {
    @Previewable @State var isPresented = true
    @Previewable @State var closings = 0
    Button("Closed \(closings) times") {
        isPresented = true
    }
    .popover(isPresented: $isPresented) {
        Text("Tap outside")
            .padding()
            .presentationCompactAdaptation(.popover)
            .background { ClosingReader { closings += 1 } }
    }
}
