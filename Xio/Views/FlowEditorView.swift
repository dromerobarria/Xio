import SwiftUI
import SwiftData

struct FlowEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(SidecarManager.self) private var sidecarManager

    let project: Project
    let flow: Flow?

    @State private var promptText: String
    @State private var parsedSteps: [EditableStep] = []
    @State private var assumptions: [String] = []
    @State private var isParsing = false
    @State private var parseError: String?
    @State private var hasBeenParsed = false

    init(project: Project, flow: Flow?) {
        self.project = project
        self.flow = flow
        self._promptText = State(initialValue: flow?.promptText ?? "")
        if let flow = flow {
            self._parsedSteps = State(initialValue: flow.sortedSteps.map { EditableStep(from: $0) })
            self._assumptions = State(initialValue: flow.assumptions)
            self._hasBeenParsed = State(initialValue: !flow.steps.isEmpty)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(flow == nil ? "New Flow" : "Edit Flow")
                    .font(.headline)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Prompt section
                    promptSection

                    if let error = parseError {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(error)
                                .foregroundStyle(.red)
                        }
                        .padding(.horizontal)
                    }

                    // Assumptions section
                    if !assumptions.isEmpty {
                        assumptionsSection
                    }

                    // Steps section
                    if !parsedSteps.isEmpty {
                        stepsSection
                    }
                }
                .padding()
            }

            Divider()

            // Footer
            HStack {
                Spacer()

                Button("Save") {
                    saveFlow()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(promptText.isEmpty || parsedSteps.isEmpty)
            }
            .padding()
        }
        .frame(minWidth: 700, minHeight: 600)
    }

    // MARK: - Sections

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Flow Description")
                .font(.subheadline.bold())

            TextEditor(text: $promptText)
                .font(.body)
                .frame(minHeight: 100, maxHeight: 160)
                .border(.quaternary)
                .scrollContentBackground(.hidden)

            Text("Describe the user flow in plain language. For example: \"Navigate to the login page, enter username test@example.com and password test123, submit the form, and verify the dashboard loads.\"")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button(action: parseWithAI) {
                HStack {
                    if isParsing {
                        ProgressView()
                            .controlSize(.small)
                        Text("Parsing...")
                    } else {
                        Image(systemName: "brain")
                        Text(hasBeenParsed ? "Re-parse with AI" : "Parse with AI")
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(promptText.isEmpty || isParsing)
        }
    }

    private var assumptionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AI Assumptions")
                .font(.subheadline.bold())

            VStack(alignment: .leading, spacing: 4) {
                ForEach(assumptions, id: \.self) { assumption in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(.blue)
                            .font(.caption)
                        Text(assumption)
                            .font(.caption)
                    }
                }
            }
            .padding(12)
            .background(.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Structured Steps")
                    .font(.subheadline.bold())

                Spacer()

                Button(action: addStep) {
                    Label("Add Step", systemImage: "plus")
                }
                .buttonStyle(.borderless)
            }

            ForEach($parsedSteps) { $step in
                StepEditorRow(step: $step, onDelete: {
                    parsedSteps.removeAll { $0.id == step.id }
                    reindexSteps()
                })
            }
        }
    }

    // MARK: - Actions

    private func parseWithAI() {
        guard !promptText.isEmpty else { return }

        isParsing = true
        parseError = nil

        Task {
            do {
                try await sidecarManager.ensureRunning()
                guard let client = sidecarManager.sidecarClient else {
                    throw SidecarError.notRunning
                }

                let result = try await client.parseFlow(prompt: promptText, baseURL: project.baseURL)

                parsedSteps = result.steps.enumerated().map { index, dto in
                    EditableStep(
                        orderIndex: index,
                        descriptionText: dto.description,
                        expectedLabelHints: dto.expectedLabelHints,
                        expectedRole: dto.expectedRole,
                        action: ActionType(rawValue: dto.action) ?? .activate,
                        fillValue: dto.fillValue
                    )
                }
                assumptions = result.assumptions
                hasBeenParsed = true
            } catch {
                parseError = error.localizedDescription
            }
            isParsing = false
        }
    }

    private func addStep() {
        let newStep = EditableStep(
            orderIndex: parsedSteps.count,
            descriptionText: "",
            expectedLabelHints: [],
            expectedRole: nil,
            action: .activate,
            fillValue: nil
        )
        parsedSteps.append(newStep)
    }

    private func reindexSteps() {
        for i in parsedSteps.indices {
            parsedSteps[i].orderIndex = i
        }
    }

    private func saveFlow() {
        let targetFlow: Flow
        if let existing = flow {
            targetFlow = existing
            targetFlow.promptText = promptText
            targetFlow.assumptions = assumptions

            // Remove old steps
            for step in targetFlow.steps {
                modelContext.delete(step)
            }
            targetFlow.steps = []
        } else {
            targetFlow = Flow(promptText: promptText)
            targetFlow.assumptions = assumptions
            targetFlow.project = project
            modelContext.insert(targetFlow)
        }

        // Add new steps
        for editable in parsedSteps {
            let step = Step(
                orderIndex: editable.orderIndex,
                descriptionText: editable.descriptionText,
                action: editable.action,
                expectedLabelHints: editable.expectedLabelHints,
                expectedRole: editable.expectedRole,
                fillValue: editable.fillValue
            )
            step.flow = targetFlow
            modelContext.insert(step)
        }
    }
}

// MARK: - Editable Step Model

struct EditableStep: Identifiable {
    let id: UUID
    var orderIndex: Int
    var descriptionText: String
    var expectedLabelHints: [String]
    var expectedRole: String?
    var action: ActionType
    var fillValue: String?

    init(orderIndex: Int, descriptionText: String, expectedLabelHints: [String], expectedRole: String?, action: ActionType, fillValue: String?) {
        self.id = UUID()
        self.orderIndex = orderIndex
        self.descriptionText = descriptionText
        self.expectedLabelHints = expectedLabelHints
        self.expectedRole = expectedRole
        self.action = action
        self.fillValue = fillValue
    }

    init(from step: Step) {
        self.id = step.id
        self.orderIndex = step.orderIndex
        self.descriptionText = step.descriptionText
        self.expectedLabelHints = step.expectedLabelHints
        self.expectedRole = step.expectedRole
        self.action = step.action
        self.fillValue = step.fillValue
    }
}

// MARK: - Step Editor Row

struct StepEditorRow: View {
    @Binding var step: EditableStep
    var onDelete: () -> Void

    @State private var labelHintsText: String = ""

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Step number
            Text("\(step.orderIndex + 1)")
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 8) {
                // Description
                TextField("Step description", text: $step.descriptionText)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 12) {
                    // Action picker
                    Picker("Action", selection: $step.action) {
                        ForEach(ActionType.allCases, id: \.self) { actionType in
                            Text(actionType.rawValue.capitalized)
                                .tag(actionType)
                        }
                    }
                    .frame(width: 140)

                    // Expected role
                    TextField("Role (e.g. button)", text: Binding(
                        get: { step.expectedRole ?? "" },
                        set: { step.expectedRole = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 120)
                }

                // Label hints
                TextField("Expected labels (comma-separated)", text: $labelHintsText)
                    .textFieldStyle(.roundedBorder)
                    .onAppear { labelHintsText = step.expectedLabelHints.joined(separator: ", ") }
                    .onChange(of: labelHintsText) {
                        step.expectedLabelHints = labelHintsText
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                    }

                // Fill value (only for fill actions)
                if step.action == .fill {
                    TextField("Value to type", text: Binding(
                        get: { step.fillValue ?? "" },
                        set: { step.fillValue = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                }
            }

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
