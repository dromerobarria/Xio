import SwiftUI
import SwiftData

struct RunView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(SidecarManager.self) private var sidecarManager

    let flow: Flow

    @State private var isRunning = false
    @State private var currentStepIndex: Int?
    @State private var stepStatuses: [StepStatus] = []
    @State private var liveTranscript: [LiveTranscriptEntry] = []
    @State private var runError: String?
    @State private var runComplete = false
    @State private var completedRun: Run?
    @State private var currentRequestId: String?

    enum StepStatus {
        case pending
        case running
        case passed
        case failed(String?)
    }

    struct LiveTranscriptEntry: Identifiable {
        let id = UUID()
        let stepIndex: Int
        let action: String
        let spokenPhrase: String
        let reasoning: String
        let timestamp: Date
    }

    var body: some View {
        HSplitView {
            // Left: Steps status
            stepsPanel
                .frame(minWidth: 280, idealWidth: 320)

            // Right: Live transcript
            transcriptPanel
                .frame(minWidth: 320, idealWidth: 400)
        }
        .frame(minWidth: 700, minHeight: 500)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
        .onAppear { initializeRun() }
    }

    // MARK: - Panels

    private var stepsPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Steps")
                    .font(.headline)
                Spacer()

                if isRunning {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding()

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(flow.sortedSteps.enumerated()), id: \.element.id) { index, step in
                        stepRow(index: index, step: step)
                    }
                }
                .padding()
            }

            Divider()

            // Run controls
            HStack {
                if runComplete {
                    if let run = completedRun {
                        Text("Result: \(Int(run.successRate * 100))%")
                            .font(.headline)
                            .foregroundStyle(run.overallSuccess ? .green : .red)
                    }
                } else if let error = runError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }

                Spacer()

                if !isRunning && !runComplete {
                    Button(action: startRun) {
                        Label("Start Run", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(flow.steps.isEmpty)
                }
            }
            .padding()
        }
    }

    private var transcriptPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Live Transcript")
                .font(.headline)
                .padding()

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(liveTranscript) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Step \(entry.stepIndex + 1)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.tint)
                                Text(entry.action)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(entry.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }

                            if !entry.spokenPhrase.isEmpty {
                                HStack(spacing: 4) {
                                    Image(systemName: "speaker.wave.2")
                                        .font(.caption2)
                                    Text(entry.spokenPhrase)
                                        .font(.caption)
                                }
                                .foregroundStyle(.primary)
                            }

                            if !entry.reasoning.isEmpty {
                                Text(entry.reasoning)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .italic()
                            }
                        }
                        .padding(8)
                        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                .padding()
            }

            if liveTranscript.isEmpty && !isRunning {
                ContentUnavailableView(
                    "No transcript yet",
                    systemImage: "text.bubble",
                    description: Text("Start a run to see live VoiceOver output.")
                )
            }
        }
    }

    // MARK: - Step Row

    private func stepRow(index: Int, step: Step) -> some View {
        HStack(spacing: 10) {
            statusIcon(for: index)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(step.descriptionText)
                    .font(.callout)

                if !step.expectedLabelHints.isEmpty {
                    Text(step.expectedLabelHints.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()
        }
        .padding(8)
        .background(index == currentStepIndex ? Color.accentColor.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
    }

    @ViewBuilder
    private func statusIcon(for index: Int) -> some View {
        if index < stepStatuses.count {
            switch stepStatuses[index] {
            case .pending:
                Image(systemName: "circle")
                    .foregroundStyle(.secondary)
            case .running:
                ProgressView()
                    .controlSize(.small)
            case .passed:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
            }
        } else {
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Run Logic

    private func initializeRun() {
        stepStatuses = Array(repeating: .pending, count: flow.steps.count)
    }

    private func startRun() {
        isRunning = true
        runError = nil
        liveTranscript = []
        stepStatuses = Array(repeating: .pending, count: flow.steps.count)

        Task {
            do {
                try await sidecarManager.ensureRunning()
                guard let client = sidecarManager.sidecarClient else {
                    throw SidecarError.notRunning
                }

                // Build step DTOs
                let stepDTOs = flow.sortedSteps.enumerated().map { index, step in
                    StepDTO(
                        id: index,
                        description: step.descriptionText,
                        expectedLabelHints: step.expectedLabelHints,
                        expectedRole: step.expectedRole,
                        action: step.action.rawValue,
                        fillValue: step.fillValue
                    )
                }

                let requestId = try await client.startRun(
                    steps: stepDTOs,
                    baseURL: flow.project?.baseURL ?? ""
                )
                currentRequestId = requestId

                // Listen for events
                for await response in await client.eventStream {
                    guard response.requestId == requestId else { continue }

                    if let event = response.event, let payload = response.payload {
                        handleRunEvent(event: event, payload: payload)
                    }

                    if response.event == .runComplete {
                        break
                    }
                }
            } catch {
                runError = error.localizedDescription
            }

            isRunning = false
        }
    }

    private func handleRunEvent(event: RunEventKind, payload: RunEventPayload) {
        switch payload {
        case .stepStarted(let data):
            currentStepIndex = data.stepIndex
            if data.stepIndex < stepStatuses.count {
                stepStatuses[data.stepIndex] = .running
            }

        case .action(let data):
            liveTranscript.append(LiveTranscriptEntry(
                stepIndex: data.stepIndex,
                action: data.action,
                spokenPhrase: data.spokenPhrase,
                reasoning: data.reasoning,
                timestamp: Date()
            ))

        case .stepResult(let data):
            if data.stepIndex < stepStatuses.count {
                stepStatuses[data.stepIndex] = data.matched ? .passed : .failed(data.failureSummary)
            }

        case .runComplete(let data):
            runComplete = true
            let run = Run()
            run.overallSuccess = data.overallSuccess
            run.successRate = data.successRate
            run.finishedAt = Date()
            run.videoPath = data.videoPath
            run.flow = flow
            modelContext.insert(run)

            // Create step results from transcript
            for (index, status) in stepStatuses.enumerated() {
                guard index < flow.sortedSteps.count else { continue }
                let step = flow.sortedSteps[index]
                let result = StepResult(stepId: step.id)
                result.run = run

                switch status {
                case .passed:
                    result.matched = true
                case .failed(let summary):
                    result.matched = false
                    result.failureSummary = summary
                default:
                    break
                }

                let stepTranscript = liveTranscript
                    .filter { $0.stepIndex == index }
                    .map {
                        TranscriptEntry(
                            action: $0.action,
                            spokenPhrase: $0.spokenPhrase,
                            reasoning: $0.reasoning
                        )
                    }
                result.transcript = stepTranscript
                result.actionsTaken = stepTranscript.count
                modelContext.insert(result)
            }

            completedRun = run
        }
    }
}
