//
//  SheetCloseItem.swift
//  Carouline
//

import SwiftUI

/// The X that closes a sheet, on the toolbar's glass. In the primary color, like the app's other
/// toolbar icons, rather than the accent the sheet tints its own controls with.
struct SheetCloseItem: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        // Not `.cancellationAction`, which on iOS 27 loses a pushed page its back button once a swipe
        // back is let go of.
        ToolbarItem(placement: .topBarLeading) {
            Button(role: .close, action: action)
                .tint(Color.primary)
        }
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            NavigationStack {
                Color.clear
                    .navigationTitle("Sheet")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        SheetCloseItem {}
                    }
            }
            .presentationDetents([.medium])
            .tint(.accentColor)
        }
}
