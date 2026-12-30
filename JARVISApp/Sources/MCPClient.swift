import Foundation
import Combine

/// Streamable HTTP MCP client for the JARVIS iPhone app.
/// Connects directly to FastMCP's /mcp endpoint (not the old custom REST bridge).
@MainActor
final class MCPClient: ObservableObject {
    static let shared = MCPClient()

    @Published var isConnected = false
    @Published var availableTools: [MCPTool] = []
    @Published var lastError: String?
    @Published var serverURL: String?

    private var endpointURL: URL?
    private var sessionID: String?
    private var protocolVersion = "2025-03-26"
    private var nextRequestID = 1
    private let requestTimeout: TimeInterval = 30
    private let clientName = "JARVIS iOS"
    private let clientVersion = "2.0.0"

    private init() {}

    /// Connect to an MCP Streamable HTTP endpoint. A host URL is normalized to /mcp.
    func connect(to urlString: String, token: String? = nil) {
        guard let endpoint = Self.normalizedEndpoint(urlString) else {
            lastError = "Invalid MCP server URL"
            isConnected = false
            return
        }

        if let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            guard endpoint.scheme?.lowercased() == "https",
                  let host = endpoint.host,
                  MCPKeychain.store(token, forHost: host) else {
                lastError = "MCP credentials can only be stored for a valid HTTPS endpoint."
                isConnected = false
                return
            }
        }

        Task {
            do {
                try await establishConnection(endpoint: endpoint)
                serverURL = endpoint.absoluteString
                isConnected = true
                lastError = nil
            } catch {
                isConnected = false
                availableTools = []
                lastError = error.localizedDescription
            }
        }
    }

    /// Connect to the user's EC2 FastMCP endpoint through Tailscale Serve.
    func connectToJarvisMCP(token: String? = nil) async {
        guard let endpoint = Self.normalizedEndpoint("https://jarvis-ec2.taildddc83.ts.net/mcp") else {
            lastError = "Invalid JARVIS MCP endpoint"
            isConnected = false
            return
        }

        if let token = token?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            guard let host = endpoint.host,
                  MCPKeychain.store(token, forHost: host) else {
                lastError = "Could not store the JARVIS MCP credential securely."
                isConnected = false
                return
            }
        }

        do {
            try await establishConnection(endpoint: endpoint)
            serverURL = endpoint.absoluteString
            isConnected = true
            lastError = nil
        } catch {
            isConnected = false
            availableTools = []
            lastError = error.localizedDescription
        }
    }

    func disconnect() {
        isConnected = false
        availableTools = []
        serverURL = nil
        endpointURL = nil
        sessionID = nil
        nextRequestID = 1
    }

    // MARK: - MCP handshake

    private func establishConnection(endpoint: URL) async throws {
        endpointURL = endpoint
        sessionID = nil
        nextRequestID = 1
        protocolVersion = "2025-03-26"

        let initializeParams: [String: Any] = [
            "protocolVersion": protocolVersion,
            "capabilities": [String: Any](),
            "clientInfo": [
                "name": clientName,
                "version": clientVersion
            ]
        ]

        let response = try await sendRPC(
            endpoint: endpoint,
            method: "initialize",
            params: initializeParams,
            includeID: true
        )

        if let error = response["error"] as? [String: Any] {
            throw MCPError.serverMessage(error["message"] as? String ?? "MCP initialization failed")
        }

        let result = response["result"] as? [String: Any] ?? [:]
        if let version = result["protocolVersion"] as? String, !version.isEmpty {
            protocolVersion = version
        }

        _ = try await sendRPC(
            endpoint: endpoint,
            method: "notifications/initialized",
            params: nil,
            includeID: false
        )

        try await refreshTools(endpoint: endpoint)
    }

    private func refreshTools(endpoint: URL) async throws {
        let response = try await sendRPC(
            endpoint: endpoint,
            method: "tools/list",
            params: nil,
            includeID: true
        )

        if let error = response["error"] as? [String: Any] {
            throw MCPError.serverMessage(error["message"] as? String ?? "MCP tools/list failed")
        }

        let result = response["result"] as? [String: Any] ?? [:]
        guard let items = result["tools"] as? [[String: Any]] else {
            throw MCPError.toolsListFailed
        }

        availableTools = items.compactMap { item in
            guard let name = item["name"] as? String, !name.isEmpty else { return nil }
            let schema = item["inputSchema"] as? [String: Any] ?? [:]
            return MCPTool(
                id: name,
                name: name,
                description: item["description"] as? String ?? "",
                inputSchema: schema.mapValues { AnyCodable($0) }
            )
        }
    }

    // MARK: - Tool execution

    func callTool(_ toolName: String, arguments: [String: AnyCodable]) async -> MCPToolResult {
        guard let endpoint = endpointURL, isConnected else {
            return MCPToolResult(
                toolName: toolName,
                success: false,
                output: nil,
                error: "Not connected to JARVIS MCP server"
            )
        }

        do {
            let response = try await sendRPC(
                endpoint: endpoint,
                method: "tools/call",
                params: [
                    "name": toolName,
                    "arguments": arguments.mapValues { $0.value }
                ],
                includeID: true
            )

            if let error = response["error"] as? [String: Any] {
                return MCPToolResult(
                    toolName: toolName,
                    success: false,
                    output: nil,
                    error: error["message"] as? String ?? "MCP tool call failed"
                )
            }

            let result = response["result"] as? [String: Any] ?? [:]
            let output = Self.extractText(from: result)
            let isError = result["isError"] as? Bool ?? false
            return MCPToolResult(
                toolName: toolName,
                success: !isError,
                output: output,
                error: isError ? (output ?? "MCP tool returned an error") : nil
            )
        } catch {
            return MCPToolResult(
                toolName: toolName,
                success: false,
                output: nil,
                error: error.localizedDescription
            )
        }
    }

    // MARK: - Streamable HTTP transport

    private func sendRPC(
        endpoint: URL,
        method: String,
        params: [String: Any]?,
        includeID: Bool
    ) async throws -> [String: Any] {
        var message: [String: Any] = [
            "jsonrpc": "2.0",
            "method": method
        ]

        let requestID: Int?
        if includeID {
            requestID = nextRequestID
            message["id"] = nextRequestID
            nextRequestID += 1
        } else {
            requestID = nil
        }
        if let params {
            message["params"] = params
        }

        let body: Data
        do {
            body = try JSONSerialization.data(withJSONObject: message, options: [.sortedKeys])
        } catch {
            throw MCPError.encodingFailed
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")

        if method != "initialize" {
            request.setValue(protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
            if let sessionID, !sessionID.isEmpty {
                request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")
            }
        }

        // Never send credentials over cleartext HTTP or to another host's endpoint.
        if endpoint.scheme?.lowercased() == "https",
           let host = endpoint.host,
           let token = MCPKeychain.load(forHost: host),
           !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw MCPError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw MCPError.invalidResponse
        }

        if let receivedSession = http.value(forHTTPHeaderField: "Mcp-Session-Id"),
           !receivedSession.isEmpty {
            sessionID = receivedSession
        }

        // Streamable HTTP servers normally acknowledge notifications with 202.
        if !includeID && http.statusCode == 202 {
            return [:]
        }

        guard (200...299).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw MCPError.httpError(http.statusCode, bodyText.isEmpty ? nil : bodyText)
        }

        guard !data.isEmpty else {
            return [:]
        }

        let contentType = http.value(forHTTPHeaderField: "Content-Type") ?? "application/json"
        let decoded = try Self.decodeRPCResponse(data: data, contentType: contentType)
        if let requestID,
           decoded["error"] == nil,
           (decoded["id"] as? Int) != requestID {
            throw MCPError.responseIDMismatch(expected: requestID, received: decoded["id"] as? Int)
        }
        return decoded
    }

    // MARK: - Helpers

    private static func normalizedEndpoint(_ value: String) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              components.host != nil,
              components.user == nil,
              components.password == nil else {
            return nil
        }

        if components.path.isEmpty || components.path == "/" {
            components.path = "/mcp"
        }
        return components.url
    }

    private static func decodeRPCResponse(data: Data, contentType: String) throws -> [String: Any] {
        if contentType.lowercased().contains("text/event-stream"),
           let stream = String(data: data, encoding: .utf8) {
            // SSE accepts LF, CRLF and CR line endings. Normalize before
            // splitting events so a standards-compliant CRLF stream is parsed.
            let normalizedStream = stream
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            for event in normalizedStream.components(separatedBy: "\n\n").reversed() {
                let lines = event
                    .split(whereSeparator: \.isNewline)
                    .map(String.init)
                    .filter { $0.hasPrefix("data:") }
                guard !lines.isEmpty else { continue }

                let payload = lines
                    .map { String($0.dropFirst(5)).trimmingCharacters(in: .whitespaces) }
                    .joined(separator: "\n")

                guard let payloadData = payload.data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
                      object["jsonrpc"] != nil else {
                    continue
                }
                return object
            }
            throw MCPError.emptyStreamResponse
        }

        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MCPError.invalidResponse
        }
        return object
    }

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
}

enum MCPError: Error, LocalizedError {
    case toolsListFailed
    case invalidResponse
    case emptyStreamResponse
    case responseIDMismatch(expected: Int, received: Int?)
    case encodingFailed
    case httpError(Int, String?)
    case serverMessage(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .toolsListFailed:
            return "MCP server returned no valid tools list"
        case .invalidResponse:
            return "MCP server returned an invalid response"
        case .emptyStreamResponse:
            return "MCP server returned an empty event stream"
        case .responseIDMismatch(let expected, let received):
            return "MCP response ID mismatch (expected \(expected), received \(received.map(String.init) ?? "missing"))."
        case .encodingFailed:
            return "Could not encode the MCP request"
        case .httpError(let status, let body):
            if let body, !body.isEmpty {
                return "MCP HTTP \(status): \(body)"
            }
            return "MCP HTTP error \(status)"
        case .serverMessage(let message):
            return "MCP server: \(message)"
        case .transport(let message):
            return "MCP connection failed: \(message)"
        }
    }
}
