import SwiftUI

/// MCP View - Model Context Protocol connection management
struct MCPView: View {
    @EnvironmentObject var appState: AppState
    @State private var token = ""
    @State private var showingTokenAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Connection Status") {
                    HStack {
                        Circle()
                            .fill(appState.mcpConnected ? Color.green : Color.red)
                            .frame(width: 12, height: 12)
                        Text(appState.mcpConnected ? "Connected" : "Disconnected")
                            .font(.headline)
                        Spacer()
                        if let error = appState.mcpError {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                        }
                    }
                }

                Section("MCP Server") {
                    TextField("Server URL", text: Binding(
                        get: { AppState.shared.connectionMode.label },
                        set: { _ in }
                    ))
                    .disabled(true)

                    SecureField("MCP Token", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Actions") {
                    Button(appState.mcpConnected ? "Disconnect" : "Connect") {
                        if appState.mcpConnected {
                            appState.disconnectMCP()
                        } else {
                            Task {
                                try? await appState.connectMCP(token: token)
                            }
                        }
                    }
                    .disabled(token.isEmpty && !appState.mcpConnected)

                    Button("Test Connection") {
                        // Test connection
                    }
                    .disabled(!appState.mcpConnected)
                }

                Section("Available Tools") {
                    if appState.mcpConnected, !appState.mcpClient.availableTools.isEmpty {
                        ForEach(appState.mcpClient.availableTools) { tool in
                            VStack(alignment: .leading) {
                                Text(tool.name)
                                    .font(.headline)
                                Text(tool.description)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    } else {
                        Text("No tools available")
                            .foregroundColor(.secondary)
                    }
                }

                Section("Server Info") {
                    if let info = appState.mcpClient.serverInfo {
                        HStack { Text("Name"); Spacer(); Text(info.name) }
                        HStack { Text("Version"); Spacer(); Text(info.version) }
                        HStack { Text("Tools"); Spacer(); Text("\(info.tools)") }
                        HStack { Text("Uptime"); Spacer(); Text(formatUptime(info.uptime)) }
                    } else {
                        Text("Not connected")
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("MCP")
        }
    }

    private func formatUptime(_ uptime: TimeInterval) -> String {
        let hours = Int(uptime) / 3600
        let minutes = Int(uptime) % 3600 / 60
        return "\(hours)h \(minutes)m"
    }
}