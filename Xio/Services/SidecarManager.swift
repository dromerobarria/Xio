import Foundation

enum SidecarError: LocalizedError {
    case sidecarNotFound
    case invalidPort
    case launchFailed(String)
    case notRunning
    case noAPIKey

    var errorDescription: String? {
        switch self {
        case .sidecarNotFound:
            return "Sidecar binary not found in app bundle"
        case .invalidPort:
            return "Sidecar did not report a valid port"
        case .launchFailed(let reason):
            return "Sidecar failed to launch: \(reason)"
        case .notRunning:
            return "Sidecar is not running"
        case .noAPIKey:
            return "No Anthropic API key configured"
        }
    }
}

@Observable
final class SidecarManager {
    private var process: Process?
    private(set) var isRunning = false
    private(set) var port: Int?
    private(set) var lastError: String?

    private var client: SidecarClient?

    var sidecarClient: SidecarClient? {
        client
    }

    func start() async throws {
        guard !isRunning else { return }

        guard let apiKey = KeychainService.loadAPIKey(), !apiKey.isEmpty else {
            throw SidecarError.noAPIKey
        }

        // In development, use tsx to run the sidecar source directly.
        // In production, use the bundled SEA binary.
        let sidecarURL: URL
        let arguments: [String]

        if let bundledURL = Bundle.main.url(forResource: "xio-sidecar", withExtension: nil, subdirectory: "sidecar") {
            sidecarURL = bundledURL
            arguments = []
        } else {
            // Development fallback: run via npx tsx
            let projectRoot = Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()

            let sidecarDir = projectRoot.appendingPathComponent("sidecar")
            let npxURL = URL(fileURLWithPath: "/usr/local/bin/npx")
            let homebrewNpx = URL(fileURLWithPath: "/opt/homebrew/bin/npx")

            if FileManager.default.fileExists(atPath: homebrewNpx.path) {
                sidecarURL = homebrewNpx
            } else if FileManager.default.fileExists(atPath: npxURL.path) {
                sidecarURL = npxURL
            } else {
                throw SidecarError.sidecarNotFound
            }

            arguments = ["tsx", sidecarDir.appendingPathComponent("src/index.ts").path]
        }

        let proc = Process()
        proc.executableURL = sidecarURL
        proc.arguments = arguments

        var env = ProcessInfo.processInfo.environment
        env["ANTHROPIC_API_KEY"] = apiKey
        proc.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        proc.terminationHandler = { [weak self] terminatedProcess in
            let status = terminatedProcess.terminationStatus
            Task { @MainActor [weak self] in
                self?.isRunning = false
                self?.port = nil
                self?.client = nil
                if status != 0 {
                    self?.lastError = "Sidecar exited with code \(status)"
                }
            }
        }

        do {
            try proc.run()
        } catch {
            throw SidecarError.launchFailed(error.localizedDescription)
        }

        self.process = proc
        self.isRunning = true
        self.lastError = nil

        // Read the port from the first line of stdout
        let portString = try await readFirstLine(from: stdoutPipe)
        guard let parsedPort = Int(portString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            proc.terminate()
            self.isRunning = false
            throw SidecarError.invalidPort
        }

        self.port = parsedPort

        // Connect the WebSocket client
        let newClient = SidecarClient()
        try await newClient.connect(port: parsedPort)
        self.client = newClient
    }

    func stop() {
        let clientToDisconnect = client
        client = nil
        process?.terminate()
        process = nil
        isRunning = false
        port = nil
        Task {
            await clientToDisconnect?.disconnect()
        }
    }

    func ensureRunning() async throws {
        if !isRunning {
            try await start()
        }
    }

    private func readFirstLine(from pipe: Pipe) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    continuation.resume(throwing: SidecarError.invalidPort)
                    return
                }
                if let str = String(data: data, encoding: .utf8), !str.isEmpty {
                    pipe.fileHandleForReading.readabilityHandler = nil
                    // Extract just the first line
                    let firstLine = str.components(separatedBy: .newlines).first ?? str
                    continuation.resume(returning: firstLine)
                }
            }
        }
    }
}
