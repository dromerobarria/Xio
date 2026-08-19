import SwiftUI
import SwiftData

@main
struct XioApp: App {
    @State private var sidecarManager = SidecarManager()
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Project.self,
            Flow.self,
            Step.self,
            Run.self,
            StepResult.self,
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            if hasCompletedOnboarding {
                ContentView()
                    .task {
                        do {
                            try await sidecarManager.start()
                        } catch {
                            // Sidecar will start on demand if eager start fails
                        }
                    }
            } else {
                OnboardingView(hasCompletedOnboarding: $hasCompletedOnboarding)
            }
        }
        .modelContainer(sharedModelContainer)
        .environment(sidecarManager)

        Settings {
            SettingsView()
                .environment(sidecarManager)
        }
    }
}
