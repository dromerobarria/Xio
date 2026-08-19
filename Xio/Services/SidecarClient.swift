import Foundation

actor SidecarClient {
    private var webSocket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var pendingRequests: [String: CheckedContinuation<SidecarResponse, Error>] = [:]
    private var eventContinuation: AsyncStream<SidecarResponse>.Continuation?
    private var _eventStream: AsyncStream<SidecarResponse>?
    private var isConnected = false

    var eventStream: AsyncStream<SidecarResponse> {
        if let existing = _eventStream {
            return existing
        }
        let (stream, continuation) = AsyncStream.makeStream(of: SidecarResponse.self)
        self.eventContinuation = continuation
        self._eventStream = stream
        return stream
    }

    func connect(port: Int) async throws {
        let url = URL(string: "ws://127.0.0.1:\(port)")!
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        self.session = session

        let ws = session.webSocketTask(with: url)
        ws.resume()
        self.webSocket = ws
        self.isConnected = true

        // Ensure event stream is initialized
        _ = eventStream

        // Start receive loop
        Task { await receiveLoop() }
    }

    func disconnect() {
        webSocket?.cancel(with: .goingAway, reason: nil)
        webSocket = nil
        isConnected = false
        eventContinuation?.finish()
        eventContinuation = nil
        _eventStream = nil

        // Cancel all pending requests
        for (_, continuation) in pendingRequests {
            continuation.resume(throwing: SidecarClientError.disconnected)
        }
        pendingRequests.removeAll()
    }

    // MARK: - Flow Parsing

    func parseFlow(prompt: String, baseURL: String) async throws -> ParsedFlowResponse {
        let requestId = UUID().uuidString
        let request = SidecarRequest(
            type: "parseFlow",
            requestId: requestId,
            baseURL: baseURL,
            promptText: prompt
        )

        let response = try await sendAndWait(request, requestId: requestId)

        guard let steps = response.steps, let assumptions = response.assumptions else {
            throw SidecarClientError.invalidResponse
        }

        return ParsedFlowResponse(steps: steps, assumptions: assumptions)
    }

    // MARK: - Run Execution

    func startRun(steps: [StepDTO], baseURL: String, deviceEmulation: String? = nil) async throws -> String {
        let requestId = UUID().uuidString
        let request = SidecarRequest(
            type: "startRun",
            requestId: requestId,
            baseURL: baseURL,
            steps: steps,
            deviceEmulation: deviceEmulation
        )

        try await send(request)
        return requestId
    }

    // MARK: - Private

    private func sendAndWait(_ request: SidecarRequest, requestId: String) async throws -> SidecarResponse {
        try await send(request)

        return try await withCheckedThrowingContinuation { continuation in
            pendingRequests[requestId] = continuation
        }
    }

    private func send(_ request: SidecarRequest) async throws {
        guard let ws = webSocket else {
            throw SidecarClientError.notConnected
        }

        let data = try JSONEncoder().encode(request)
        guard let jsonString = String(data: data, encoding: .utf8) else {
            throw SidecarClientError.encodingFailed
        }

        try await ws.send(.string(jsonString))
    }

    private func receiveLoop() async {
        guard let ws = webSocket else { return }

        while isConnected {
            do {
                let message = try await ws.receive()
                switch message {
                case .string(let text):
                    guard let data = text.data(using: .utf8) else { continue }
                    let response = try JSONDecoder().decode(SidecarResponse.self, from: data)
                    handleResponse(response)
                case .data(let data):
                    let response = try JSONDecoder().decode(SidecarResponse.self, from: data)
                    handleResponse(response)
                @unknown default:
                    break
                }
            } catch {
                if isConnected {
                    // Connection lost
                    isConnected = false
                    eventContinuation?.finish()
                }
                break
            }
        }
    }

    private func handleResponse(_ response: SidecarResponse) {
        let requestId = response.requestId

        switch response.type {
        case "flowParsed", "error":
            // One-shot response for a pending request
            if let continuation = pendingRequests.removeValue(forKey: requestId) {
                if response.type == "error" {
                    continuation.resume(throwing: SidecarClientError.sidecarError(response.message ?? "Unknown error"))
                } else {
                    continuation.resume(returning: response)
                }
            }
        case "runEvent":
            // Streamed event — push to the event stream
            eventContinuation?.yield(response)

            // If this is runComplete, also resolve any pending request
            if response.event == .runComplete {
                if let continuation = pendingRequests.removeValue(forKey: requestId) {
                    continuation.resume(returning: response)
                }
            }
        default:
            break
        }
    }
}

enum SidecarClientError: LocalizedError {
    case notConnected
    case disconnected
    case encodingFailed
    case invalidResponse
    case sidecarError(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Not connected to sidecar"
        case .disconnected: return "Disconnected from sidecar"
        case .encodingFailed: return "Failed to encode message"
        case .invalidResponse: return "Invalid response from sidecar"
        case .sidecarError(let msg): return "Sidecar error: \(msg)"
        }
    }
}
