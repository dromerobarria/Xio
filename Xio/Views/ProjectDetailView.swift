import SwiftUI
import SwiftData

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var project: Project
    @Binding var selectedFlow: Flow?
    @State private var showingNewFlow = false
    @State private var showingEditProject = false

    var body: some View {
        List(selection: $selectedFlow) {
            ForEach(project.flows) { flow in
                FlowRow(flow: flow)
                    .tag(flow)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            deleteFlow(flow)
                        }
                    }
            }
            .onDelete(perform: deleteFlows)
        }
        .navigationTitle(project.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { showingNewFlow = true }) {
                    Label("Add Flow", systemImage: "plus")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button(action: { showingEditProject = true }) {
                    Label("Edit Project", systemImage: "pencil")
                }
            }
        }
        .overlay {
            if project.flows.isEmpty {
                ContentUnavailableView(
                    "No Flows",
                    systemImage: "arrow.triangle.branch",
                    description: Text("Add a flow to describe an accessibility test.")
                )
            }
        }
        .sheet(isPresented: $showingNewFlow) {
            FlowEditorView(project: project, flow: nil)
        }
        .sheet(isPresented: $showingEditProject) {
            EditProjectSheet(project: project)
        }
    }

    private func deleteFlow(_ flow: Flow) {
        withAnimation {
            if selectedFlow == flow {
                selectedFlow = nil
            }
            modelContext.delete(flow)
        }
    }

    private func deleteFlows(at offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                let flow = project.flows[index]
                if selectedFlow == flow {
                    selectedFlow = nil
                }
                modelContext.delete(flow)
            }
        }
    }
}

struct FlowRow: View {
    let flow: Flow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(flow.promptText)
                .font(.body)
                .lineLimit(2)

            HStack(spacing: 12) {
                Label("\(flow.steps.count) steps", systemImage: "list.number")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let lastRun = flow.latestRun {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(lastRun.overallSuccess ? .green : .red)
                            .frame(width: 8, height: 8)
                        Text("\(Int(lastRun.successRate * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Not run yet")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct EditProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var project: Project
    @State private var name: String
    @State private var baseURL: String

    init(project: Project) {
        self.project = project
        self._name = State(initialValue: project.name)
        self._baseURL = State(initialValue: project.baseURL)
    }

    var body: some View {
        VStack(spacing: 20) {
            Text("Edit Project")
                .font(.headline)

            Form {
                TextField("Project Name", text: $name)
                    .textFieldStyle(.roundedBorder)

                TextField("Base URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button("Save") {
                    project.name = name
                    project.baseURL = baseURL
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
