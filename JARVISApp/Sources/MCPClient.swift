import Foundation

/// MCP (Model Context Protocol) client for JARVIS VM communication
@MainActor
final class MCPClient: ObservableObject {
    static let shared = MCPClient()

    @Published var isConnected = false
    @Published var availableTools: [MCPTool] = []
    @Published var serverInfo: MCPServerInfo?

    private var webSocketTask: URLSessionWebSocketTask?
    private var session: URLSession?
    private var authToken: String?
    private var reconnectTimer: Timer?
    private let baseURL = "https://jarvis-ec2.taildddc83.ts.net:8766"

    private init() {
        session = URLSession(configuration: .default)
    }

    func connectToJarvisMCP(token: String) async throws {
        authToken = token
        isConnected = false

        // For REST API, we don't need persistent WebSocket
        // Just verify connection and fetch tools
        try await fetchServerInfo()
        try await fetchTools()
        
        isConnected = true
    }

    func disconnect() {
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        reconnectTimer?.invalidate()
        reconnectTimer = nil
        isConnected = false
        availableTools = []
        serverInfo = nil
    }

    func executeTool(_ tool: String, parameters: [String: Any]) async throws -> MCPToolResult {
        guard isConnected else { throw MCPError.notConnected }

        let url = URL(string: "\(baseURL)/tools/\(tool)/execute")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: parameters)

        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse else {
            throw MCPError.invalidResponse
        }

        if httpResponse.statusCode == 401 {
            isConnected = false
            throw MCPError.unauthorized
        }

        guard httpResponse.statusCode == 200 else {
            throw MCPError.serverError(httpResponse.statusCode)
        }

        return try JSONDecoder().decode(MCPToolResult.self, from: data)
    }

    private func fetchServerInfo() async throws {
        let url = URL(string: "\(baseURL)/health")!
        var request = URLRequest(url: url)
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, _) = try await URLSession.shared.data(for: request)
        serverInfo = try JSONDecoder().decode(MCPServerInfo.self, from: data)
    }

    private func fetchTools() async throws {
        let url = URL(string: "\(baseURL)/tools")!
        var request = URLRequest(url: url)
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(MCPToolsResponse.self, from: data)
        availableTools = response.tools
    }

    func sendMessage(_ message: String) async throws -> String {
        let url = URL(string: "\(baseURL)/chat")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = authToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["message": message])

        let (data, response) = try await URLSession.shared.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw MCPError.serverError((response as? HTTPURLResponse)?.statusCode ?? 0)
        }

        let result = try JSONDecoder().decode(MCPChatResponse.self, from: data)
        return result.response
    }
}

// MARK: - MCP Types

public struct MCPTool: Identifiable, Codable, Sendable {
    public let id = UUID()
    public let name: String
    public let description: String
    public let parameters: [String: MCPParameter]
}

public struct MCPParameter: Codable, Sendable {
    public let type: String
    public let description: String
    public let required: Bool
}

struct MCPServerInfo: Codable {
    let name: String
    let version: String
    let tools: Int
    let uptime: TimeInterval
}

struct MCPToolsResponse: Codable {
    let tools: [MCPTool]
}

struct MCPToolResult: Codable {
    let success: Bool
    let result: AnyCodable?
    let error: String?
}

struct MCPChatResponse: Codable {
    let response: String
    let model: String?
    let tokensUsed: Int?
}

enum MCPError: LocalizedError {
    case notConnected
    case unauthorized
    case invalidResponse
    case serverError(Int)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Not connected to MCP server"
        case .unauthorized: return "Authentication failed"
        case .invalidResponse: return "Invalid server response"
        case .serverError(let code): return "Server error: \(code)"
        }
    }
}