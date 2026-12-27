//
//  ColorSwatches.swift
//  Carouline
//

import SwiftUI

/// A color picker row and a row of swatches beneath it, as two rows of a form section.
struct ColorSwatches: View {
    let title: String
    @Binding var color: RGBColor
    /// Runs once a swatch is picked, for a sheet that saves then. The system picker's colors come
    /// a stream at a time as it's dragged across, so they're left for the sheet to save as its
    /// edit ends.
    var onCommit: () -> Void = {}
    @State private var picking = SystemPresentation()

    /// White and black, which most carousels use, and the icon's lavender and mint.
    static let swatches: [(name: String, color: RGBColor)] = [
        ("White", .white),
        ("Black", .black),
        ("Lavender", RGBColor(red: 0.93, green: 0.91, blue: 0.99)),
        ("Mint", RGBColor(red: 0.85, green: 0.97, blue: 0.91))
    ]

    var body: some View {
        Button {
            picking.present()
        } label: {
            LabeledContent(title) {
                // Only for its look, since it never says it opened the system's picker. That opens
                // from the well, as the system's own does, or an iPad's popover covers the slide
                // being colored.
                ColorPicker(title, selection: .constant(color.color), supportsOpacity: false)
                    .labelsHidden()
                    .allowsHitTesting(false)
                    .presentsSystem(picking) { finish in
                        picker(finish)
                    }
            }
            // At the largest text sizes it's only as wide as its title.
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .accessibilityRepresentation { Text(title) }
        }
        .buttonStyle(.plain)
        .accessibilityValue(color.uiColor.accessibilityName)
        HStack(spacing: 12) {
            ForEach(Self.swatches, id: \.name) { swatch in
                SwatchButton(name: swatch.name, color: swatch.color, isSelected: color == swatch.color) {
                    color = swatch.color
                    onCommit()
                }
            }
        }
    }

    private func picker(_ finish: @escaping () -> Void) -> UIViewController {
        let picker = Picker()
        picker.title = title
        picker.supportsAlpha = false
        picker.selectedColor = color.uiColor
        picker.onPick = { color = RGBColor($0) }
        picker.onFinish = finish
        picker.delegate = picker
        return picker
    }

    /// The system's picker, as its own delegate, which it holds weakly.
    private final class Picker: UIColorPickerViewController, UIColorPickerViewControllerDelegate {
        var onPick: (UIColor) -> Void = { _ in }
        var onFinish: () -> Void = {}

        func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            onPick(color)
        }

        func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
            onFinish()
        }
    }
}

private struct SwatchButton: View {
    let name: String
    let color: RGBColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color.color)
                .overlay {
                    Circle()
                        .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isSelected ? 3 : 1)
                }
                .frame(width: 36, height: 36)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    @Previewable @State var color = RGBColor.white
    Form {
        Section("Background") {
            ColorSwatches(title: "Color", color: $color)
        }
    }
}
