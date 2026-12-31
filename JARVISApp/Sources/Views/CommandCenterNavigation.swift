import SwiftUI

/// Navigation wrapper for Command Center with proper tab handling
struct CommandCenterNavigation: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: ContentView.Tab = .chat

    var body: some View {
        TabView(selection: $selectedTab) {
            // Brain Tab
            NavigationStack {
                BrainView()
            }
            .tabItem {
                Label("Brain", systemImage: "brain.head.profile")
            }
            .tag(ContentView.Tab.brain)

            // Chat Tab
            NavigationStack {
                ChatView()
            }
            .tabItem {
                Label("Chat", systemImage: "bubble.left.and.bubble.right.fill")
            }
            .tag(ContentView.Tab.chat)

            // Voice Tab
            NavigationStack {
                VoiceView()
            }
            .tabItem {
                Label("Voice", systemImage: "waveform")
            }
            .tag(ContentView.Tab.voice)

            // Command Center Tab
            NavigationStack {
                CommandCenterView()
            }
            .tabItem {
                Label("Command Center", systemImage: "rectangle.3.group")
            }
            .tag(ContentView.Tab.commandCenter)

            // Settings Tab
            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape.fill")
            }
            .tag(ContentView.Tab.settings)
        }
        .tint(Color.jarvisCyan)
    }
}

// Re-export ContentView.Tab for use here
extension ContentView {
    enum Tab: String, CaseIterable, Identifiable {
        case brain = "Brain"
        case chat = "Chat"
        case voice = "Voice"
        case commandCenter = "Command Center"
        case settings = "Settings"

        var id: String { rawValue }
    }
}