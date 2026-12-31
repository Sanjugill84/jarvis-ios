import Foundation
import Combine

/// MCP (Model Context Protocol) client for connecting to external tool servers.
/// Connects to the JARVIS MCP REST bridge (simple HTTP wrapper around MCP tools).
/// This is a CUSTOM REST client — NOT native MCP JSON-RPC.
///
/// Architecture:
///   iOS App  →  HTTPS/Tailscale →  REST Bridge (127.0.0.1:8766)  →  jarvis-mcp server (127.0.0.1:8765)
///   (Swift)     jarvis-ec2.taildddc83.ts.net:8444 (tailnet-only Tailscale Serve)
///
/// Endpoint: https://jarvis-ec2.taildddc83.ts.net:8444
///   GET  /mcp/tools  — list tools
///   POST /mcp/call   — call tool, body {"name": "...", "arguments": {...}}
@MainActor
final class MCPClient: ObservableObject {
    static let shared = MCPClient()

    @Published var isConnected = false
    @Published var availableTools: [MCPTool] = []
    @Published var lastError: String?
    @Published var serverURL: String?

    private var cancellables = Set<AnyCancellable>()

    /// Default timeout for network requests (30 seconds)
    private let requestTimeout: TimeInterval = 30.0

    private init() {}

    /// Connect to an MCP REST bridge server.
    /// Tries each candidate URL in order until one succeeds.
    func connect(to urlString: String, token: String? = nil) {
        guard URL(string: urlString) != nil else {
            lastError = "Invalid MCP server URL"
            return
        }

        // Persist a user-supplied token so subsequent tool calls authenticate.
        if let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            _ = MCPKeychain.store(token)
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

    /// Try connecting to each candidate URL in sequence until one succeeds.
    func connectToJarvisMCP(token: String? = nil) async {
        if let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            _ = MCPKeychain.store(token)
        }
        let candidates = [
            "https://jarvis-ec2.taildddc83.ts.net:8444",   // Tailnet-only Tailscale Serve → REST bridge 8766
        ]

        var lastErr: Error?

        for candidate in candidates {
            do {
                try await fetchToolsWithTimeout(baseURL: candidate, token: token, timeout: requestTimeout)
                await MainActor.run {
                    self.serverURL = candidate
                    self.isConnected = true
                    self.lastError = nil
                }
                return // Success — stop trying
            } catch {
                lastErr = error
                continue // Try next candidate
            }
        }

        // All candidates failed
        await MainActor.run {
            self.isConnected = false
            self.lastError = lastErr?.localizedDescription ?? "No MCP server reachable"
        }
    }

    func disconnect() {
        isConnected = false
        availableTools = []
        serverURL = nil
    }

    /// Fetch the list of available tools from the MCP server.
    private func fetchTools(baseURL: String, token: String?) async throws {
        let trimmed = baseURL.trimmingCharacters(in: .whitespaces)
        guard let url = URL(string: trimmed + "/mcp/tools") else {
            throw MCPError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = requestTimeout
        let resolvedToken = (token?.isEmpty == false) ? token : MCPKeychain.load()
        if let resolvedToken = resolvedToken, !resolvedToken.isEmpty {
            request.setValue("Bearer \(resolvedToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            if let httpResponse = response as? HTTPURLResponse {
                throw MCPError.httpError(httpResponse.statusCode)
            }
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
                let inputSchema = MCPToolExecutionPolicy.decodeInputSchema(toolDict["inputSchema"])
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

    /// Fetch tools with an explicit timeout using Task.sleep.
    private func fetchToolsWithTimeout(baseURL: String, token: String?, timeout: TimeInterval) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                try await self.fetchTools(baseURL: baseURL, token: token)
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw MCPError.requestTimeout
            }
            try await group.next()
            group.cancelAll()
        }
    }

    /// Call an MCP tool via the REST bridge.
    /// REST bridge contract (jarvis-rest-api /mcp/call):
    ///   request  {"name": "<tool>", "arguments": {...}}
    ///   response {"ok": true, "result": {"content": [...], "isError": false}}
    func callTool(_ toolName: String, arguments: [String: AnyCodable]) async -> MCPToolResult {
        guard let serverURL = serverURL,
              let url = URL(string: serverURL.trimmingCharacters(in: .whitespaces) + "/mcp/call") else {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: "Not connected to MCP server")
        }

        let payload = MCPCallRequest(name: toolName, arguments: arguments)
        guard let body = try? JSONEncoder().encode(payload) else {
            return MCPToolResult(toolName: toolName, success: false, output: nil,
                                 error: "Failed to encode MCP arguments as JSON")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = requestTimeout
        request.httpBody = body

        // Send auth token from Keychain if configured
        if let token = MCPKeychain.load(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                if let httpResponse = response as? HTTPURLResponse {
                    let detail: String
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let message = json["error"] as? String {
                        detail = ": \(message)"
                    } else {
                        detail = ""
                    }
                    return MCPToolResult(toolName: toolName, success: false, output: nil,
                                         error: "MCP tool call failed: HTTP \(httpResponse.statusCode)\(detail)")
                }
                return MCPToolResult(toolName: toolName, success: false, output: nil,
                                     error: "MCP tool call failed: invalid response")
            }

            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]

            // Legacy response shape: {"success": ..., "output": ..., "error": ...}
            if let legacySuccess = json["success"] as? Bool {
                return MCPToolResult(
                    toolName: toolName,
                    success: legacySuccess,
                    output: json["output"] as? String,
                    error: json["error"] as? String
                )
            }

            // Current REST bridge shape: {"ok": true, "result": {...}}
            guard (json["ok"] as? Bool) == true else {
                return MCPToolResult(
                    toolName: toolName,
                    success: false,
                    output: nil,
                    error: json["error"] as? String ?? "MCP tool call failed"
                )
            }

            let result = json["result"] as? [String: Any] ?? [:]
            let text = Self.extractText(from: result)
            let isError = result["isError"] as? Bool ?? false
            return MCPToolResult(
                toolName: toolName,
                success: !isError,
                output: text,
                error: isError ? (text ?? "MCP tool returned an error") : nil
            )
        } catch {
            return MCPToolResult(toolName: toolName, success: false, output: nil, error: error.localizedDescription)
        }
    }

    /// Extract human-readable text from an MCP tools/call result object.
    private static func extractText(from result: [String: Any]) -> String? {
        if let content = result["content"] as? [[String: Any]] {
            let texts = content.compactMap { item -> String? in
                guard (item["type"] as? String ?? "text") == "text" else { return nil }
                return item["text"] as? String
            }
            if !texts.isEmpty {
                return texts.joined(separator: "\n")
            }
        }
        if let structured = result["structuredContent"],
           JSONSerialization.isValidJSONObject(structured),
           let data = try? JSONSerialization.data(withJSONObject: structured, options: [.prettyPrinted, .sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return nil
    }

    /// Stored auth token for MCP bridge requests — kept in iOS Keychain via MCPKeychain.
}

/// Request body for the JARVIS REST bridge `/mcp/call` endpoint.
private struct MCPCallRequest: Encodable {
    let name: String
    let arguments: [String: AnyCodable]
}

/// Error codes specific to HTTP/status handling.
extension MCPClient {
    enum HTTPError: Error, LocalizedError {
        case unauthorized
        case notFound
        case serverError(Int)
        case unknown(Int)

        var errorDescription: String? {
            switch self {
            case .unauthorized: return "Authentication required (401)"
            case .notFound: return "Endpoint not found (404)"
            case .serverError(let code): return "Server error (\(code))"
            case .unknown(let code): return "Unexpected HTTP status (\(code))"
            }
        }
    }
}

enum MCPError: Error, LocalizedError {
    case invalidURL
    case toolsListFailed
    case notConnected
    case requestTimeout
    case httpError(Int)
    case authenticationRequired

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid MCP server URL"
        case .toolsListFailed: return "Failed to list MCP tools"
        case .notConnected: return "Not connected to MCP server"
        case .requestTimeout: return "Request timed out"
        case .httpError(let code): return "HTTP error \(code)"
        case .authenticationRequired: return "Authentication required"
        }
    }
}
