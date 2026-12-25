import SwiftUI

/// MCP client view: connect to servers, browse tools, and execute calls.
struct MCPView: View {
    @EnvironmentObject var appState: AppState
    @State private var serverURL = ""
    @State private var authToken = ""
    @State private var toolArguments = ""
    @State private var selectedTool: MCPTool?
    @State private var toolResult: String?
    @State private var isCalling = false

    var body: some View {
        List {
            Section("Connect to MCP Server") {
                TextField("Server URL (e.g. http://100.83.76.48:8765/mcp)",
                          text: $serverURL)
                .autocapitalization(TextField.AutocapitalizationType.never)
                .autocorrectionDisabled()

                SecureField("Auth Token (optional)", text: $authToken)

                Button("Connect") {
                    appState.mcpClient.connect(to: serverURL,
                                                token: authToken.isEmpty ? nil : authToken)
                }
                .disabled(appState.mcpConnected)

                Button("Connect to JARVIS MCP (Laptop)") {
                    appState.mcpClient.connectToJarvisMCP(token: authToken.isEmpty ? nil : authToken)
                }
                .disabled(appState.mcpConnected)

                if appState.mcpConnected {
                    Button("Disconnect") {
                        appState.mcpClient.disconnect()
                    }
                    .foregroundColor(.red)
                }

                HStack {
                    Image(systemName: appState.mcpConnected ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundColor(appState.mcpConnected ? .green : .red)
                    Text(appState.mcpConnected ? "Connected" : "Disconnected")
                        .foregroundColor(.secondary)
                }

                if let error = appState.mcpError, !error.isEmpty {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }

            Section("Discovered Tools") {
                if appState.mcpClient.availableTools.isEmpty {
                    Text("No tools discovered. Connect to a server first.")
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    ForEach(appState.mcpClient.availableTools) { tool in
                        ToolRow(tool: tool, isSelected: selectedTool?.id == tool.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedTool = tool
                            }
                    }
                }
            }

            if let tool = selectedTool {
                Section("Execute: \(tool.name)") {
                    TextField("JSON arguments", text: $toolArguments, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(3...6)

                    Button("Call Tool") {
                        isCalling = true
                        Task {
                            do {
                                let args = parseJSONArguments(toolArguments)
                                let result = await appState.mcpClient.callTool(tool.name, arguments: args)
                                toolResult = result.output ?? result.error ?? "No output"
                            } catch {
                                toolResult = "Error: \(error.localizedDescription)"
                            }
                            isCalling = false
                        }
                    }
                    .disabled(isCalling)

                    if isCalling {
                        ProgressView()
                    }

                    if let result = toolResult {
                        Text(result)
                            .font(.system(.caption, design: .monospaced))
                            .padding(8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("MCP Client")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func parseJSONArguments(_ text: String) -> [String: AnyCodable] {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var result: [String: AnyCodable] = [:]
        for (key, value) in json {
            result[key] = AnyCodable(value)
        }
        return result
    }
}

struct ToolRow: View {
    let tool: MCPTool
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(tool.name)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundColor(.blue)
                }
            }
            Text(tool.description)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}
