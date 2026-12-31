import Foundation

/// Curated model catalog for JARVIS
struct ModelCatalog {
    static let models: [CatalogModel] = [
        // Qwen 3.5 Abliterated Models (Uncensored)
        CatalogModel(
            id: "qwen3.5-0.5b-abliterated",
            name: "Qwen 3.5 0.5B Abliterated",
            family: "Qwen",
            quantization: "Q4_K_M",
            sizeBytes: 400_000_000,
            repo: "bartowski/Qwen3.5-0.5B-Abliterated-GGUF",
            license: "Apache-2.0",
            notes: "Tiny model for testing. Fast but limited capability.",
            isRecommended: false,
            badge: nil
        ),
        CatalogModel(
            id: "qwen3.5-1.5b-abliterated",
            name: "Qwen 3.5 1.5B Abliterated",
            family: "Qwen",
            quantization: "Q4_K_M",
            sizeBytes: 1_100_000_000,
            repo: "bartowski/Qwen3.5-1.5B-Abliterated-GGUF",
            license: "Apache-2.0",
            notes: "Small but capable. Good for basic tasks.",
            isRecommended: true,
            badge: "RECOMMENDED"
        ),
        CatalogModel(
            id: "qwen3.5-3b-abliterated",
            name: "Qwen 3.5 3B Abliterated",
            family: "Qwen",
            quantization: "Q4_K_M",
            sizeBytes: 2_200_000_000,
            repo: "bartowski/Qwen3.5-3B-Abliterated-GGUF",
            license: "Apache-2.0",
            notes: "Balanced size and capability. Recommended for most users.",
            isRecommended: true,
            badge: "BEST VALUE"
        ),
        CatalogModel(
            id: "qwen3.5-7b-abliterated",
            name: "Qwen 3.5 7B Abliterated",
            family: "Qwen",
            quantization: "Q4_K_M",
            sizeBytes: 4_800_000_000,
            repo: "bartowski/Qwen3.5-7B-Abliterated-GGUF",
            license: "Apache-2.0",
            notes: "High quality. Requires 6GB+ RAM. Best for complex tasks.",
            isRecommended: true,
            badge: "HIGH QUALITY"
        ),
        CatalogModel(
            id: "qwen3.5-14b-abliterated",
            name: "Qwen 3.5 14B Abliterated",
            family: "Qwen",
            quantization: "Q4_K_M",
            sizeBytes: 9_200_000_000,
            repo: "bartowski/Qwen3.5-14B-Abliterated-GGUF",
            license: "Apache-2.0",
            notes: "Maximum quality. Requires 12GB+ RAM. For high-end devices only.",
            isRecommended: false,
            badge: "PREMIUM"
        ),

        // Llama 3.2 Models
        CatalogModel(
            id: "llama3.2-1b-instruct",
            name: "Llama 3.2 1B Instruct",
            family: "Llama",
            quantization: "Q4_K_M",
            sizeBytes: 1_300_000_000,
            repo: "bartowski/Llama-3.2-1B-Instruct-GGUF",
            license: "Llama 3.2 Community",
            notes: "Meta's latest small model. Good instruction following.",
            isRecommended: false,
            badge: nil
        ),
        CatalogModel(
            id: "llama3.2-3b-instruct",
            name: "Llama 3.2 3B Instruct",
            family: "Llama",
            quantization: "Q4_K_M",
            sizeBytes: 2_600_000_000,
            repo: "bartowski/Llama-3.2-3B-Instruct-GGUF",
            license: "Llama 3.2 Community",
            notes: "Stronger than 1B. Good balance.",
            isRecommended: false,
            badge: nil
        ),

        // Phi-3.5 Models
        CatalogModel(
            id: "phi3.5-mini-instruct",
            name: "Phi-3.5 Mini Instruct",
            family: "Phi",
            quantization: "Q4_K_M",
            sizeBytes: 2_200_000_000,
            repo: "bartowski/Phi-3.5-mini-instruct-GGUF",
            license: "MIT",
            notes: "Microsoft's efficient model. Strong reasoning.",
            isRecommended: true,
            badge: "EFFICIENT"
        ),

        // Gemma 2 Models
        CatalogModel(
            id: "gemma2-2b-it",
            name: "Gemma 2 2B IT",
            family: "Gemma",
            quantization: "Q4_K_M",
            sizeBytes: 1_800_000_000,
            repo: "bartowski/gemma-2-2b-it-GGUF",
            license: "Gemma License",
            notes: "Google's open model. Good for chat.",
            isRecommended: false,
            badge: nil
        ),
        CatalogModel(
            id: "gemma2-9b-it",
            name: "Gemma 2 9B IT",
            family: "Gemma",
            quantization: "Q4_K_M",
            sizeBytes: 5_400_000_000,
            repo: "bartowski/gemma-2-9b-it-GGUF",
            license: "Gemma License",
            notes: "Larger Gemma. High quality.",
            isRecommended: false,
            badge: nil
        )
    ]

    static func model(for id: String) -> CatalogModel? {
        models.first { $0.id == id }
    }

    static var families: [String] {
        Array(Set(models.map { $0.family })).sorted()
    }

    static var recommendedModels: [CatalogModel] {
        models.filter { $0.isRecommended }
    }
}

/// Catalog model metadata
struct CatalogModel: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let family: String
    let quantization: String
    let sizeBytes: Int64
    let repo: String
    let license: String
    let notes: String
    let isRecommended: Bool
    let badge: String?

    var formattedSize: String {
        let mb = Double(sizeBytes) / (1024 * 1024)
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024)
        }
        return String(format: "%.0f MB", mb)
    }

    var approxRAMGB: Double {
        Double(sizeBytes) / (1024 * 1024 * 1024) * 1.3 // GGUF overhead
    }

    var downloadURL: String {
        "https://huggingface.co/\(repo)/resolve/main/\(name.replacingOccurrences(of: " ", with: "-"))-\(quantization).gguf"
    }
}