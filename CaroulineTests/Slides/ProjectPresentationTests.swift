//
//  ProjectPresentationTests.swift
//  CaroulineTests
//

import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import Carouline

@MainActor
struct ProjectPresentationTests {
    @Test func opensTheLayoutSheetAsASheetEverywhere() {
        #expect(ProjectPresentation.layout(.newSlide(nil)).opensAsSheet(prefersSheets: true))
        #expect(ProjectPresentation.layout(.newSlide(nil)).opensAsSheet(prefersSheets: false))
    }

    /// A wider screen's popovers point at what opened them, and a compact width's are sheets, since
    /// a popover shown as a sheet never keeps the height it's dragged to.
    @Test func opensTheExportAndLayersSheetsAsSheetsOnlyWhereSheetsArePreferred() {
        let layers = ProjectPresentation.layers(UUID())
        #expect(ProjectPresentation.export.opensAsSheet(prefersSheets: true))
        #expect(layers.opensAsSheet(prefersSheets: true))
        #expect(!ProjectPresentation.export.opensAsSheet(prefersSheets: false))
        #expect(!layers.opensAsSheet(prefersSheets: false))
    }

    /// A slide's layers prefer a sheet where their popover doesn't fit beside the slide, as on
    /// iPhone Duo in landscape, and a popover until the strip has measured itself.
    @Test func prefersASheetForLayersOnlyWhereTheirPopoverDoesntFit() {
        let slide = Slide(layout: .single)
        let project = Project(name: "Duo", aspectRatio: .portrait, slides: [slide])
        let layers = ProjectPresentation.layers(slide.id)
        let style = OpenedStyle()
        #expect(!style.prefersSheets(for: layers, isCompact: false, in: project))
        style.stripSize = CGSize(width: 867, height: 553)
        #expect(style.prefersSheets(for: layers, isCompact: false, in: project))
        #expect(!style.prefersSheets(for: .export, isCompact: false, in: project))
        style.stripSize = CGSize(width: 1376, height: 914)
        #expect(!style.prefersSheets(for: layers, isCompact: false, in: project))
        #expect(style.prefersSheets(for: .export, isCompact: true, in: project))
    }

    /// Deleted in another window, a slide takes the sheet that was changing it along. A new slide's
    /// stays.
    @Test func aSlidesSheetsGoWithIt() {
        let slide = Slide(layout: .single)
        func shownSheet(for presentation: ProjectPresentation, slides: [Slide]) -> ProjectPresentation? {
            var presenter = PresentationQueue<ProjectPresentation>()
            presenter.present(presentation)
            let project = Project(name: "Duo", aspectRatio: .portrait, slides: slides)
            return ProjectPresenting(presenter: .constant(presenter), openedStyle: OpenedStyle(), isCompact: true, project: project).shownSheet
        }

        for presentation in [ProjectPresentation.layers(slide.id), .layout(.change(slide.id))] {
            #expect(shownSheet(for: presentation, slides: [slide]) == presentation)
            #expect(shownSheet(for: presentation, slides: []) == nil)
        }
        #expect(shownSheet(for: .layout(.newSlide(nil)), slides: []) == .layout(.newSlide(nil)))
    }

    private static let cell = CellAddress(projectID: UUID(), slideID: UUID(), index: 0)

    /// A slide's layers sheet leaves the slides taking taps, so a tap off the slide closes it, and
    /// does nothing else. The others close themselves on a tap outside.
    @Test func closesOnlyALayersSheetOnABackgroundTap() {
        #expect(ProjectPresentation.layers(UUID()).closesOnBackgroundTap)
        for presentation in [ProjectPresentation.layout(.newSlide(nil)), .export, .photoPicker(.cells(Self.cell, limit: 1)), .camera(Self.cell)] {
            #expect(!presentation.closesOnBackgroundTap)
        }
    }

    @Test func neverOpensThePhotoPickerOrCameraAsTheSheet() {
        for prefersSheets in [true, false] {
            #expect(!ProjectPresentation.photoPicker(.cells(Self.cell, limit: 1)).opensAsSheet(prefersSheets: prefersSheets))
            #expect(!ProjectPresentation.camera(Self.cell).opensAsSheet(prefersSheets: prefersSheets))
        }
    }
}
