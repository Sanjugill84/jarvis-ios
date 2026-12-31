import Foundation

/// Core model types for JARVIS
struct Models {

    /// Model capability flags
    struct Capabilities: OptionSet, Codable {
        let rawValue: Int
        
        static let chat = Capabilities(rawValue: 1 << 0)
        static let completion = Capabilities(rawValue: 1 << 1)
        static let toolUse = Capabilities(rawValue: 1 << 2)
        static let vision = Capabilities(rawValue: 1 << 3)
        static let embedding = Capabilities(rawValue: 1 << 4)
        static let reasoning = Capabilities(rawValue: 1 << 5)
        static let coding = Capabilities(rawValue: 1 << 6)
        static let multimodal = Capabilities(rawValue: 1 << 7)
    }

    /// Model quantization types
    enum Quantization: String, Codable, CaseIterable {
        case q2K = "Q2_K"
        case q3KM = "Q3_K_M"
        case q4KM = "Q4_K_M"
        case q5KM = "Q5_K_M"
        case q6K = "Q6_K"
        case q8_0 = "Q8_0"
        case iq1S = "IQ1_S"
        case iq2XS = "IQ2_XS"
        case iq3XS = "IQ3_XS"
        case iq4XS = "IQ4_XS"
        
        var description: String {
            switch self {
            case .q2K: return "Smallest, lowest quality"
            case .q3KM: return "Small, low quality"
            case .q4KM: return "Balanced (recommended)"
            case .q5KM: return "Higher quality"
            case .q6K: return "High quality"
            case .q8_0: return "Maximum quality, large"
            case .iq1S: return "Experimental, very small"
            case .iq2XS: return "Experimental, small"
            case .iq3XS: return "Experimental, medium-small"
            case .iq4XS: return "Efficient, good quality"
            }
        }
        
        var approxBitsPerWeight: Double {
            switch self {
            case .q2K: return 2.0
            case .q3KM: return 3.0
            case .q4KM: return 4.0
            case .q5KM: return 5.0
            case .q6K: return 6.0
            case .q8_0: return 8.0
            case .iq1S: return 1.5
            case .iq2XS: return 2.5
            case .iq3XS: return 3.5
            case .iq4XS: return 4.5
            }
        }
    }

    /// Model architecture families
    enum Architecture: String, Codable, CaseIterable {
        case llama = "Llama"
        case qwen = "Qwen"
        case phi = "Phi"
        case gemma = "Gemma"
        case mistral = "Mistral"
        case mixtral = "Mixtral"
        case deepseek = "DeepSeek"
        case yi = "Yi"
        case unknown = "Unknown"
    }

    /// Model size categories
    enum SizeCategory: String, Codable, CaseIterable {
        case tiny = "Tiny (<1B)"
        case small = "Small (1-3B)"
        case medium = "Medium (3-7B)"
        case large = "Large (7-14B)"
        case xlarge = "XLarge (14B+)"
        
        static func fromParameterCount(_ params: UInt64) -> SizeCategory {
            switch params {
            case ..<1_000_000_000: return .tiny
            case 1_000_000_000..<3_000_000_000: return .small
            case 3_000_000_000..<7_000_000_000: return .medium
            case 7_000_000_000..<14_000_000_000: return .large
            default: return .xlarge
            }
        }
    }

    /// Model source
    enum Source: String, Codable {
        case local = "Local"
        case remote = "Remote"
        case huggingFace = "Hugging Face"
        case custom = "Custom"
    }

    /// Model format
    enum Format: String, Codable, CaseIterable {
        case gguf = "GGUF"
        case mlx = "MLX"
        case coreml = "CoreML"
        case pytorch = "PyTorch"
        case safetensors = "SafeTensors"
        case onnx = "ONNX"
    }
}

// MARK: - Model Specification

struct ModelSpec: Codable, Hashable {
    let id: String
    let name: String
    let architecture: Models.Architecture
    let parameterCount: UInt64
    let quantization: Models.Quantization
    let format: Models.Format
    let contextLength: Int
    let capabilities: Models.Capabilities
    let source: Models.Source
    let license: String
    let repo: String?
    let sha256: String?
    let tags: [String]
    
    var sizeCategory: Models.SizeCategory {
        Models.SizeCategory.fromParameterCount(parameterCount)
    }
    
    var estimatedSizeGB: Double {
        let bitsPerWeight = quantization.approxBitsPerWeight
        let bytes = Double(parameterCount) * bitsPerWeight / 8.0
        return bytes / (1024 * 1024 * 1024)
    }
    
    var estimatedRAMGB: Double {
        estimatedSizeGB * 1.3 // Context + KV cache overhead
    }
}

// MARK: - Model Comparison

struct ModelComparison {
    let models: [ModelSpec]
    
    var bestForSpeed: ModelSpec? {
        models.min { $0.estimatedSizeGB < $1.estimatedSizeGB }
    }
    
    var bestForQuality: ModelSpec? {
        models.max { $0.quantization.approxBitsPerWeight < $1.quantization.approxBitsPerWeight }
    }
    
    var bestBalanced: ModelSpec? {
        models.min { lhs, rhs in
            let lhsScore = lhs.estimatedSizeGB * (10 - lhs.quantization.approxBitsPerWeight)
            let rhsScore = rhs.estimatedSizeGB * (10 - rhs.quantization.approxBitsPerWeight)
            return lhsScore < rhsScore
        }
    }
    
    func comparisonTable() -> [(String, [String])] {
        var rows: [(String, [String])] = []
        
        rows.append(("Name", models.map { $0.name }))
        rows.append(("Architecture", models.map { $0.architecture.rawValue }))
        rows.append(("Parameters", models.map { formatParams($0.parameterCount) }))
        rows.append(("Quantization", models.map { $0.quantization.rawValue }))
        rows.append(("Context", models.map { "\($0.contextLength)" }))
        rows.append(("Est. Size", models.map { String(format: "%.2f GB", $0.estimatedSizeGB) }))
        rows.append(("Est. RAM", models.map { String(format: "%.2f GB", $0.estimatedRAMGB) }))
        rows.append(("Capabilities", models.map { formatCapabilities($0.capabilities) }))
        rows.append(("Source", models.map { $0.source.rawValue }))
        
        return rows
    }
    
    private func formatParams(_ params: UInt64) -> String {
        if params >= 1_000_000_000 {
            return String(format: "%.2fB", Double(params) / 1_000_000_000)
        }
        return "\(params)"
    }
    
    private func formatCapabilities(_ caps: Models.Capabilities) -> String {
        var result: [String] = []
        if caps.contains(.chat) { result.append("Chat") }
        if caps.contains(.completion) { result.append("Completion") }
        if caps.contains(.toolUse) { result.append("Tools") }
        if caps.contains(.vision) { result.append("Vision") }
        if caps.contains(.embedding) { result.append("Embeddings") }
        if caps.contains(.reasoning) { result.append("Reasoning") }
        if caps.contains(.coding) { result.append("Coding") }
        if caps.contains(.multimodal) { result.append("Multimodal") }
        return result.joined(separator: ", ")
    }
}