import SwiftUI
import SwiftData

struct ProjectsListView: View {
    @Environment(\.modelContext) private var modelContext
    var projects: [Project]
    @Binding var selectedProject: Project?
    @Binding var showingNewProject: Bool

    var body: some View {
        List(selection: $selectedProject) {
            ForEach(projects) { project in
                ProjectRow(project: project)
                    .tag(project)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            deleteProject(project)
                        }
                    }
            }
            .onDelete(perform: deleteProjects)
        }
        .navigationTitle("Projects")
        .toolbar {
            ToolbarItem {
                Button(action: { showingNewProject = true }) {
                    Label("New Project", systemImage: "plus")
                }
            }
        }
        .overlay {
            if projects.isEmpty {
                ContentUnavailableView(
                    "No Projects",
                    systemImage: "folder.badge.plus",
                    description: Text("Create a project to start testing accessibility flows.")
                )
            }
        }
    }

    private func deleteProject(_ project: Project) {
        withAnimation {
            if selectedProject == project {
                selectedProject = nil
            }
            modelContext.delete(project)
        }
    }

    private func deleteProjects(at offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                let project = projects[index]
                if selectedProject == project {
                    selectedProject = nil
                }
                modelContext.delete(project)
            }
        }
    }
}

struct ProjectRow: View {
    let project: Project

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name)
                .font(.headline)

            Text(project.baseURL)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text("\(project.flows.count) flow\(project.flows.count == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}
