//
//  RowBoundsReader.swift
//  Carouline
//

import SwiftUI

/// Reads the bounds of the list cell around it, in its own space. SwiftUI's geometry stops at a
/// row's content, which edit mode's controls sit outside of.
struct RowBoundsReader: UIViewRepresentable {
    let onChange: (CGRect) -> Void

    func makeUIView(context: Context) -> ReaderView {
        ReaderView(onChange: onChange)
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: UIView {
        var onChange: (CGRect) -> Void
        private var reported: CGRect?

        init(onChange: @escaping (CGRect) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        // Its first layout can come before the row is in its cell.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        private func report() {
            var view = superview
            while let candidate = view, !(candidate is UICollectionViewCell) {
                view = candidate.superview
            }
            guard let cell = view else { return }
            let bounds = convert(cell.bounds, from: cell)
            guard bounds != reported else { return }
            reported = bounds
            // After this layout pass, since the state it sets is read by the view being laid out.
            DispatchQueue.main.async { [onChange] in onChange(bounds) }
        }
    }
}
