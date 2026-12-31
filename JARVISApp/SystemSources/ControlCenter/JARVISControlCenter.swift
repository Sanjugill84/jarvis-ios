import SwiftUI
import WidgetKit

/// JARVIS Control Center Widget
struct JARVISControlWidget: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.control"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetToggle("Voice Session", isOn: false) { isOn in
                await MainActor.run {
                    if isOn {
                        VoiceManager.shared.startListening { _ in }
                    } else {
                        VoiceManager.shared.stopListening()
                        VoiceManager.shared.stopSpeaking()
                    }
                }
            } label: {
                Label("JARVIS Voice", systemImage: "waveform")
            }
            .tint(.cyan)
        }
        .displayName("JARVIS Voice")
        .description("Start or stop a voice session with JARVIS")
    }
}

/// Quick Chat Control
struct JARVISQuickChatControl: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.quickchat"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton("Quick Chat") {
                // Open app to chat
            } label: {
                Label("Quick Chat", systemImage: "bubble.left.and.bubble.right")
            }
        }
        .displayName("JARVIS Quick Chat")
        .description("Open JARVIS for a quick chat")
    }
}

/// Model Switch Control
struct JARVISModelSwitchControl: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.modelswitch"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton("Switch Model") {
                // Would show model picker
            } label: {
                Label("Switch Model", systemImage: "brain.head.profile")
            }
        }
        .displayName("JARVIS Model Switch")
        .description("Switch the active JARVIS model")
    }
}

/// Diagnostics Control
struct JARVISDiagnosticsControl: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.diagnostics"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton("Run Diagnostics") {
                // Would run diagnostics
            } label: {
                Label("Diagnostics", systemImage: "stethoscope")
            }
        }
        .displayName("JARVIS Diagnostics")
        .description("Run system diagnostics")
    }
}

/// MCP Toggle Control
struct JARVISMCPControl: ControlWidget {
    static var kind: String = "com.sanju.jarvis.agi.mcp"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetToggle("MCP Connection", isOn: AppState.shared.mcpConnected) { isOn in
                await MainActor.run {
                    if isOn {
                        Task {
                            try? await AppState.shared.connectMCP(token: MCPKeychain.load() ?? "")
                        }
                    } else {
                        AppState.shared.disconnectMCP()
                    }
                }
            } label: {
                Label("MCP Connection", systemImage: "network")
            }
            .tint(.green)
        }
        .displayName("JARVIS MCP")
        .description("Toggle MCP server connection")
    }
}

/// Control Widget Bundle
struct JARVISControlWidgetBundle: ControlWidgetBundle {
    var body: some ControlWidget {
        JARVISControlWidget()
        JARVISQuickChatControl()
        JARVISModelSwitchControl()
        JARVISDiagnosticsControl()
        JARVISMCPControl()
    }
}