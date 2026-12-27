## Sheets

- Count every popover's content with `countsAsPopover()`, as `ConfirmationPopover` and `CaptionPopover` do, and open a popover from a button through `shownPopovers.whenGone`. SwiftUI cancels a popover asked for while another is still closing, as one is for a moment after it looks gone, so its button seems to need a second tap.
- Put `showsFailures()` on every sheet's content, and `holdsFailures(while:)` by every photo picker and cover, as `countsAsPopover()` does for popovers. An alert from what's underneath closes the sheet or picker, or never shows.
- Open the share sheet and the color picker with `presentsSystem`, never `ShareLink` or a tappable `ColorPicker`, which don't say when they're open, so nothing holds failures back.
- Give every page pushed in a sheet a clear `containerBackground(for: .navigation)`, as `LayerPage` does. iOS 27 draws an opaque one there, which hides the sheet's glass.
