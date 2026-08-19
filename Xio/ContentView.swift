import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SidecarManager.self) private var sidecarManager
    @Query(sort: \Project.createdAt, order: .reverse) private var projects: [Project]
    @State private var selectedProject: Project?
    @State private var selectedFlow: Flow?
    @State private var showingNewProject = false
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            ProjectsListView(
                projects: projects,
                selectedProject: $selectedProject,
                showingNewProject: $showingNewProject
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } content: {
            if let project = selectedProject {
                ProjectDetailView(
                    project: project,
                    selectedFlow: $selectedFlow
                )
                .navigationSplitViewColumnWidth(min: 250, ideal: 300)
            } else {
                ContentUnavailableView(
                    "Select a Project",
                    systemImage: "folder",
                    description: Text("Choose a project from the sidebar or create a new one.")
                )
            }
        } detail: {
            if let flow = selectedFlow {
                FlowDetailView(flow: flow)
            } else {
                ContentUnavailableView(
                    "Select a Flow",
                    systemImage: "arrow.triangle.branch",
                    description: Text("Choose a flow to view its details and run history.")
                )
            }
        }
        .sheet(isPresented: $showingNewProject) {
            NewProjectSheet { name, url in
                let project = Project(name: name, baseURL: url)
                modelContext.insert(project)
                selectedProject = project
            }
        }
    }
}

struct NewProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var baseURL = ""
    var onCreate: (String, String) -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("New Project")
                .font(.headline)

            Form {
                TextField("Project Name", text: $name)
                    .textFieldStyle(.roundedBorder)

                TextField("Base URL", text: $baseURL, prompt: Text("https://example.com"))
                    .textFieldStyle(.roundedBorder)
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button("Create") {
                    onCreate(name, baseURL)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || baseURL.isEmpty)
            }
        }
        .padding()
        .frame(width: 400)
    }
}
