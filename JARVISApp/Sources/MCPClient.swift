import Foundation
import Combine

/// MCP (Model Context Protocol) client for connecting to external tool servers.
@MainActor
final class MCPClient: ObservableObject {
    static let shared = MCPClient()

    @Published var isConnected = false
    @Published var availableTools: [MCPTool] = []
    @Published var lastError: String?
    @Published var serverURL: String?

    private var session: URLSession?
    private var streamTask: Task<Void, Never>?
    private var endpoint: URL?
    private var authToken: String?

    private init() {}

    func connect(to urlString: String, token: String? = nil) {
        guard let url = URL(string: urlString) else {
            lastError = "Invalid MCP server URL"
            return
        }

        endpoint = url
        authToken = token
        serverURL = urlString

        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        // Initialize MCP session
        Task {
            do {
                try await initializeSession(request: request)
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
        streamTask?.cancel()
        streamTask = nil
        isConnected = false
        availableTools = []
        endpoint = nil
        authToken = nil
        serverURL = nil
    }

    private func initializeSession(request: URLRequest) async throws {
        // MCP initialize handshake
        let initPayload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": [
                "protocolVersion": "2024-11-05",
                "capabilities": ["sampling", "tools"],
                "clientInfo": ["name": "JARVIS iOS", "version": "1.0.0"]
            ]
        ]

        var req = request
        req.httpMethod = "POST"
        req.httpBody = try JSONSerialization.data(withJSONObject: initPayload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw MCPError.initializationFailed
        }

        // List available tools
        try await listTools()
    }

    private func listTools() async throws {
        guard let endpoint = endpoint else { return }

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 2,
            "method": "tools/list",
            "params": [:]
        ]

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = authToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw MCPError.toolsListFailed
        }

        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let result = json["result"] as? [String: Any],
           let tools = result["tools"] as? [[String: Any]] {
            var mcpTools: [MCPTool] = []
            for tool in tools {
                if let name = tool["name"] as? String,
                   let description = tool["description"] as? String {
                    let inputSchema = tool["inputSchema"] as? [String: AnyCodable] ?? [:]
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
    }

    /// Call an MCP tool and return the result.
    func callTool(_ toolName: String, arguments: [String: AnyCodable]) async -> MCPToolResult {
        guard let endpoint = endpoint else {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: "Not connected to MCP server")
        }

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": [
                "name": toolName,
                "arguments": arguments
            ]
        ]

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = authToken {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return MCPToolResult(toolName: toolName, success: false, output: nil, error: "MCP tool call failed")
            }

            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let result = json["result"] as? [String: Any],
               let output = result["content"] as? String {
                return MCPToolResult(toolName: toolName, success: true, output: output, error: nil)
            }

            return MCPToolResult(toolName: toolName, success: false, output: nil, error: "Unexpected MCP response")
        } catch {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: error.localizedDescription)
        }
    }

    /// Connect to the jarvis-mcp server on the Kali laptop via Tailscale/LAN.
    func connectToJarvisMCP() {
        // Try Tailscale first, then LAN
        let candidates = [
            "http://100.83.76.48:8765/mcp",
            "http://192.168.0.198:8765/mcp",
            "https://kali.tail11a785.ts.net/mcp"
        ]

        for candidate in candidates {
            connect(to: candidate)
            return // try first available; connection is async
        }
        lastError = "No MCP server reachable"
    }
}

enum MCPError: Error, LocalizedError {
    case initializationFailed
    case toolsListFailed
    case notConnected

    var errorDescription: String? {
        switch self {
        case .initializationFailed: return "Failed to initialize MCP session"
        case .toolsListFailed: return "Failed to list MCP tools"
        case .notConnected: return "Not connected to MCP server"
        }
    }
}
