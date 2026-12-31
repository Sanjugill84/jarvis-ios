import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var liveActivityManager: LiveActivityManager
    @EnvironmentObject var controlCenterManager: ControlCenterManager
    @State private var selectedTab: Tab = .chat

    enum Tab: String, CaseIterable, Identifiable {
        case brain = "Brain"
        case chat = "Chat"
        case voice = "Voice"
        case commandCenter = "Command Center"
        case settings = "Settings"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .brain: return "brain.head.profile"
            case .chat: return "bubble.left.and.bubble.right.fill"
            case .voice: return "waveform"
            case .commandCenter: return "rectangle.3.group"
            case .settings: return "gearshape.fill"
            }
        }

        var iconSelected: String {
            switch self {
            case .brain: return "brain.head.profile.fill"
            case .chat: return "bubble.left.and.bubble.right.fill"
            case .voice: return "waveform.circle.fill"
            case .commandCenter: return "rectangle.3.group.fill"
            case .settings: return "gearshape.fill"
            }
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            // Brain Tab - Model Center
            NavigationStack {
                BrainView()
            }
            .tabItem {
                Label(Tab.brain.rawValue, systemImage: selectedTab == .brain ? Tab.brain.iconSelected : Tab.brain.icon)
            }
            .tag(Tab.brain)
            .badge(appState.inferenceManager.isModelLoaded ? "" : "!")

            // Chat Tab - Conversation Interface
            NavigationStack {
                ChatView()
            }
            .tabItem {
                Label(Tab.chat.rawValue, systemImage: selectedTab == .chat ? Tab.chat.iconSelected : Tab.chat.icon)
            }
            .tag(Tab.chat)
            .badge(appState.activeConversation?.unreadCount ?? 0 > 0 ? "\(appState.activeConversation!.unreadCount)" : "")

            // Voice Tab - Voice Interaction
            NavigationStack {
                VoiceView()
            }
            .tabItem {
                Label(Tab.voice.rawValue, systemImage: selectedTab == .voice ? Tab.voice.iconSelected : Tab.voice.icon)
            }
            .tag(Tab.voice)
            .badge(voiceManager.isListening ? "●" : (voiceManager.isSpeaking ? "▶" : ""))

            // Command Center Tab - System Control
            NavigationStack {
                CommandCenterView()
            }
            .tabItem {
                Label(Tab.commandCenter.rawValue, systemImage: selectedTab == .commandCenter ? Tab.commandCenter.iconSelected : Tab.commandCenter.icon)
            }
            .tag(Tab.commandCenter)

            // Settings Tab
            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label(Tab.settings.rawValue, systemImage: selectedTab == .settings ? Tab.settings.iconSelected : Tab.settings.icon)
            }
            .tag(Tab.settings)
        }
        .tint(Color.jarvisCyan)
        .overlay(alignment: .topTrailing) {
            StatusOverlay()
        }
        .onAppear {
            // Configure tab bar appearance
            let appearance = UITabBarAppearance()
            appearance.configureWithTransparentBackground()
            appearance.backgroundColor = UIColor(Color.jarvisBackground.opacity(0.95))
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
        .onChange(of: selectedTab) { _, newTab in
            // Track tab selection for analytics
            Task {
                await appState.trackTabSelection(newTab)
            }
            
            // Handle tab-specific initialization
            switch newTab {
            case .voice:
                // Ensure voice is ready
                if !voiceManager.isInitialized {
                    Task { await voiceManager.initialize() }
                }
            case .brain:
                // Refresh model status
                Task { await appState.refreshModelStatus() }
            case .chat:
                // Ensure active conversation
                if appState.activeConversation == nil {
                    if let existing = appState.conversations.first {
                        appState.activeConversation = existing
                    } else {
                        appState.startNewConversation()
                    }
                }
            case .commandCenter:
                // Refresh system status
                Task { await controlCenterManager.refresh() }
            case .settings:
                break
            }
        }
    }
}

// MARK: - Status Overlay

struct StatusOverlay: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var voiceManager: VoiceManager
    @EnvironmentObject var networkMonitor: NetworkMonitor

    var body: some View {
        VStack(spacing: 6) {
            // Connection Status
            HStack(spacing: 6) {
                Circle()
                    .fill(connectionColor)
                    .frame(width: 8, height: 8)
                    .overlay(
                        Circle()
                            .stroke(Color.jarvisBackground, lineWidth: 2)
                    )
                Text(connectionLabel)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.jarvisSurfaceElevated.opacity(0.9))
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
            )

            // Voice Status
            if voiceManager.isListening || voiceManager.isSpeaking {
                HStack(spacing: 4) {
                    Image(systemName: voiceManager.isListening ? "mic.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(voiceManager.isListening ? Color.jarvisOffline : Color.jarvisTeal)
                        .symbolEffect(.pulse, options: .repeating, value: voiceManager.isListening)
                    Text(voiceManager.isListening ? "Listening" : "Speaking")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.jarvisSurfaceElevated.opacity(0.9))
                .cornerRadius(10)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
                .transition(.opacity.combined(with: .scale))
            }

            // MCP Error
            if let error = appState.mcpError, !error.isEmpty {
                Text("MCP: \(error)")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisAmber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.jarvisSurfaceElevated.opacity(0.9))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.jarvisAmber.opacity(0.3), lineWidth: 1)
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.top, 50)
        .padding(.trailing, 16)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: voiceManager.isListening)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: voiceManager.isSpeaking)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: appState.mcpError)
    }

    private var connectionColor: Color {
        if appState.mcpConnected {
            return Color.jarvisOnline
        } else if appState.connectionMode == .local {
            return Color.jarvisTeal
        } else {
            return Color.jarvisOffline
        }
    }

    private var connectionLabel: String {
        if appState.mcpConnected {
            return "MCP Connected"
        } else {
            return appState.connectionModeLabel
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
        .environmentObject(AppState.shared)
        .environmentObject(VoiceManager.shared)
        .environmentObject(LiveActivityManager.shared)
        .environmentObject(ControlCenterManager.shared)
        .preferredColorScheme(.dark)
}