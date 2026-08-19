import Foundation
import SwiftData

enum ActionType: String, Codable, CaseIterable, Sendable {
    case activate
    case read
    case fill
}

@Model
final class Step {
    @Attribute(.unique) var id: UUID
    var orderIndex: Int
    var descriptionText: String
    var expectedLabelHints: [String]
    var expectedRole: String?
    var action: ActionType
    var fillValue: String?

    var flow: Flow?

    init(orderIndex: Int, descriptionText: String, action: ActionType, expectedLabelHints: [String] = [], expectedRole: String? = nil, fillValue: String? = nil) {
        self.id = UUID()
        self.orderIndex = orderIndex
        self.descriptionText = descriptionText
        self.expectedLabelHints = expectedLabelHints
        self.expectedRole = expectedRole
        self.action = action
        self.fillValue = fillValue
    }
}
