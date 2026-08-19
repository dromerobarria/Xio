import SwiftUI

struct OnboardingView: View {
    @Binding var hasCompletedOnboarding: Bool
    @State private var currentPage = 0
    @State private var accessibilityGranted = false
    @State private var apiKeyText = ""
    @State private var apiKeySaved = false
    @State private var pollTimer: Timer?

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $currentPage) {
                welcomePage
                    .tag(0)

                permissionsPage
                    .tag(1)

                setupPage
                    .tag(2)
            }
            .tabViewStyle(.automatic)

            // Navigation buttons
            HStack {
                if currentPage > 0 {
                    Button("Back") {
                        withAnimation { currentPage -= 1 }
                    }
                }

                Spacer()

                if currentPage < 2 {
                    Button("Next") {
                        withAnimation { currentPage += 1 }
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    Button("Get Started") {
                        hasCompletedOnboarding = true
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canFinish)
                }
            }
            .padding()
        }
        .frame(width: 600, height: 500)
        .onAppear {
            accessibilityGranted = AccessibilityPermission.isGranted
            apiKeySaved = KeychainService.hasAPIKey
        }
    }

    private var canFinish: Bool {
        accessibilityGranted && apiKeySaved
    }

    // MARK: - Pages

    private var welcomePage: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "accessibility")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            Text("Welcome to Xio")
                .font(.largeTitle.bold())

            Text("Xio tests your web app's accessibility by automating real VoiceOver navigation. Describe a user flow in plain language, and Xio will attempt it using a screen reader — just like a real user would.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)

            VStack(alignment: .leading, spacing: 12) {
                featureRow(icon: "text.bubble", text: "Describe flows in plain language")
                featureRow(icon: "brain", text: "AI parses your description into test steps")
                featureRow(icon: "eye", text: "Real VoiceOver drives the browser")
                featureRow(icon: "checkmark.circle", text: "Get pass/fail results with transcripts")
            }

            Spacer()
        }
        .padding()
    }

    private var permissionsPage: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: accessibilityGranted ? "checkmark.shield.fill" : "shield.lefthalf.filled")
                .font(.system(size: 48))
                .foregroundStyle(accessibilityGranted ? .green : .orange)

            Text("Accessibility Permission")
                .font(.title.bold())

            Text("Xio needs Accessibility access to control VoiceOver and navigate web pages. This permission is required for the automation to work.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)

            if accessibilityGranted {
                Label("Permission Granted", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.headline)
            } else {
                Button("Request Accessibility Access") {
                    AccessibilityPermission.requestAccess()
                    startPollingForPermission()
                }
                .buttonStyle(.borderedProminent)

                Text("After granting access in System Settings, return here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding()
        .onDisappear {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    private var setupPage: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "key.fill")
                .font(.system(size: 48))
                .foregroundStyle(.tint)

            Text("API Key Setup")
                .font(.title.bold())

            Text("Enter your Anthropic API key. This is used by the AI to parse your flow descriptions and navigate VoiceOver. Your key is stored securely in the macOS Keychain.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)

            VStack(spacing: 12) {
                SecureField("sk-ant-...", text: $apiKeyText)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 360)

                Button(apiKeySaved ? "Update Key" : "Save Key") {
                    do {
                        try KeychainService.saveAPIKey(apiKeyText)
                        apiKeySaved = true
                        apiKeyText = ""
                    } catch {
                        // Error saving
                    }
                }
                .disabled(apiKeyText.isEmpty)

                if apiKeySaved {
                    Label("API Key Saved", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            // Status summary
            VStack(alignment: .leading, spacing: 8) {
                statusRow(label: "Accessibility Permission", done: accessibilityGranted)
                statusRow(label: "API Key", done: apiKeySaved)
            }
            .padding()
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))

            Spacer()
        }
        .padding()
    }

    // MARK: - Helpers

    private func featureRow(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundStyle(.tint)
            Text(text)
        }
    }

    private func statusRow(label: String, done: Bool) -> some View {
        HStack {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? .green : .secondary)
            Text(label)
            Spacer()
        }
    }

    private func startPollingForPermission() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            let granted = AccessibilityPermission.isGranted
            if granted {
                accessibilityGranted = true
                pollTimer?.invalidate()
                pollTimer = nil
            }
        }
    }
}
