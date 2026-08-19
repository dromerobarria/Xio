import Foundation
import SwiftData

@Model
final class StepResult {
    @Attribute(.unique) var id: UUID
    var stepId: UUID
    var matched: Bool
    var actionsTaken: Int
    var failureSummary: String?
    var transcript: [TranscriptEntry]

    var run: Run?

    init(stepId: UUID) {
        self.id = UUID()
        self.stepId = stepId
        self.matched = false
        self.actionsTaken = 0
        self.transcript = []
    }
}
