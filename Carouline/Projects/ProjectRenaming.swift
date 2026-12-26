//
//  ProjectRenaming.swift
//  Carouline
//

import SwiftUI

/// Asks for a new name for `project` while there's one, unless it's deleted meanwhile, as in
/// another window.
struct ProjectRenaming: ViewModifier {
    let library: ProjectLibrary
    @Binding var project: Project?
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: project?.id, initial: true) {
                name = project?.name ?? ""
            }
            .alert("Rename Project", isPresented: isPresented, presenting: project) { project in
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Rename") {
                    library.rename(project.id, to: name)
                }
            }
            .holdsFailures(while: isPresented.wrappedValue)
    }

    private var isPresented: Binding<Bool> {
        Binding {
            project.map { library.project($0.id) != nil } ?? false
        } set: { isPresented in
            if !isPresented {
                project = nil
            }
        }
    }
}

#Preview {
    @Previewable @State var project = SampleProjects.all.first
    Color.clear
        .modifier(ProjectRenaming(library: ProjectLibrary(store: MockProjectStore(), projects: SampleProjects.all), project: $project))
}
