import Foundation
import SwiftData

@Model
final class Flow {
    @Attribute(.unique) var id: UUID
    var promptText: String
    var assumptions: [String]

    var project: Project?

    @Relationship(deleteRule: .cascade, inverse: \Step.flow)
    var steps: [Step]

    @Relationship(deleteRule: .cascade, inverse: \Run.flow)
    var runs: [Run]

    init(promptText: String) {
        self.id = UUID()
        self.promptText = promptText
        self.assumptions = []
        self.steps = []
        self.runs = []
    }

    var sortedSteps: [Step] {
        steps.sorted { $0.orderIndex < $1.orderIndex }
    }

    var latestRun: Run? {
        runs.sorted { $0.startedAt > $1.startedAt }.first
    }
}
