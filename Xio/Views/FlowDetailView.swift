import SwiftUI
import SwiftData

struct FlowDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SidecarManager.self) private var sidecarManager
    @Bindable var flow: Flow
    @State private var showingEditor = false
    @State private var showingRunView = false
    @State private var activeRun: Run?
    @State private var selectedRunResult: Run?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Flow info header
                flowHeader

                Divider()

                // Steps summary
                if !flow.steps.isEmpty {
                    stepsSummary
                }

                Divider()

                // Run history
                runHistory
            }
            .padding()
        }
        .navigationTitle("Flow Details")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { showingRunView = true }) {
                    Label("Run", systemImage: "play.fill")
                }
                .disabled(flow.steps.isEmpty)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button(action: { showingEditor = true }) {
                    Label("Edit", systemImage: "pencil")
                }
            }
        }
        .sheet(isPresented: $showingEditor) {
            if let project = flow.project {
                FlowEditorView(project: project, flow: flow)
            }
        }
        .sheet(isPresented: $showingRunView) {
            RunView(flow: flow)
        }
        .sheet(item: $selectedRunResult) { run in
            RunResultView(run: run, flow: flow)
        }
    }

    // MARK: - Sections

    private var flowHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Description")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            Text(flow.promptText)
                .font(.body)

            if !flow.assumptions.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Assumptions")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    ForEach(flow.assumptions, id: \.self) { assumption in
                        HStack(alignment: .top, spacing: 6) {
                            Text("*")
                                .foregroundStyle(.blue)
                            Text(assumption)
                                .font(.caption)
                        }
                    }
                }
                .padding(10)
                .background(.blue.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    private var stepsSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Steps (\(flow.steps.count))")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            ForEach(Array(flow.sortedSteps), id: \.id) { step in
                HStack(spacing: 10) {
                    Text("\(step.orderIndex + 1)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 20)

                    actionIcon(for: step.action)
                        .foregroundStyle(.tint)

                    Text(step.descriptionText)
                        .font(.callout)

                    Spacer()

                    if !step.expectedLabelHints.isEmpty {
                        Text(step.expectedLabelHints.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private var runHistory: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Run History")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            if flow.runs.isEmpty {
                Text("No runs yet. Click Run to test this flow.")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(flow.runs.sorted { $0.startedAt > $1.startedAt }), id: \.id) { run in
                    Button(action: { selectedRunResult = run }) {
                        RunHistoryRow(run: run)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func actionIcon(for action: ActionType) -> Image {
        switch action {
        case .activate: Image(systemName: "hand.tap")
        case .read: Image(systemName: "eye")
        case .fill: Image(systemName: "text.cursor")
        }
    }
}

struct RunHistoryRow: View {
    let run: Run

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(run.overallSuccess ? .green : .red)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 2) {
                Text(run.startedAt, style: .date)
                    .font(.callout)
                Text(run.startedAt, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("\(Int(run.successRate * 100))%")
                .font(.headline.monospacedDigit())
                .foregroundStyle(run.overallSuccess ? .green : .red)

            if let duration = run.duration {
                Text(formatDuration(duration))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        if seconds < 60 {
            return "\(Int(seconds))s"
        }
        let minutes = Int(seconds) / 60
        let secs = Int(seconds) % 60
        return "\(minutes)m \(secs)s"
    }
}
