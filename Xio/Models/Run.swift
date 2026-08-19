import Foundation
import SwiftData

@Model
final class Run {
    @Attribute(.unique) var id: UUID
    var startedAt: Date
    var finishedAt: Date?
    var overallSuccess: Bool
    var successRate: Double
    var videoPath: String?

    var flow: Flow?

    @Relationship(deleteRule: .cascade, inverse: \StepResult.run)
    var stepResults: [StepResult]

    init() {
        self.id = UUID()
        self.startedAt = Date()
        self.overallSuccess = false
        self.successRate = 0.0
        self.stepResults = []
    }

    var sortedResults: [StepResult] {
        stepResults.sorted { a, b in
            a.stepId.uuidString < b.stepId.uuidString
        }
    }

    var duration: TimeInterval? {
        guard let finished = finishedAt else { return nil }
        return finished.timeIntervalSince(startedAt)
    }
}
