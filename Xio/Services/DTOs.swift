import Foundation

// MARK: - Data Transfer Objects for WebSocket Communication
// These types are used across actor boundaries (SidecarClient actor),
// so they must not be MainActor-isolated.

nonisolated struct StepDTO: Codable, Sendable {
    var id: Int
    var description: String
    var expectedLabelHints: [String]
    var expectedRole: String?
    var action: String // "activate" | "read" | "fill"
    var fillValue: String?
}

nonisolated struct ParsedFlowResponse: Codable, Sendable {
    var steps: [StepDTO]
    var assumptions: [String]
}

nonisolated struct TranscriptEntryDTO: Codable, Sendable {
    var action: String
    var spokenPhrase: String
    var itemText: String
    var reasoning: String
}

// MARK: - Run Events (streamed from sidecar)

nonisolated enum RunEventKind: String, Codable, Sendable {
    case stepStarted
    case action
    case stepResult
    case runComplete
}

nonisolated struct RunEvent: Codable, Sendable {
    var requestId: String
    var event: RunEventKind
    var payload: RunEventPayload
}

nonisolated enum RunEventPayload: Codable, Sendable {
    case stepStarted(StepStartedPayload)
    case action(ActionPayload)
    case stepResult(StepResultPayload)
    case runComplete(RunCompletePayload)

    nonisolated struct StepStartedPayload: Codable, Sendable {
        var stepIndex: Int
    }

    nonisolated struct ActionPayload: Codable, Sendable {
        var stepIndex: Int
        var action: String
        var spokenPhrase: String
        var itemText: String
        var reasoning: String
    }

    nonisolated struct StepResultPayload: Codable, Sendable {
        var stepIndex: Int
        var matched: Bool
        var actionsTaken: Int
        var transcript: [TranscriptEntryDTO]
        var failureSummary: String?
    }

    nonisolated struct RunCompletePayload: Codable, Sendable {
        var overallSuccess: Bool
        var successRate: Double
        var videoPath: String?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let val = try? container.decode(RunCompletePayload.self) {
            self = .runComplete(val)
        } else if let val = try? container.decode(StepResultPayload.self) {
            self = .stepResult(val)
        } else if let val = try? container.decode(ActionPayload.self) {
            self = .action(val)
        } else {
            let val = try container.decode(StepStartedPayload.self)
            self = .stepStarted(val)
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .stepStarted(let val): try container.encode(val)
        case .action(let val): try container.encode(val)
        case .stepResult(let val): try container.encode(val)
        case .runComplete(let val): try container.encode(val)
        }
    }
}

// MARK: - Messages sent TO sidecar

nonisolated struct SidecarRequest: Codable, Sendable {
    var type: String
    var requestId: String
    var baseURL: String?
    var promptText: String?
    var steps: [StepDTO]?
    var deviceEmulation: String?
}

// MARK: - Messages received FROM sidecar

nonisolated struct SidecarResponse: Codable, Sendable {
    var type: String
    var requestId: String
    var steps: [StepDTO]?
    var assumptions: [String]?
    var event: RunEventKind?
    var payload: RunEventPayload?
    var message: String?
}
