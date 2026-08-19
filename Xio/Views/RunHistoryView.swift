import SwiftUI
import Charts

struct RunHistoryView: View {
    let runs: [Run]
    @State private var selectedRun: Run?

    var sortedRuns: [Run] {
        runs.sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if runs.count >= 2 {
                trendChart
            }

            List(sortedRuns) { run in
                RunHistoryRow(run: run)
                    .onTapGesture {
                        selectedRun = run
                    }
            }
        }
    }

    private var trendChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Success Rate Trend")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            Chart {
                ForEach(runs.sorted { $0.startedAt < $1.startedAt }) { run in
                    LineMark(
                        x: .value("Date", run.startedAt),
                        y: .value("Success", run.successRate * 100)
                    )
                    .foregroundStyle(.tint)
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("Date", run.startedAt),
                        y: .value("Success", run.successRate * 100)
                    )
                    .foregroundStyle(run.overallSuccess ? .green : .red)
                }
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                    AxisValueLabel {
                        Text("\(value.as(Int.self) ?? 0)%")
                    }
                    AxisGridLine()
                }
            }
            .frame(height: 160)
            .padding()
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}
