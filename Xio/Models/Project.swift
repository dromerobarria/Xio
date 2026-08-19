import Foundation
import SwiftData

@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var name: String
    var baseURL: String
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \Flow.project)
    var flows: [Flow]

    init(name: String, baseURL: String) {
        self.id = UUID()
        self.name = name
        self.baseURL = baseURL
        self.createdAt = Date()
        self.flows = []
    }
}
