//
//  TileRow.swift
//  Carouline
//

import SwiftUI

/// A form row of tiles that scrolls from edge to edge, and rests its first tile in line with the
/// other rows' text.
struct TileRow<Content: View>: View {
    @ViewBuilder let content: Content
    /// How far in the form puts a row's content. Measured, since no API exposes it, and the sheet's
    /// margin falls short of it on iOS 27.2 and on iPhone Duo unfolded.
    @State private var inset: CGFloat = 0

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                content
            }
            .padding(.horizontal, inset)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -inset)
        .background {
            RowBoundsReader { inset = max(0, -$0.minX) }
        }
        .listRowInsets(.vertical, 0)
    }
}

#Preview {
    Form {
        Section("Tiles") {
            TileRow {
                ForEach(0..<8) { index in
                    Text("\(index)")
                        .frame(width: 84, height: 68)
                        .background(.fill.quaternary, in: .rect(cornerRadius: 12))
                }
            }
            Text("In line with the first tile")
        }
    }
}
