import SwiftUI
import AVKit

struct RunResultView: View {
    @Environment(\.dismiss) private var dismiss
    let run: Run
    let flow: Flow

    @State private var expandedSteps: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Run Results")
                    .font(.headline)
                Spacer()
                Button("Close") { dismiss() }
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Summary
                    summarySection

                    Divider()

                    // Step results
                    stepResultsSection

                    // Video playback
                    if let videoPath = run.videoPath {
                        videoSection(path: videoPath)
                    }
                }
                .padding()
            }
        }
        .frame(minWidth: 600, minHeight: 500)
    }

    // MARK: - Summary

    private var summarySection: some View {
        HStack(spacing: 24) {
            // Success rate
            VStack(spacing: 4) {
                Text("\(Int(run.successRate * 100))%")
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(run.overallSuccess ? .green : .red)
                Text("Success Rate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()
                .frame(height: 60)

            // Stats
            VStack(alignment: .leading, spacing: 8) {
                statRow(label: "Status", value: run.overallSuccess ? "Passed" : "Failed", color: run.overallSuccess ? .green : .red)
                statRow(label: "Steps", value: "\(run.stepResults.count)")
                statRow(label: "Passed", value: "\(run.stepResults.filter(\.matched).count)")

                if let duration = run.duration {
                    statRow(label: "Duration", value: formatDuration(duration))
                }

                statRow(label: "Date", value: run.startedAt.formatted(date: .abbreviated, time: .shortened))
            }

            Spacer()
        }
    }

    private func statRow(label: String, value: String, color: Color = .primary) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .trailing)
            Text(value)
                .font(.callout)
                .foregroundStyle(color)
        }
    }

    // MARK: - Step Results

    private var stepResultsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Step Results")
                .font(.subheadline.bold())

            ForEach(flow.sortedSteps) { step in
                let result = run.stepResults.first { $0.stepId == step.id }
                stepResultRow(step: step, result: result)
            }
        }
    }

    private func stepResultRow(step: Step, result: StepResult?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Step header (clickable)
            Button(action: { toggleExpanded(step.id) }) {
                HStack(spacing: 10) {
                    // Status icon
                    if let result = result {
                        Image(systemName: result.matched ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(result.matched ? .green : .red)
                    } else {
                        Image(systemName: "minus.circle")
                            .foregroundStyle(.secondary)
                    }

                    // Step info
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.descriptionText)
                            .font(.callout)
                            .foregroundStyle(.primary)

                        if let result = result {
                            Text("\(result.actionsTaken) actions")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if let result = result, !result.transcript.isEmpty {
                        Image(systemName: expandedSteps.contains(step.id) ? "chevron.up" : "chevron.down")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(10)

            // Expanded transcript
            if expandedSteps.contains(step.id), let result = result {
                VStack(alignment: .leading, spacing: 4) {
                    if let failure = result.failureSummary {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(failure)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        .padding(8)
                        .background(.red.opacity(0.05), in: RoundedRectangle(cornerRadius: 4))
                    }

                    ForEach(result.transcript) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "arrow.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)

                            VStack(alignment: .leading, spacing: 1) {
                                HStack {
                                    Text(entry.action)
                                        .font(.caption.bold())
                                    if !entry.spokenPhrase.isEmpty {
                                        Text("-> \"\(entry.spokenPhrase)\"")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if !entry.reasoning.isEmpty {
                                    Text(entry.reasoning)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .italic()
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        }
        .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Video

    private func videoSection(path: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recording")
                .font(.subheadline.bold())

            let url = URL(fileURLWithPath: path)
            VideoPlayer(player: AVPlayer(url: url))
                .frame(height: 360)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    // MARK: - Helpers

    private func toggleExpanded(_ id: UUID) {
        if expandedSteps.contains(id) {
            expandedSteps.remove(id)
        } else {
            expandedSteps.insert(id)
        }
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
