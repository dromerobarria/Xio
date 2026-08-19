import Foundation

struct TranscriptEntry: Codable, Identifiable, Sendable {
    var id: UUID
    var timestamp: Date
    var action: String
    var spokenPhrase: String
    var itemText: String
    var reasoning: String

    init(action: String, spokenPhrase: String, itemText: String = "", reasoning: String = "") {
        self.id = UUID()
        self.timestamp = Date()
        self.action = action
        self.spokenPhrase = spokenPhrase
        self.itemText = itemText
        self.reasoning = reasoning
    }
}
