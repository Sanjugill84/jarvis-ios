import Foundation
import Combine

/// MCP (Model Context Protocol) client for connecting to external tool servers.
/// Connects to the JARVIS MCP REST bridge (simple HTTP wrapper around MCP tools).
/// This is a CUSTOM REST client — NOT native MCP JSON-RPC.
///
/// Architecture:
///   iOS App  →  HTTPS/Tailscale →  REST Bridge (Python/FastAPI)  →  jarvis-mcp server
///   (Swift)                 (port 8766)          (kali 100.83.76.48 Tailscale / 172.20.10.4 LAN)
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
        let candidates = [
            "https://jarvis-ec2.taildddc83.ts.net",   // EC2 VM via Tailscale HTTPS funnel (preferred, port 443)
            "https://kali.tail11a785.ts.net",   // Tailscale HTTPS Serve (fallback, port 443)
            "http://172.20.10.4:8766",          // Kali LAN IP (fallback, port 8766) — requires ATS exception + iPhone on same Wi-Fi
            // NOTE: "http://100.83.76.48:8766" removed — cleartext HTTP to Tailscale IP is blocked by ATS when NSAllowsArbitraryLoads=false; use the https://kali.tail11a785.ts.net fallback instead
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
        if let token = token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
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
        request.timeoutInterval = requestTimeout
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        // Send auth token from Keychain if configured
        if let token = MCPKeychain.load(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                if let httpResponse = response as? HTTPURLResponse {
                    return MCPToolResult(toolName: toolName, success: false, output: nil,
                                         error: "MCP tool call failed: HTTP \(httpResponse.statusCode)")
                }
                return MCPToolResult(toolName: toolName, success: false, output: nil,
                                     error: "MCP tool call failed: invalid response")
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

    /// Stored auth token for MCP bridge requests — kept in iOS Keychain via MCPKeychain.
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
