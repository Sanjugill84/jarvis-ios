import SwiftUI

/// App settings: voice, connection mode, remote endpoints.
@MainActor
struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject private var voiceManager = VoiceManager.shared
    @ObservedObject private var inferenceManager = InferenceManager.shared
    @ObservedObject private var spotlightIndexer = ConversationSpotlightIndexer.shared

    var body: some View {
        List {
            Section("Voice") {
                HStack {
                    Text("Enable Voice")
                    Spacer()
                    Text(appState.voiceEnabled ? "On" : "Off")
                        .foregroundColor(appState.voiceEnabled ? .green : .secondary)
                }
                HStack {
                    Text("Voice Chat Mode")
                    Spacer()
                    Text(appState.voiceManager.isListening ? "Listening" : "Idle")
                        .foregroundColor(appState.voiceManager.isListening ? .red : .secondary)
                }
                .disabled(true)
                Toggle(
                    "On-device Speech Recognition Only",
                    isOn: $voiceManager.onDeviceSpeechOnly
                )
                Text("When enabled, voice audio is never sent to Apple's network speech service. If the device cannot recognize the selected language locally, JARVIS reports that instead of silently switching online.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let voiceError = voiceManager.lastError {
                    Text(voiceError)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                Text("Automatic TTS: Hindi for Devanagari text, Indian English otherwise.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Connection Mode") {
                Picker("Mode", selection: $appState.connectionMode) {
                    ForEach(ConnectionMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue.capitalized).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Privacy and Memory") {
                Toggle(
                    "Share memory with remote AI providers",
                    isOn: $inferenceManager.shareMemoryWithRemoteModels
                )
                Text("Off by default. When enabled, JARVIS may attach relevant excerpts from previous conversations to prompts sent to a remote model. Local models can use local memory without this setting.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Toggle(
                    "Share imported documents with remote AI providers",
                    isOn: $inferenceManager.shareKnowledgeWithRemoteModels
                )
                Text("Separate opt-in, also off by default. Imported document excerpts remain on-device unless you enable this for remote model requests.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Device Search") {
                Toggle(
                    "Find JARVIS conversations in iPhone Search",
                    isOn: $spotlightIndexer.isEnabled
                )
                Text("Off by default. When enabled, only conversation titles and message counts are indexed in a private on-device Spotlight index protected while the iPhone is locked. Message bodies are never indexed.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let spotlightError = spotlightIndexer.lastError {
                    Text(spotlightError)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            Section("Remote MCP Server") {
                TextField("MCP Server URL", text: Binding(
                    get: { appState.mcpClient.serverURL ?? "" },
                    set: { _ in }
                ))
                .disabled(true)
                .autocorrectionDisabled()

                SecureField("MCP Auth Token", text: Binding(
                    get: { MCPKeychain.load() ?? "" },
                    set: { newValue in
                        if newValue.isEmpty {
                            _ = MCPKeychain.delete()
                        } else {
                            _ = MCPKeychain.store(
                                newValue,
                                forHost: "jarvis-ec2.taildddc83.ts.net"
                            )
                        }
                    }
                ))
                .autocorrectionDisabled()

                Button("Connect to JARVIS MCP") {
                    Task {
                        await appState.mcpClient.connectToJarvisMCP(token: MCPKeychain.load())
                    }
                }
                .disabled(appState.mcpConnected)

                if appState.mcpConnected {
                    Button("Disconnect MCP") {
                        appState.mcpClient.disconnect()
                    }
                    .foregroundColor(.red)
                }

                if let error = appState.mcpError, !error.isEmpty {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            Section("Available MCP Tools") {
                if appState.mcpClient.availableTools.isEmpty {
                    Text("No tools discovered.")
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    ForEach(appState.mcpClient.availableTools) { tool in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tool.name)
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text(tool.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            Section("About") {
                HStack {
                    Text("App Version")
                    Spacer()
                    Text("2.0.0").foregroundColor(.secondary)
                }
                HStack {
                    Text("Build")
                    Spacer()
                    Text("Native iOS • iOS 26").foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
    }
}
