import Foundation
import WidgetKit

/// Control Center manager for JARVIS
@MainActor
final class ControlCenterManager: ObservableObject {
    static let shared = ControlCenterManager()

    @Published var isInitialized = false
    @Published var availableControls: [JARVISControl] = []

    private init() {}

    func initialize() {
        guard !isInitialized else { return }
        
        setupControls()
        isInitialized = true
    }

    private func setupControls() {
        availableControls = [
            JARVISControl(
                id: "voice_session",
                title: "Voice Session",
                subtitle: "Start voice interaction",
                icon: "waveform",
                color: .jarvisCyan,
                action: .startVoiceSession
            ),
            JARVISControl(
                id: "quick_chat",
                title: "Quick Chat",
                subtitle: "Send a quick message",
                icon: "bubble.left.and.bubble.right",
                color: .jarvisTeal,
                action: .quickChat
            ),
            JARVISControl(
                id: "model_switch",
                title: "Switch Model",
                subtitle: "Change active model",
                icon: "brain.head.profile",
                color: .jarvisAmber,
                action: .switchModel
            ),
            JARVISControl(
                id: "mcp_toggle",
                title: "MCP Connection",
                subtitle: "Toggle MCP connection",
                icon: "network",
                color: .green,
                action: .toggleMCP
            ),
            JARVISControl(
                id: "run_diagnostics",
                title: "Run Diagnostics",
                subtitle: "System health check",
                icon: "stethoscope",
                color: .jarvisTeal,
                action: .runDiagnostics
            )
        ]
    }

    func refresh() async {
        // Refresh control states
    }

    func executeControl(_ control: JARVISControl) {
        // Execute control action
        switch control.action {
        case .startVoiceSession:
            // Handled by VoiceManager
            break
        case .quickChat:
            // Handled by AppState
            break
        case .switchModel:
            // Handled by ModelManager
            break
        case .toggleMCP:
            // Handled by AppState
            break
        case .runDiagnostics:
            // Handled by AppState
            break
        }
    }
}

// MARK: - Control Types

struct JARVISControl: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: ControlAction
}

enum ControlAction {
    case startVoiceSession
    case quickChat
    case switchModel
    case toggleMCP
    case runDiagnostics
}

// MARK: - Control Widget (for Control Center integration)

import SwiftUI
import WidgetKit
import AppIntents

@available(iOS 18.0, *)
struct JARVISControlWidget: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.control"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(
                action: JARVISStartVoiceIntent(),
                label: {
                    Label("JARVIS", systemImage: "waveform")
                }
            )
        }
        .displayName("JARVIS Voice")
        .description("Start a voice session with JARVIS")
    }
}

@available(iOS 18.0, *)
struct JARVISStartVoiceIntent: AppIntent, ControlActionIntent {
    static var title: LocalizedStringResource = "Start Voice Session"
    static var description: IntentDescription = "Start a voice interaction session with JARVIS"
    
    func perform() async throws -> some IntentResult {
        // Trigger voice session via VoiceManager
        await MainActor.run {
            VoiceManager.shared.startListening { _ in }
        }
        return .result()
    }
}