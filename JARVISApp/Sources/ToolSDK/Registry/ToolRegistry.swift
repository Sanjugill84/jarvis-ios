import SwiftUI
import Foundation

/// Tool registry for JARVIS tool management
@MainActor
final class LegacyToolRegistry: ObservableObject {
    static let shared = LegacyToolRegistry()

    @Published var registeredTools: [String: any ToolProtocol] = [:]
    @Published var toolCategories: [ToolCategory] = []

    private init() {
        registerDefaultCategories()
    }

    func register(_ tool: any ToolProtocol) {
        registeredTools[tool.name] = tool
        
        // Update category
        if let index = toolCategories.firstIndex(where: { $0.id == tool.category }) {
            toolCategories[index].tools.append(tool.name)
        }
    }

    func unregister(_ name: String) {
        registeredTools.removeValue(forKey: name)
        
        for index in toolCategories.indices {
            toolCategories[index].tools.removeAll { $0 == name }
        }
    }

    func tool(named name: String) -> (any ToolProtocol)? {
        registeredTools[name]
    }

    func tools(in category: ToolCategory.ID) -> [any ToolProtocol] {
        guard let cat = toolCategories.first(where: { $0.id == category }) else { return [] }
        return cat.tools.compactMap { registeredTools[$0] }
    }

    func executeTool(_ name: String, parameters: [String: Any]) async throws -> LegacyToolResult {
        guard let tool = registeredTools[name] else {
            throw ToolError.toolNotFound(name)
        }
        
        return try await tool.execute(parameters: parameters)
    }

    private func registerDefaultCategories() {
        toolCategories = [
            ToolCategory(id: "research", name: "Research & Intelligence", icon: "magnifyingglass", color: .jarvisCyan),
            ToolCategory(id: "voice", name: "Voice", icon: "waveform", color: .jarvisTeal),
            ToolCategory(id: "model", name: "Model Management", icon: "brain.head.profile", color: .jarvisAmber),
            ToolCategory(id: "memory", name: "Memory", icon: "memorychip", color: .green),
            ToolCategory(id: "mcp", name: "MCP", icon: "network", color: .blue),
            ToolCategory(id: "system", name: "System", icon: "gearshape", color: .orange),
            ToolCategory(id: "settings", name: "Settings", icon: "slider.horizontal.3", color: .purple),
            ToolCategory(id: "diagnostics", name: "Diagnostics", icon: "stethoscope", color: .red)
        ]
    }
}

// MARK: - Tool Types

protocol ToolProtocol {
    var name: String { get }
    var description: String { get }
    var category: ToolCategory.ID { get }
    var parameters: [ToolParameter] { get }
    var requiredPermissions: [String] { get }

    func execute(parameters: [String: Any]) async throws -> LegacyToolResult
}

struct ToolParameter {
    let name: String
    let type: ParameterType
    let description: String
    let required: Bool
    let defaultValue: Any?
}

enum ParameterType: String {
    case string = "string"
    case integer = "integer"
    case number = "number"
    case boolean = "boolean"
    case array = "array"
    case object = "object"
}

struct LegacyToolResult {
    let success: Bool
    let output: Any?
    let error: String?
    let metadata: [String: Any]?
}

struct ToolCategory: Identifiable {
    typealias ID = String
    let id: ID
    let name: String
    let icon: String
    let color: Color
    var tools: [String] = []
}

enum ToolError: LocalizedError {
    case toolNotFound(String)
    case invalidParameters(String)
    case executionFailed(String)
    case permissionDenied(String)

    var errorDescription: String? {
        switch self {
        case .toolNotFound(let name): return "Tool not found: \(name)"
        case .invalidParameters(let msg): return "Invalid parameters: \(msg)"
        case .executionFailed(let msg): return "Execution failed: \(msg)"
        case .permissionDenied(let msg): return "Permission denied: \(msg)"
        }
    }
}