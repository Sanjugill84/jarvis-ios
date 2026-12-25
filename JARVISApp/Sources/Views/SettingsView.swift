import SwiftUI

/// App settings: voice, connection mode, remote endpoints, tool calling.
@MainActor
struct SettingsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        let voiceEnabled = appState.voiceEnabled
        let isListening = appState.voiceManager.isListening

        List {
            Section("Voice") {
                HStack {
                    Text("Enable Voice")
                    Spacer()
                    Text(voiceEnabled ? "On" : "Off")
                        .foregroundColor(voiceEnabled ? .green : .secondary)
                }
                HStack {
                    Text("Voice Chat Mode")
                    Spacer()
                    Text(isListening ? "Listening" : "Idle")
                        .foregroundColor(isListening ? .red : .secondary)
                }
                .disabled(true)
                Text("Speech synthesis and recognition via AVFoundation")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("Connection Mode") {
                Picker("Mode", selection: $appState.connectionMode) {
                    ForEach(AppState.ConnectionMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue.capitalized).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Tool Calling & Web Research") {
                Toggle("Enable Tool Calling", isOn: $appState.toolCallingEnabled)
                Text("Allows the local model to use web search, website fetch, and multi-source research via MCP server.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                HStack {
                    Image(systemName: appState.mcpConnected ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundColor(appState.mcpConnected ? .green : .red)
                    Text(appState.mcpConnected ? "MCP Server Connected" : "MCP Server Disconnected")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if appState.mcpConnected {
                    HStack {
                        Image(systemName: "globe")
                            .foregroundColor(.blue)
                            .font(.caption2)
                        Text("Connected via Tailscale HTTPS")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Section("Remote MCP Server") {
                TextField("MCP Server URL", text: Binding(
                    get: { appState.mcpClient.serverURL ?? "" },
                    set: { _ in }
                ))
                .disabled(true)

                SecureField("MCP Auth Token", text: Binding(
                    get: { MCPKeychain.load() ?? "" },
                    set: { newValue in
                        if newValue.isEmpty {
                            MCPKeychain.delete()
                        } else {
                            MCPKeychain.store(newValue)
                        }
                    }
                ))
                .autocapitalization(.never)
                .autocorrectionDisabled()

                Button("Connect to JARVIS MCP") {
                    appState.mcpClient.connectToJarvisMCP(token: MCPClient.authToken)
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

            Section("Security") {
                Text("No shell execution or arbitrary device access.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Website fetching restricted to allowlisted domains.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("MCP auth token stored in iOS Keychain.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("About") {
                HStack {
                    Text("App Version")
                    Spacer()
                    Text("1.0.0").foregroundColor(.secondary)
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
