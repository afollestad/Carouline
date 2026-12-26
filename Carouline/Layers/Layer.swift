//
//  Layer.swift
//  Carouline
//

import Foundation

/// Text or an image drawn over a slide's cells. A slide stacks its layers bottom to top, over
/// its layout, which stays beneath them all.
nonisolated struct Layer: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var content: LayerContent
    var placement: LayerPlacement

    init(id: UUID = UUID(), content: LayerContent, placement: LayerPlacement = LayerPlacement()) {
        self.id = id
        self.content = content
        self.placement = placement
    }

    /// The image the layer shows, whose copy its project's folder keeps.
    var image: PlacedImage? {
        if case .image(let layer) = content {
            layer.image
        } else {
            nil
        }
    }

    /// The layer kept within range on a slide `span` slides wide, its scale within its own
    /// `LayerGeometry.scales(of:)`, so it never shrinks to nothing. Keep a placement in range only
    /// through here or `moved(to:span:)`, which know the layer's size.
    func clamped(span: Int) -> Layer {
        var layer = self
        layer.placement = placement.clamped(span: span, scales: LayerGeometry.scales(of: self))
        if case .image(let image) = content {
            layer.content = .image(image.clamped())
        }
        return layer
    }

    /// The layer moved to `placement` and kept in range, resting at the slide's end if it's past it,
    /// where `clamped(span:)` would wrap it back onto the last slide.
    func moved(to placement: LayerPlacement, span: Int) -> Layer {
        var layer = self
        layer.placement = placement
        if placement.centerX.isFinite {
            layer.placement.centerX = min(placement.centerX, Double(max(1, span)))
        }
        return layer.clamped(span: span)
    }
}

/// Where a layer sits on its slide, independent of the size the slide is drawn at.
nonisolated struct LayerPlacement: Codable, Hashable, Sendable {
    /// The layer's center across the slide, in slide widths from its left edge, from 0 to its
    /// span. Measured in slide widths rather than across the whole, as its size is, so a panorama
    /// gaining or losing slides moves it only as far as `Slide.keepLayers(from:slideSize:)` shifts
    /// it with the photo.
    var centerX: Double
    /// The layer's center down the slide, as a fraction of its height.
    var centerY: Double
    /// How many times its natural size the layer draws.
    var scale: Double
    /// Radians clockwise.
    var rotation: Double

    init(centerX: Double = 0.5, centerY: Double = 0.5, scale: Double = 1, rotation: Double = 0) {
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
        self.rotation = rotation
    }

    /// Where a new layer goes on a slide `span` slides wide: the middle of the slide, or of a
    /// panorama's slide `front`, the one in the middle of the strip, so it lands in view on a
    /// panorama wider than the screen, or else of its middle slide, since a panorama's own middle
    /// can fall on a cut.
    static func middle(ofSpan span: Int, front: Int? = nil) -> LayerPlacement {
        let slide = front.map { min(max($0, 0), max(1, span) - 1) } ?? max(1, span) / 2
        return LayerPlacement(centerX: Double(slide) + 0.5)
    }

    /// A fifth of its natural size takes a picture down to a tenth of a slide across, and four
    /// times makes a natural-size image two slides wide, past filling one. A layer's own
    /// `LayerGeometry.scales(of:)` start higher for text and narrow pictures.
    static let scales = 0.2...4.0

    /// The placement kept on a slide `span` slides wide: its center on the slide, its scale in
    /// `scales`, and its rotation within half a turn either way. A center past a narrower span's
    /// end moves onto the last slide at the same place within its own, rather than piling up
    /// against the edge. A value that isn't finite takes a new layer's instead, since JSON can't
    /// hold one and the project would stop saving.
    func clamped(span: Int, scales: ClosedRange<Double> = LayerPlacement.scales) -> LayerPlacement {
        let width = Double(max(1, span))
        let middle = Self.middle(ofSpan: span)
        var placement = self
        placement.centerX = centerX.isFinite ? centerX : middle.centerX
        placement.centerY = centerY.isFinite ? centerY : middle.centerY
        placement.scale = scale.isFinite ? scale : middle.scale
        placement.rotation = rotation.isFinite ? rotation : middle.rotation
        if placement.centerX > width {
            placement.centerX -= (placement.centerX - width).rounded(.up)
        }
        placement.centerX = min(max(placement.centerX, 0), width)
        placement.centerY = min(max(placement.centerY, 0), 1)
        placement.scale = min(max(placement.scale, scales.lowerBound), scales.upperBound)
        placement.rotation = remainder(placement.rotation, 2 * .pi)
        return placement
    }
}

/// What a layer draws.
nonisolated enum LayerContent: Hashable, Sendable {
    case text(TextLayer)
    case image(ImageLayer)

    /// This content as an editor leaves it with `edited`: text whole, and a picture's border, blur
    /// and shadow but not which picture it is, which only an import or a restore changes. Nil
    /// when `edited` is another kind's.
    func editing(_ edited: LayerContent) -> LayerContent? {
        switch (edited, self) {
        case (.text, .text):
            return edited
        case (.image(var picture), .image(let shown)):
            picture.image = shown.image
            return .image(picture)
        default:
            return nil
        }
    }
}

/// Keyed by the kind of layer, as `{"text": {…}}` or `{"image": {…}}`, rather than the
/// synthesized form's unlabeled `_0`.
nonisolated extension LayerContent: Codable {
    private enum CodingKeys: String, CodingKey {
        case text
        case image
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let text = try container.decodeIfPresent(TextLayer.self, forKey: .text) {
            self = .text(text)
        } else {
            self = .image(try container.decode(ImageLayer.self, forKey: .image))
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let text): try container.encode(text, forKey: .text)
        case .image(let image): try container.encode(image, forKey: .image)
        }
    }
}

/// Text over a slide, in one font and color.
nonisolated struct TextLayer: Codable, Hashable, Sendable {
    var text: String
    var font: LayerFont
    var color: RGBColor
    var alignment: TextLayerAlignment
    var hasShadow: Bool
    /// Whether a box in `color` sits behind the text, which turns black or white to read on it:
    /// rounded, or with its edge cut by `highlightStyle`.
    var isHighlighted: Bool
    var highlightStyle: BorderStyle

    init(
        text: String = "",
        font: LayerFont = .sans,
        color: RGBColor = .white,
        alignment: TextLayerAlignment = .center,
        hasShadow: Bool = false,
        isHighlighted: Bool = false,
        highlightStyle: BorderStyle = .plain
    ) {
        self.text = text
        self.font = font
        self.color = color
        self.alignment = alignment
        self.hasShadow = hasShadow
        self.isHighlighted = isHighlighted
        self.highlightStyle = highlightStyle
    }

    /// Reads a missing `highlightStyle` as plain, since highlights had none before it.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        font = try container.decode(LayerFont.self, forKey: .font)
        color = try container.decode(RGBColor.self, forKey: .color)
        alignment = try container.decode(TextLayerAlignment.self, forKey: .alignment)
        hasShadow = try container.decode(Bool.self, forKey: .hasShadow)
        isHighlighted = try container.decode(Bool.self, forKey: .isHighlighted)
        highlightStyle = try container.decodeIfPresent(BorderStyle.self, forKey: .highlightStyle) ?? .plain
    }

    /// Leaves out a plain highlight's style, so text without one saves as it did before styles.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        try container.encode(font, forKey: .font)
        try container.encode(color, forKey: .color)
        try container.encode(alignment, forKey: .alignment)
        try container.encode(hasShadow, forKey: .hasShadow)
        try container.encode(isHighlighted, forKey: .isHighlighted)
        if highlightStyle != .plain {
            try container.encode(highlightStyle, forKey: .highlightStyle)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case text
        case font
        case color
        case alignment
        case hasShadow
        case isHighlighted
        case highlightStyle
    }

    /// New text that reads on a slide of `background`: black on a light one, white on a dark one.
    init(on background: RGBColor) {
        self.init(color: background.isLight ? .black : .white)
    }

    /// The color the letters draw in: the layer's own, or black or white on its highlight.
    var letterColor: RGBColor {
        guard isHighlighted else {
            return color
        }
        return color.isLight ? .black : .white
    }

    /// Whether there's nothing to draw, which a text layer is never saved with.
    var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

nonisolated enum TextLayerAlignment: String, CaseIterable, Codable, Hashable, Sendable {
    case leading
    case center
    case trailing
}

/// A picture over a slide, framed or outlined by an optional border, whose edge can take a style.
nonisolated struct ImageLayer: Codable, Hashable, Sendable {
    /// Always shown whole, at its default crop.
    var image: PlacedImage
    /// The border's width, as a fraction of the image's longer side, so a frame or a sticker's
    /// outline grows and shrinks with it.
    var borderWidth: Double
    var borderColor: RGBColor
    /// The border's edge: straight, cut into a pattern, or an instant photo's frame.
    var borderStyle: BorderStyle
    /// The blur's radius, as a fraction of the image's longer side.
    var blur: Double
    /// Whether the picture and its border cast a shadow, as text's does.
    var hasShadow: Bool

    /// A frame a twelfth of a picture's side reads as a thick mat without crowding the picture.
    static let maximumBorderWidth = 0.08
    /// The step the editor's slider reads and moves in, under half of which reads as none.
    static let borderWidthStep = 0.001
    /// A tenth of a picture's side blurs it past recognition.
    static let maximumBlur = 0.1

    init(
        image: PlacedImage,
        borderWidth: Double = 0,
        borderColor: RGBColor = .white,
        borderStyle: BorderStyle = .plain,
        blur: Double = 0,
        hasShadow: Bool = false
    ) {
        self.image = image
        self.borderWidth = borderWidth
        self.borderColor = borderColor
        self.borderStyle = borderStyle
        self.blur = blur
        self.hasShadow = hasShadow
    }

    /// Reads a missing `borderStyle` as plain and a missing `hasShadow` as none, since pictures
    /// had neither before them.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        image = try container.decode(PlacedImage.self, forKey: .image)
        borderWidth = try container.decode(Double.self, forKey: .borderWidth)
        borderColor = try container.decode(RGBColor.self, forKey: .borderColor)
        borderStyle = try container.decodeIfPresent(BorderStyle.self, forKey: .borderStyle) ?? .plain
        blur = try container.decode(Double.self, forKey: .blur)
        hasShadow = try container.decodeIfPresent(Bool.self, forKey: .hasShadow) ?? false
    }

    /// Leaves out a plain border's style and a shadow the picture doesn't have, so a picture
    /// without either saves as it did before them.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(image, forKey: .image)
        try container.encode(borderWidth, forKey: .borderWidth)
        try container.encode(borderColor, forKey: .borderColor)
        if borderStyle != .plain {
            try container.encode(borderStyle, forKey: .borderStyle)
        }
        try container.encode(blur, forKey: .blur)
        if hasShadow {
            try container.encode(hasShadow, forKey: .hasShadow)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case image
        case borderWidth
        case borderColor
        case borderStyle
        case blur
        case hasShadow
    }

    /// The border's style as it draws: plain where this build doesn't offer it on the picture.
    var drawnBorderStyle: BorderStyle {
        borderStyle.drawn(on: image.fileFormat == .png ? .sticker : .photo)
    }

    /// Whether a transparent picture's outline has its style cut along a trace of its shape,
    /// rather than drawing plain, or as an instant photo's card.
    var hasStyledOutline: Bool {
        image.fileFormat == .png && borderWidth > 0 && drawnBorderStyle != .plain && drawnBorderStyle != .instant
    }

    func clamped() -> ImageLayer {
        var layer = self
        // One that reads as none is none, since a rough style cuts teeth and specks as small as the
        // border is narrow, and next to no width would take it forever.
        layer.borderWidth = borderWidth < Self.borderWidthStep / 2 ? 0 : min(borderWidth, Self.maximumBorderWidth)
        layer.blur = min(max(blur, 0), Self.maximumBlur)
        return layer
    }
}

/// A layer on a slide of a project.
nonisolated struct LayerAddress: Hashable, Identifiable, Sendable {
    let projectID: UUID
    let slideID: UUID
    let layerID: UUID

    var id: Self { self }
}
