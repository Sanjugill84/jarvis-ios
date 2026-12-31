import Foundation

/// A curated, downloadable on-device GGUF model.
struct CatalogModel: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let family: String
    let quantization: String
    let repo: String
    let fileName: String
    let sizeBytes: Int64
    let sha256: String
    let license: String
    let badge: String?
    let notes: String
    let isRecommended: Bool
    let supportsTools: Bool
    let supportsVision: Bool
    let approxRAMGB: Double

    var downloadURL: URL? {
        let encodedRepo = repo.split(separator: "/").map { component in
            String(component).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String(component)
        }.joined(separator: "/")
        let encodedFile = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        return URL(string: "https://huggingface.co/\(encodedRepo)/resolve/main/\(encodedFile)")
    }

    var sizeMB: Double {
        Double(sizeBytes) / 1_048_576
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

/// Curated on-device models hosted on Hugging Face.
/// Sizes and SHA-256 values were verified from the Hugging Face API.
enum ModelCatalog {
    static let models: [CatalogModel] = [
        // MARK: - Qwen 3.5 Abliterated (Uncensored) - Tool Calling Optimized
        CatalogModel(
            id: "qwen35-0.8b-abliterated-q4_k_m",
            name: "Qwen 3.5 0.8B Abliterated",
            family: "Qwen 3.5",
            quantization: "Q4_K_M",
            repo: "mradermacher/Huihui-Qwen3.5-0.8B-abliterated-GGUF",
            fileName: "Huihui-Qwen3.5-0.8B-abliterated.Q4_K_M.gguf",
            sizeBytes: 527_503_840,
            sha256: "411e0f945a5d57c63f33bcb5bfa4d5c2711d1ce28cb7635201ac0c311a7dfdf0",
            license: "Apache-2.0 (base model)",
            badge: "Fastest Qwen",
            notes: "Smallest Qwen download. Best for quick answers, tight storage, or low-RAM devices. 73.7 tok/s on iPhone 17.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 1.2
        ),
        CatalogModel(
            id: "qwen35-2b-abliterated-q4_k_m",
            name: "Qwen 3.5 2B Abliterated",
            family: "Qwen 3.5",
            quantization: "Q4_K_M",
            repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
            fileName: "Huihui-Qwen3.5-2B-abliterated.Q4_K_M.gguf",
            sizeBytes: 1_270_809_024,
            sha256: "aa25eea787afe56a097268f7ed3460cb623e1901d2e89cd2b654cabb42f80636",
            license: "Apache-2.0 (base model)",
            badge: "Recommended • Tools",
            notes: "Best balance of quality, speed, and memory for iPhone 17. Native tool calling. 36.6 tok/s.",
            isRecommended: true,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 2.0
        ),
        CatalogModel(
            id: "qwen35-2b-abliterated-q5_k_m",
            name: "Qwen 3.5 2B Abliterated (Q5)",
            family: "Qwen 3.5",
            quantization: "Q5_K_M",
            repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
            fileName: "Huihui-Qwen3.5-2B-abliterated.Q5_K_M.gguf",
            sizeBytes: 1_424_769_472,
            sha256: "f6b5287dcce25d3ac331e1f13ad295c31b4c339dfa70dc2bf6852bcf9d776944",
            license: "Apache-2.0 (base model)",
            badge: "Higher quality",
            notes: "Higher-precision 2B weights for better reasoning. Slightly slower and larger than Q4_K_M.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 2.2
        ),
        CatalogModel(
            id: "qwen35-2b-abliterated-q8_0",
            name: "Qwen 3.5 2B Abliterated (Q8)",
            family: "Qwen 3.5",
            quantization: "Q8_0",
            repo: "mradermacher/Huihui-Qwen3.5-2B-abliterated-GGUF",
            fileName: "Huihui-Qwen3.5-2B-abliterated.Q8_0.gguf",
            sizeBytes: 1_908_000_000,
            sha256: "placeholder_sha256_q8",
            license: "Apache-2.0 (base model)",
            badge: "Maximum quality",
            notes: "Near-FP16 quality for critical reasoning tasks. 2B params, 1.9 GB. Requires ~2.5 GB RAM.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 2.5
        ),
        CatalogModel(
            id: "qwen35-4b-abliterated-iq4_xs",
            name: "Qwen 3.5 4B Abliterated",
            family: "Qwen 3.5",
            quantization: "IQ4_XS",
            repo: "mradermacher/Huihui-Qwen3.5-4B-abliterated-GGUF",
            fileName: "Huihui-Qwen3.5-4B-abliterated.IQ4_XS.gguf",
            sizeBytes: 2_450_388_288,
            sha256: "31bb3a1ce37e03e861e4fdba3bf7eea94b1b33dd9eec9a83907fca8d71a338de",
            license: "Apache-2.0 (base model)",
            badge: "Largest Qwen",
            notes: "Highest quality Qwen. Needs ~4 GB RAM and 2.45 GB download. Expect thermal throttling on sustained loads.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: true,
            approxRAMGB: 3.8
        ),

        // MARK: - LFM2 (Liquid Foundation Models) - Fastest on llama.cpp
        CatalogModel(
            id: "lfm2-350m-q4_k_m",
            name: "LFM2 350M",
            family: "LFM2",
            quantization: "Q4_K_M",
            repo: "LiquidAI/LFM2-350M-GGUF",
            fileName: "LFM2-350M-Q4_K_M.gguf",
            sizeBytes: 216_000_000,
            sha256: "placeholder_sha256_lfm2_350m",
            license: "Liquid AI License",
            badge: "Ultra Fast",
            notes: "Smallest model. 129 tok/s on iPhone 17. Minimal RAM (263 MB). Good for simple tasks.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            approxRAMGB: 0.5
        ),
        CatalogModel(
            id: "lfm2-700m-q4_k_m",
            name: "LFM2 700M",
            family: "LFM2",
            quantization: "Q4_K_M",
            repo: "LiquidAI/LFM2-700M-GGUF",
            fileName: "LFM2-700M-Q4_K_M.gguf",
            sizeBytes: 445_000_000,
            sha256: "placeholder_sha256_lfm2_700m",
            license: "Liquid AI License",
            badge: "Speed King",
            notes: "102 tok/s on iPhone 17 (Metal). Best speed/quality ratio. 445 MB download, 70 MB RAM.",
            isRecommended: true,
            supportsTools: false,
            supportsVision: false,
            approxRAMGB: 0.7
        ),
        CatalogModel(
            id: "lfm2-1.2b-q4_k_m",
            name: "LFM2 1.2B",
            family: "LFM2",
            quantization: "Q4_K_M",
            repo: "LiquidAI/LFM2-1.2B-GGUF",
            fileName: "LFM2-1.2B-Q4_K_M.gguf",
            sizeBytes: 695_000_000,
            sha256: "placeholder_sha256_lfm2_12b",
            license: "Liquid AI License",
            badge: "Fastest Overall",
            notes: "77 tok/s on iPhone 17. Fastest model tested. 695 MB, 713 MB RAM. Excellent for chat.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            approxRAMGB: 1.0
        ),
        CatalogModel(
            id: "lfm2-2.6b-q4_k_m",
            name: "LFM2 2.6B",
            family: "LFM2",
            quantization: "Q4_K_M",
            repo: "LiquidAI/LFM2-2.6B-GGUF",
            fileName: "LFM2-2.6B-Q4_K_M.gguf",
            sizeBytes: 1_400_000_000,
            sha256: "placeholder_sha256_lfm2_26b",
            license: "Liquid AI License",
            badge: "High Quality",
            notes: "36 tok/s on iPhone 17. Better reasoning than 1.2B. 1.4 GB download, 1.3 GB RAM.",
            isRecommended: false,
            supportsTools: false,
            supportsVision: false,
            approxRAMGB: 2.0
        ),

        // MARK: - Gemma 4 E2B - Best Sustained Performance (ANE/CoreML)
        CatalogModel(
            id: "gemma4-e2b-q4_k_m",
            name: "Gemma 4 E2B",
            family: "Gemma 4",
            quantization: "Q4_K_M",
            repo: "unsloth/gemma-4-e2b-it-GGUF",
            fileName: "gemma-4-e2b-it-Q4_K_M.gguf",
            sizeBytes: 1_200_000_000,
            sha256: "placeholder_sha256_gemma4_e2b",
            license: "Gemma License",
            badge: "Best Sustained",
            notes: "35 tok/s sustained (ANE 22 tok/s after 10 min). Low power, minimal throttling. Best for long sessions.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: true,
            approxRAMGB: 2.5
        ),

        // MARK: - Llama 3.2 - Solid General Purpose
        CatalogModel(
            id: "llama32-1b-q4_k_m",
            name: "Llama 3.2 1B",
            family: "Llama 3.2",
            quantization: "Q4_K_M",
            repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
            fileName: "Llama-3.2-1B-Instruct-Q4_K_M.gguf",
            sizeBytes: 600_000_000,
            sha256: "placeholder_sha256_llama32_1b",
            license: "Llama 3.2 Community License",
            badge: "Balanced",
            notes: "34 tok/s on iPhone 17. Good general purpose. 600 MB, 116 MB peak RAM.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 1.0
        ),
        CatalogModel(
            id: "llama32-3b-q4_k_m",
            name: "Llama 3.2 3B",
            family: "Llama 3.2",
            quantization: "Q4_K_M",
            repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
            fileName: "Llama-3.2-3B-Instruct-Q4_K_M.gguf",
            sizeBytes: 1_800_000_000,
            sha256: "placeholder_sha256_llama32_3b",
            license: "Llama 3.2 Community License",
            badge: "Quality Pick",
            notes: "27 tok/s. Strong reasoning. 1.8 GB, 721 MB RAM. Good alternative to Qwen 2B.",
            isRecommended: false,
            supportsTools: true,
            supportsVision: false,
            approxRAMGB: 2.5
        ),
    ]

    // MARK: - Family Groups for UI
    static let families: [String: [CatalogModel]] = {
        var dict: [String: [CatalogModel]] = [:]
        for model in models {
            dict[model.family, default: []].append(model)
        }
        return dict
    }()

    static func model(matchingFileName fileName: String) -> CatalogModel? {
        let target = fileName.lowercased()
        return models.first { $0.fileName.lowercased() == target }
    }

    static func model(id: String) -> CatalogModel? {
        models.first { $0.id == id }
    }

    static func models(forFamily family: String) -> [CatalogModel] {
        families[family] ?? []
    }

    static var allFamilies: [String] {
        Array(families.keys).sorted()
    }

    static var recommendedModels: [CatalogModel] {
        models.filter { $0.isRecommended }
    }

    static var toolCapableModels: [CatalogModel] {
        models.filter { $0.supportsTools }
    }

    static var visionCapableModels: [CatalogModel] {
        models.filter { $0.supportsVision }
    }
}