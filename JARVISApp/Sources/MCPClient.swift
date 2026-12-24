import Foundation
import Combine

/// MCP (Model Context Protocol) client for connecting to external tool servers.
/// Connects to the JARVIS MCP REST bridge (simple HTTP wrapper around MCP tools).
@MainActor
final class MCPClient: ObservableObject {
    static let shared = MCPClient()

    @Published var isConnected = false
    @Published var availableTools: [MCPTool] = []
    @Published var lastError: String?
    @Published var serverURL: String?

    private var cancellables = Set<AnyCancellable>()

    private init() {}

    /// Connect to an MCP REST bridge server.
    func connect(to urlString: String, token: String? = nil) {
        guard let url = URL(string: urlString) else {
            lastError = "Invalid MCP server URL"
            return
        }

        serverURL = urlString

        Task {
            do {
                try await fetchTools(baseURL: urlString, token: token)
                await MainActor.run {
                    self.isConnected = true
                    self.lastError = nil
                }
            } catch {
                await MainActor.run {
                    self.isConnected = false
                    self.lastError = error.localizedDescription
                }
            }
        }
    }

    func disconnect() {
        isConnected = false
        availableTools = []
        serverURL = nil
    }

    /// Fetch the list of available tools from the MCP server.
    private func fetchTools(baseURL: String, token: String?) async throws {
        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespaces) + "/mcp/tools") else {
            throw MCPError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw MCPError.toolsListFailed
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
        guard let toolsArray = json["tools"] as? [[String: Any]] else {
            throw MCPError.toolsListFailed
        }

        var mcpTools: [MCPTool] = []
        for toolDict in toolsArray {
            if let name = toolDict["name"] as? String {
                let description = toolDict["description"] as? String ?? ""
                let inputSchema = (toolDict["inputSchema"] as? [String: AnyCodable]) ?? [:]
                mcpTools.append(MCPTool(
                    id: name,
                    name: name,
                    description: description,
                    inputSchema: inputSchema
                ))
            }
        }

        await MainActor.run {
            self.availableTools = mcpTools
        }
    }

    /// Call an MCP tool via the REST bridge.
    func callTool(_ toolName: String, arguments: [String: AnyCodable]) async -> MCPToolResult {
        guard let serverURL = serverURL,
              let url = URL(string: serverURL.trimmingCharacters(in: .whitespaces) + "/mcp/call") else {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: "Not connected to MCP server")
        }

        let payload: [String: Any] = [
            "tool": toolName,
            "arguments": arguments
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return MCPToolResult(toolName: toolName, success: false, output: nil, error: "MCP tool call failed: HTTP \(response as? HTTPURLResponse ?? 0)")
            }

            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            let success = json["success"] as? Bool ?? false
            let output = json["output"] as? String
            let error = json["error"] as? String

            return MCPToolResult(toolName: toolName, success: success, output: output, error: error)
        } catch {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: error.localizedDescription)
        }
    }

    /// Connect to the jarvis-mcp REST bridge on the Kali laptop via Tailscale/LAN.
    func connectToJarvisMCP() {
        // Try Tailscale first, then LAN, then HTTPS tailnet
        let candidates = [
            "http://100.83.76.48:8766",      // Kali Tailscale IP (MCP REST bridge)
            "http://192.168.0.198:8766",     // Kali LAN IP (MCP REST bridge)
            "https://kali.tail11a785.ts.net:8766",  // Kali HTTPS tailnet (MCP REST bridge)
        ]

        for candidate in candidates {
            connect(to: candidate)
            return // connection is async; try first candidate
        }
        lastError = "No MCP server reachable"
    }
}

enum MCPError: Error, LocalizedError {
    case invalidURL
    case toolsListFailed
    case notConnected

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid MCP server URL"
        case .toolsListFailed: return "Failed to list MCP tools"
        case .notConnected: return "Not connected to MCP server"
        }
    }
}
