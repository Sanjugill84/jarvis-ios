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

/// Curated uncensored (abliterated) Qwen 3.5 models hosted on Hugging Face.
/// Sizes and SHA-256 values were verified from the Hugging Face API on 2026-12-31.
enum ModelCatalog {
    static let models: [CatalogModel] = [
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
            badge: "Fastest",
            notes: "Smallest download. Best for quick answers, tight storage, or low-RAM devices.",
            isRecommended: false,
            supportsTools: true,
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
            badge: "Recommended",
            notes: "Best balance of quality, speed, and memory for iPhone 17. Start here.",
            isRecommended: true,
            supportsTools: true,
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
            approxRAMGB: 2.2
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
            badge: "Largest",
            notes: "Highest quality. Needs about 3.5–4 GB free RAM and a 2.45 GB download; expect slower tokens/sec than 2B.",
            isRecommended: false,
            supportsTools: true,
            approxRAMGB: 3.8
        )
    ]

    static func model(matchingFileName fileName: String) -> CatalogModel? {
        let target = fileName.lowercased()
        return models.first { $0.fileName.lowercased() == target }
    }

    static func model(id: String) -> CatalogModel? {
        models.first { $0.id == id }
    }
}
