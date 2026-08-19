import SwiftUI

struct SettingsView: View {
    @Environment(SidecarManager.self) private var sidecarManager
    @State private var apiKeyText = ""
    @State private var hasKey = false
    @State private var saveMessage: String?
    @State private var accessibilityGranted = false

    var body: some View {
        Form {
            // API Key section
            Section("Anthropic API Key") {
                SecureField("sk-ant-...", text: $apiKeyText)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button(hasKey ? "Update Key" : "Save Key") {
                        do {
                            try KeychainService.saveAPIKey(apiKeyText)
                            hasKey = true
                            apiKeyText = ""
                            saveMessage = "API key saved successfully."
                        } catch {
                            saveMessage = "Failed to save: \(error.localizedDescription)"
                        }
                    }
                    .disabled(apiKeyText.isEmpty)

                    if hasKey {
                        Button("Delete Key", role: .destructive) {
                            do {
                                try KeychainService.deleteAPIKey()
                                hasKey = false
                                saveMessage = "API key deleted."
                            } catch {
                                saveMessage = "Failed to delete: \(error.localizedDescription)"
                            }
                        }
                    }
                }

                if hasKey {
                    Label("API key is stored in Keychain", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.caption)
                }

                if let message = saveMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // Sidecar section
            Section("Sidecar Status") {
                HStack {
                    Circle()
                        .fill(sidecarManager.isRunning ? .green : .red)
                        .frame(width: 8, height: 8)
                    Text(sidecarManager.isRunning ? "Running" : "Stopped")
                }

                if let port = sidecarManager.port {
                    LabeledContent("Port", value: "\(port)")
                }

                if let error = sidecarManager.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                HStack {
                    Button("Start") {
                        Task {
                            try? await sidecarManager.start()
                        }
                    }
                    .disabled(sidecarManager.isRunning)

                    Button("Stop") {
                        sidecarManager.stop()
                    }
                    .disabled(!sidecarManager.isRunning)
                }
            }

            // Permissions section
            Section("Permissions") {
                HStack {
                    Image(systemName: accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(accessibilityGranted ? .green : .red)
                    Text("Accessibility Access")
                    Spacer()
                    if !accessibilityGranted {
                        Button("Grant") {
                            AccessibilityPermission.requestAccess()
                        }
                    }
                }
            }

            // About section
            Section("About") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1")

                Text("Xio tests web accessibility by automating real VoiceOver navigation driven by AI. Desktop macOS VoiceOver is used to read web pages in a browser window.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 520)
        .onAppear {
            hasKey = KeychainService.hasAPIKey
            accessibilityGranted = AccessibilityPermission.isGranted
        }
    }
}
