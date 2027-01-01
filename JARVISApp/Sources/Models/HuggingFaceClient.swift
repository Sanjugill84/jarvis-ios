import Foundation
import CryptoKit
import Security

// MARK: - Hugging Face Models

/// Represents a Hugging Face model repository.
public struct HFModel: Identifiable, Sendable, Codable, Hashable {
    public let id: String
    public let modelId: String
    public let author: String
    public let name: String
    public let description: String?
    public let tags: [String]
    public let likes: Int
    public let downloads: Int
    public let lastModified: Date
    public let privateRepo: Bool
    public let gated: Bool
    public let library: String?
    public let pipelineTag: String?
    public let siblings: [HFSibling]
    public let cardData: HFCardData?

    public var repoURL: URL {
        URL(string: "https://huggingface.co/\(modelId)")!
    }

    public var isGGUF: Bool {
        siblings.contains { $0.rfilename.lowercased().hasSuffix(".gguf") }
    }

    public var ggufFiles: [HFSibling] {
        siblings.filter { $0.rfilename.lowercased().hasSuffix(".gguf") }
    }
}

/// A file sibling in a Hugging Face repository.
public struct HFSibling: Sendable, Codable, Hashable {
    public let rfilename: String
    public let size: Int64?
    public let lfs: LFSInfo?
    public let blobId: String?

    public var sha256: String? {
        blobId
    }

    public struct LFSInfo: Sendable, Codable, Hashable {
        public let sha256: String?
        public let size: Int64?
    }
}

/// Model card metadata.
public struct HFCardData: Sendable, Codable, Hashable {
    public let license: String?
    public let language: [String]?
    public let tags: [String]?
    public let datasets: [String]?
    public let metrics: [String]?
    public let modelIndex: [HFModelIndex]?
}

/// Model index entry for benchmarks.
public struct HFModelIndex: Sendable, Codable, Hashable {
    public let name: String
    public let results: [HFBenchmarkResult]
}

/// Benchmark result from model card.
public struct HFBenchmarkResult: Sendable, Codable, Hashable {
    public let task: String
    public let dataset: String
    public let metric: String
    public let value: Double
}

/// Search response from HF API.
public struct HFSearchResponse: Sendable, Codable {
    public let models: [HFModel]
    public let total: Int
    public let page: Int
    public let perPage: Int
}

/// Repository tree response.
public struct HFRepoTree: Sendable, Codable {
    public let tree: [HFTreeItem]
}

/// Tree item in repository.
public struct HFTreeItem: Sendable, Codable, Hashable {
    public let path: String
    public let type: String // "file" or "directory"
    public let size: Int64?
    public let oid: String? // SHA for files
}

/// Repository info.
public struct HFRepoInfo: Sendable, Codable {
    public let id: String
    public let author: String
    public let name: String
    public let description: String?
    public let tags: [String]
    public let likes: Int
    public let downloads: Int
    public let lastModified: Date
    public let privateRepo: Bool
    public let gated: Bool
    public let siblings: [HFSibling]
    public let cardData: HFCardData?
}

// MARK: - Errors

public enum HFError: Error, LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case httpError(Int, String)
    case rateLimited(retryAfter: TimeInterval?)
    case authenticationRequired
    case tokenExpired
    case gatedModel(String)
    case notFound(String)
    case networkError(Error)
    case decodingError(Error)
    case invalidToken
    case repositoryNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid Hugging Face API URL"
        case .invalidResponse:
            return "Invalid response from Hugging Face API"
        case .httpError(let code, let message):
            return "HTTP \(code): \(message)"
        case .rateLimited(let retryAfter):
            if let retry = retryAfter {
                return "Rate limited. Retry after \(Int(retry)) seconds"
            }
            return "Rate limited by Hugging Face API"
        case .authenticationRequired:
            return "Authentication required. Please add your HF token in Settings."
        case .tokenExpired:
            return "HF token expired. Please re-authenticate."
        case .gatedModel(let modelId):
            return "Model '\(modelId)' is gated. Accept terms on Hugging Face first."
        case .notFound(let resource):
            return "Not found: \(resource)"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .decodingError(let error):
            return "Failed to decode response: \(error.localizedDescription)"
        case .invalidToken:
            return "Invalid HF token. Please check your token in Settings."
        case .repositoryNotFound(let repo):
            return "Repository not found: \(repo)"
        }
    }
}

// MARK: - Rate Limiter

actor RateLimiter {
    private var requests: [(Date, String)] = [] // (timestamp, endpoint)
    private let maxRequestsPerMinute: Int
    private let maxRequestsPerHour: Int

    init(maxRequestsPerMinute: Int = 60, maxRequestsPerHour: Int = 1000) {
        self.maxRequestsPerMinute = maxRequestsPerMinute
        self.maxRequestsPerHour = maxRequestsPerHour
    }

    func waitIfNeeded(for endpoint: String = "default") async {
        let now = Date()
        let minuteAgo = now.addingTimeInterval(-60)
        let hourAgo = now.addingTimeInterval(-3600)

        // Clean old entries
        requests.removeAll { $0.0 < hourAgo }

        let recentMinute = requests.filter { $0.0 > minuteAgo && $0.1 == endpoint }.count
        let recentHour = requests.filter { $0.1 == endpoint }.count

        if recentMinute >= maxRequestsPerMinute {
            // Wait until oldest minute request expires
            if let oldest = requests.filter({ $0.1 == endpoint }).min(by: { $0.0 < $1.0 }) {
                let waitTime = oldest.0.addingTimeInterval(60).timeIntervalSinceNow
                if waitTime > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(waitTime * 1_000_000_000))
                }
            }
        } else if recentHour >= maxRequestsPerHour {
            if let oldest = requests.filter({ $0.1 == endpoint }).min(by: { $0.0 < $1.0 }) {
                let waitTime = oldest.0.addingTimeInterval(3600).timeIntervalSinceNow
                if waitTime > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(waitTime * 1_000_000_000))
                }
            }
        }

        requests.append((now, endpoint))
    }

    func recordRequest(for endpoint: String = "default") {
        requests.append((Date(), endpoint))
    }
}

// MARK: - Hugging Face Client

/// Full Hugging Face Hub integration for model search, metadata, and gated downloads.
@MainActor
public final class HuggingFaceClient: ObservableObject, Sendable {
    public static let shared = HuggingFaceClient()

    // MARK: Configuration

    private let baseURL = "https://huggingface.co/api"
    private let hfHubURL = "https://huggingface.co"
    private let session: URLSession
    private let rateLimiter = RateLimiter()
    private let keychain = HuggingFaceKeychainManager.shared

    // MARK: Published State

    @Published public private(set) var isAuthenticated = false
    @Published public private(set) var currentUser: HFUser?
    @Published public private(set) var lastError: HFError?

    // MARK: Init

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
        Task { await checkAuthentication() }
    }

    // MARK: - Authentication

    /// Check if user is authenticated with valid token.
    public func checkAuthentication() async {
        do {
            let token = try keychain.getHFToken()
            isAuthenticated = !token.isEmpty
            if isAuthenticated {
                currentUser = try await fetchCurrentUser(token: token)
            }
        } catch {
            isAuthenticated = false
            currentUser = nil
        }
    }

    /// Save HF token to keychain.
    public func setToken(_ token: String) async throws {
        guard token.hasPrefix("hf_") else {
            throw HFError.invalidToken
        }
        try keychain.setHFToken(token)
        await checkAuthentication()
    }

    /// Remove HF token from keychain.
    public func clearToken() {
        try? keychain.deleteHFToken()
        isAuthenticated = false
        currentUser = nil
    }

    /// Fetch current user info.
    private func fetchCurrentUser(token: String) async throws -> HFUser {
        let url = URL(string: "\(baseURL)/whoami-v2")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HFError.invalidResponse }
        guard http.statusCode == 200 else { throw HFError.httpError(http.statusCode, "Auth failed") }

        return try JSONDecoder().decode(HFUser.self, from: data)
    }

    // MARK: - Search

    /// Search models on Hugging Face Hub.
    public func searchModels(
        query: String,
        tags: [String] = [],
        filter: SearchFilter = .all,
        sort: SearchSort = .trending,
        direction: SearchDirection = .desc,
        limit: Int = 20,
        page: Int = 1
    ) async throws -> HFSearchResponse {
        await rateLimiter.waitIfNeeded(for: "search")

        var components = URLComponents(string: "\(baseURL)/models")!
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "search", value: query),
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "page", value: "\(page)"),
            URLQueryItem(name: "sort", value: sort.rawValue),
            URLQueryItem(name: "direction", value: direction.rawValue),
            URLQueryItem(name: "full", value: "true"),
            URLQueryItem(name: "config", value: "true")
        ]

        if !tags.isEmpty {
            queryItems.append(URLQueryItem(name: "tags", value: tags.joined(separator: ",")))
        }

        switch filter {
        case .all: break
        case .gguf:
            queryItems.append(URLQueryItem(name: "filter", value: "gguf"))
        case .safetensors:
            queryItems.append(URLQueryItem(name: "filter", value: "safetensors"))
        case .onnx:
            queryItems.append(URLQueryItem(name: "filter", value: "onnx"))
        case .pytorch:
            queryItems.append(URLQueryItem(name: "filter", value: "pytorch"))
        case .tensorflow:
            queryItems.append(URLQueryItem(name: "filter", value: "tensorflow"))
        }

        components.queryItems = queryItems
        guard let url = components.url else { throw HFError.invalidURL }

        return try await performRequest(url: url, method: "GET", responseType: HFSearchResponse.self)
    }

    /// Search models specifically for GGUF format.
    public func searchGGUFModels(
        query: String,
        tags: [String] = ["gguf"],
        limit: Int = 20,
        page: Int = 1
    ) async throws -> HFSearchResponse {
        try await searchModels(
            query: query,
            tags: tags,
            filter: .gguf,
            sort: .downloads,
            limit: limit,
            page: page
        )
    }

    // MARK: - Model Metadata

    /// Fetch full repository info for a model.
    public func fetchModelInfo(modelId: String) async throws -> HFRepoInfo {
        await rateLimiter.waitIfNeeded(for: "model-info")

        let url = URL(string: "\(baseURL)/models/\(modelId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? modelId)")!
        return try await performRequest(url: url, method: "GET", responseType: HFRepoInfo.self)
    }

    /// Fetch repository tree (file listing).
    public func fetchRepoTree(modelId: String, revision: String = "main") async throws -> [HFTreeItem] {
        await rateLimiter.waitIfNeeded(for: "repo-tree")

        let encodedId = modelId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? modelId
        let encodedRevision = revision.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? revision
        let url = URL(string: "\(baseURL)/models/\(encodedId)/tree/\(encodedRevision)")!

        let response: HFRepoTree = try await performRequest(url: url, method: "GET", responseType: HFRepoTree.self)
        return response.tree
    }

    /// Fetch GGUF files in a repository with metadata.
    public func fetchGGUFFiles(modelId: String) async throws -> [HFSibling] {
        let info = try await fetchModelInfo(modelId: modelId)
        return info.siblings.filter { $0.rfilename.lowercased().hasSuffix(".gguf") }
    }

    /// Get model card data.
    public func fetchCardData(modelId: String) async throws -> HFCardData? {
        let info = try await fetchModelInfo(modelId: modelId)
        return info.cardData
    }

    // MARK: - Gated Models

    /// Check if a model is gated and get access info.
    public func checkGatedAccess(modelId: String) async throws -> GatedAccessInfo {
        await rateLimiter.waitIfNeeded(for: "gated-check")

        let info = try await fetchModelInfo(modelId: modelId)
        if !info.gated {
            return GatedAccessInfo(gated: false, requiresToken: false, message: nil)
        }

        // Try to access with current token
        guard isAuthenticated, let token = try? keychain.getHFToken(), !token.isEmpty else {
            return GatedAccessInfo(
                gated: true,
                requiresToken: true,
                message: "This model is gated. Add your HF token in Settings and accept terms at https://huggingface.co/\(modelId)"
            )
        }

        // Check if we have access
        do {
            let _ = try await fetchModelInfo(modelId: modelId) // Re-fetch with auth
            return GatedAccessInfo(gated: true, requiresToken: false, message: "Access granted")
        } catch HFError.httpError(401, _) {
            return GatedAccessInfo(
                gated: true,
                requiresToken: true,
                message: "Access denied. Accept terms at https://huggingface.co/\(modelId)"
            )
        }
    }

    /// Get download URL for a gated model file (requires authentication).
    public func getGatedDownloadURL(modelId: String, filename: String) async throws -> URL {
        guard isAuthenticated, let token = try? keychain.getHFToken(), !token.isEmpty else {
            throw HFError.authenticationRequired
        }

        let encodedId = modelId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? modelId
        let encodedFile = filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? filename
        let urlString = "\(hfHubURL)/\(encodedId)/resolve/main/\(encodedFile)"

        guard let url = URL(string: urlString) else { throw HFError.invalidURL }
        return url
    }

    // MARK: - Download with Auth

    /// Create authenticated download request for gated models.
    public func createAuthenticatedDownloadRequest(modelId: String, filename: String) async throws -> URLRequest {
        guard let token = try? keychain.getHFToken(), !token.isEmpty else {
            throw HFError.authenticationRequired
        }

        let url = try await getGatedDownloadURL(modelId: modelId, filename: filename)
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("jarvis-ios/2.0", forHTTPHeaderField: "User-Agent")
        return request
    }

    // MARK: - Model Conversion Helpers

    /// Convert HFModel to our CatalogModel format (for search results).
    public func convertToCatalogModel(_ hfModel: HFModel) -> CatalogModel? {
        // Extract quantization from filenames
        let ggufFiles = hfModel.ggufFiles
        guard !ggufFiles.isEmpty else { return nil }

        // Group by quantization
        var variants: [QuantizationVariant] = []
        for file in ggufFiles {
            if let quant = QuantizationFormat.fromFilename(file.rfilename) {
                let size = file.size ?? file.lfs?.size ?? 0
                let sha256 = file.sha256 ?? file.lfs?.sha256 ?? ""
                let variant = QuantizationVariant(
                    id: "\(hfModel.modelId)-\(quant.rawValue)",
                    quantization: quant,
                    repo: hfModel.modelId,
                    fileName: file.rfilename,
                    sizeBytes: size,
                    sha256: sha256,
                    approxRAMGB: estimateRAM(size: size, quantization: quant)
                )
                variants.append(variant)
            }
        }

        guard !variants.isEmpty else { return nil }

        // Determine capabilities from tags
        let tags = Set(hfModel.tags.map { $0.lowercased() })
        let supportsTools = tags.contains("tool-use") || tags.contains("tool-calling") || tags.contains("function-calling")
        let supportsVision = tags.contains("vision") || tags.contains("multimodal") || tags.contains("image")
        let supportsReasoning = tags.contains("reasoning") || tags.contains("thinking") || tags.contains("cot")

        return CatalogModel(
            id: hfModel.modelId.replacingOccurrences(of: "/", with: "-"),
            name: hfModel.name,
            family: hfModel.author,
            baseModel: hfModel.name,
            parameterCount: extractParamCount(from: hfModel.tags),
            variants: variants,
            defaultQuantization: .q4KM,
            license: hfModel.cardData?.license ?? "Unknown",
            badge: hfModel.tags.first,
            notes: hfModel.description ?? "",
            isRecommended: false,
            supportsTools: supportsTools,
            supportsVision: supportsVision,
            supportsReasoning: supportsReasoning,
            huggingFaceTags: hfModel.tags
        )
    }

    // MARK: - Helpers

    private func performRequest<T: Decodable>(url: URL, method: String, responseType: T.Type) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("jarvis-ios/2.0", forHTTPHeaderField: "User-Agent")

        // Add auth if available
        if let token = try? keychain.getHFToken(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await session.data(for: request)
            await rateLimiter.recordRequest()

            guard let http = response as? HTTPURLResponse else { throw HFError.invalidResponse }

            switch http.statusCode {
            case 200...299:
                do {
                    return try JSONDecoder.iso8601.decode(T.self, from: data)
                } catch {
                    throw HFError.decodingError(error)
                }
            case 401:
                throw HFError.authenticationRequired
            case 403:
                throw HFError.gatedModel(url.lastPathComponent)
            case 404:
                throw HFError.notFound(url.path)
            case 429:
                let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
                throw HFError.rateLimited(retryAfter: retryAfter)
            default:
                let message = String(data: data, encoding: .utf8) ?? "Unknown error"
                throw HFError.httpError(http.statusCode, message)
            }
        } catch let error as HFError {
            throw error
        } catch {
            throw HFError.networkError(error)
        }
    }

    private func estimateRAM(size: Int64, quantization: QuantizationFormat) -> Double {
        let sizeMB = Double(size) / 1_048_576
        // Rough estimate: model size * 1.2 for KV cache overhead
        return sizeMB / 1024 * 1.2
    }

    private func extractParamCount(from tags: [String]) -> String {
        for tag in tags {
            let lower = tag.lowercased()
            if lower.contains("b") && (lower.contains("param") || lower.matches(#"^\d+(\.\d+)?b$"#)) {
                return lower.replacingOccurrences(of: "params", with: "").replacingOccurrences(of: "parameters", with: "")
            }
        }
        return "Unknown"
    }
}

// MARK: - Supporting Types

/// Hugging Face user info.
public struct HFUser: Sendable, Codable, Hashable {
    public let name: String
    public let email: String?
    public let avatar: String?
    public let role: String?
    public let type: String
    public let canPay: Bool?
    public let isPro: Bool?
    public let auth: [String]?
}

/// Gated model access information.
public struct GatedAccessInfo: Sendable, Codable, Hashable {
    public let gated: Bool
    public let requiresToken: Bool
    public let message: String?
}

/// Search filter options.
public enum SearchFilter: String, CaseIterable, Sendable {
    case all = "all"
    case gguf = "gguf"
    case safetensors = "safetensors"
    case onnx = "onnx"
    case pytorch = "pytorch"
    case tensorflow = "tensorflow"
}

/// Search sort options.
public enum SearchSort: String, CaseIterable, Sendable {
    case trending = "trending"
    case downloads = "downloads"
    case likes = "likes"
    case created = "created"
    case modified = "modified"
}

/// Search direction.
public enum SearchDirection: String, CaseIterable, Sendable {
    case asc = "asc"
    case desc = "desc"
}

// MARK: - Extensions

extension JSONDecoder {
    static let iso8601: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension String {
    fileprivate func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}

extension QuantizationFormat {
    /// Attempt to detect quantization from filename.
    static func fromFilename(_ filename: String) -> QuantizationFormat? {
        let lower = filename.lowercased()
        for format in QuantizationFormat.allCases {
            let suffix = format.rawValue.lowercased()
            if lower.contains("-\(suffix).") || lower.contains("_\(suffix).") || lower.hasSuffix("\(suffix).gguf") {
                return format
            }
        }
        return nil
    }
}

// MARK: - Keychain Manager (simplified for HF token)

@MainActor
public final class HuggingFaceKeychainManager: ObservableObject, Sendable {
    public static let shared = HuggingFaceKeychainManager()

    private let service = "com.sanju.jarvis.hf"
    private let tokenAccount = "hf_token"

    private init() {}

    func setHFToken(_ token: String) throws {
        let data = token.data(using: .utf8)!
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        SecItemDelete(query as CFDictionary)
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw HFKeychainError.unhandledError(status: status)
        }
    }

    func getHFToken() throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8) else {
            if status == errSecItemNotFound {
                return ""
            }
            throw HFKeychainError.unhandledError(status: status)
        }
        return token
    }

    func deleteHFToken() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: tokenAccount
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw HFKeychainError.unhandledError(status: status)
        }
    }
}

public enum HFKeychainError: Error, LocalizedError, Sendable {
    case unhandledError(status: OSStatus)

    public var errorDescription: String? {
        switch self {
        case .unhandledError(let status):
            return "Keychain error: \(status)"
        }
    }
}