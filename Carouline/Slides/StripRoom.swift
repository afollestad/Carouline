//
//  StripRoom.swift
//  Carouline
//

import CoreGraphics

/// The room the strip lays its slides out in, inside the safe area, and how far that's inset on
/// each side. Its scroll view takes none of the insets, which would come and go beside a turning
/// phone's new size rather than with it, and throw off where the strip is.
nonisolated struct StripRoom: Equatable {
    var size: CGSize = .zero
    var leading: CGFloat = 0
    var trailing: CGFloat = 0
}
