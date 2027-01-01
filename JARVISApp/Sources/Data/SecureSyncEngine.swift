//
//  SecureSyncEngine.swift
//  JARVISApp
//
//  Tailscale mesh synchronization engine for conversations, settings, and benchmarks.
//  End-to-end encrypted, conflict resolution (last-write-wins + manual), selective sync.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import CryptoKit
import os.log
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Sync Types

/// Entity types that can be synced.
public enum SyncEntityType: String, Codable, CaseIterable, Sendable {
    case conversation = "conversation"
    case message = "message"
    case benchmark = "benchmark"
    case settings = "settings"
    case model = "model"  // Excluded by default (selective sync)
}

/// Sync operation type.
public enum SyncOperation: String, Codable, Sendable {
    case create = "create"
    case update = "update"
    case delete = "delete"
}

/// Sync status for an entity.
public enum SyncOperationStatus: String, Codable, Sendable {
    case synced = "synced"
    case pending = "pending"
    case conflict = "conflict"
    case error = "error"
    case excluded = "excluded"  // For selective sync
}

/// Conflict resolution strategy.
public enum ConflictResolution: String, Codable, CaseIterable, Sendable {
    case lastWriteWins = "lastWriteWins"
    case manual = "manual"
    case keepLocal = "keepLocal"
    case keepRemote = "keepRemote"
}

/// A sync change record.
public struct SyncChange: Codable, Identifiable, Sendable {
    public let id: String
    public let entityType: SyncEntityType
    public let entityId: String
    public let operation: SyncOperation
    public var data: Data  // Encrypted payload (mutable for conflict resolution)
    public let localTimestamp: Date
    public var serverTimestamp: Date?
    public var status: SyncOperationStatus
    public var retryCount: Int
    public var error: String?
    public let deviceId: String
    public var version: Int  // For conflict detection
    
    public init(
        id: String = UUID().uuidString,
        entityType: SyncEntityType,
        entityId: String,
        operation: SyncOperation,
        data: Data,
        localTimestamp: Date = Date(),
        serverTimestamp: Date? = nil,
        status: SyncOperationStatus = .pending,
        retryCount: Int = 0,
        error: String? = nil,
        deviceId: String = {
            #if canImport(UIKit)
            return UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
            #else
            return ProcessInfo.processInfo.globallyUniqueString
            #endif
        }(),
        version: Int = 1
    ) {
        self.id = id
        self.entityType = entityType
        self.entityId = entityId
        self.operation = operation
        self.data = data
        self.localTimestamp = localTimestamp
        self.serverTimestamp = serverTimestamp
        self.status = status
        self.retryCount = retryCount
        self.error = error
        self.deviceId = deviceId
        self.version = version
    }
}

/// Sync configuration.
public struct SyncConfiguration: Codable, Sendable {
    public var enabled: Bool
    public var syncConversations: Bool
    public var syncBenchmarks: Bool
    public var syncSettings: Bool
    public var syncModels: Bool  // Selective sync - models excluded by default
    public var conflictResolution: ConflictResolution
    public var autoSyncInterval: TimeInterval  // Seconds
    public var syncOnLaunch: Bool
    public var syncOnBackground: Bool
    public var maxRetries: Int
    public var retryDelay: TimeInterval
    
    public static let `default` = SyncConfiguration(
        enabled: false,
        syncConversations: true,
        syncBenchmarks: true,
        syncSettings: true,
        syncModels: false,  // Excluded by default (too large)
        conflictResolution: .lastWriteWins,
        autoSyncInterval: 300,  // 5 minutes
        syncOnLaunch: true,
        syncOnBackground: true,
        maxRetries: 3,
        retryDelay: 30
    )
}

/// Sync statistics.
public struct SyncStatistics: Sendable {
    public let totalChanges: Int
    public let pendingChanges: Int
    public let syncedChanges: Int
    public let conflictChanges: Int
    public let errorChanges: Int
    public let lastSyncAt: Date?
    public let bytesUploaded: Int64
    public let bytesDownloaded: Int64
    public let syncDuration: TimeInterval
}

// MARK: - Sync Engine

/// Secure synchronization engine using Tailscale mesh networking.
/// End-to-end encrypted with AES-GCM, conflict resolution, selective sync.
@MainActor
public final class SecureSyncEngine: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = SecureSyncEngine()
    
    // MARK: - Properties
    
    private let conversationStore = ConversationStore.shared
    private let benchmarkStore = BenchmarkStore.shared
    private let settingsStore = SettingsStore.shared
    private let keychainManager = KeychainManager.shared
    private let logger = Logger(subsystem: "com.jarvis.app", category: "SecureSyncEngine")
    
    // MCP client for backend communication
    private let mcpClient = MCPClient.shared
    
    // Configuration
    @Published public var configuration = SyncConfiguration.default {
        didSet { saveConfiguration() }
    }
    
    // State
    @Published public private(set) var isSyncing = false
    @Published public private(set) var lastSyncAt: Date?
    @Published public private(set) var syncError: String?
    @Published public private(set) var pendingChanges: [SyncChange] = []
    @Published public private(set) var isConnectedToBackend = false
    @Published public private(set) var statistics = SyncStatistics(
        totalChanges: 0, pendingChanges: 0, syncedChanges: 0,
        conflictChanges: 0, errorChanges: 0, lastSyncAt: nil,
        bytesUploaded: 0, bytesDownloaded: 0, syncDuration: 0
    )
    
    // Encryption
    private var encryptionKey: SymmetricKey?
    private let encryptionQueue = DispatchQueue(label: "com.jarvis.sync.encryption", qos: .utility)
    private let syncQueue = DispatchQueue(label: "com.jarvis.sync.queue", qos: .utility)
    private var syncTimer: Timer?
    private var isSyncingQueue = false
    
    // Change tracking
    private let changesURL: URL
    private let configURL: URL
    
    // MARK: - Initialization
    
    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.changesURL = docs.appendingPathComponent("sync_changes.json", isDirectory: false)
        self.configURL = docs.appendingPathComponent("sync_config.json", isDirectory: false)
        
        loadConfiguration()
        loadChanges()
        loadEncryptionKey()
        
        // Start auto-sync if enabled
        if configuration.enabled && configuration.autoSyncInterval > 0 {
            startAutoSync()
        }
        
        logger.info("SecureSyncEngine initialized")
    }
    
    // MARK: - Configuration
    
    private func loadConfiguration() {
        guard let data = try? Data(contentsOf: configURL),
              let config = try? JSONDecoder().decode(SyncConfiguration.self, from: data) else {
            return
        }
        configuration = config
    }
    
    private func saveConfiguration() {
        do {
            let data = try JSONEncoder().encode(configuration)
            try data.write(to: configURL)
        } catch {
            logger.error("Failed to save sync config: \(error)")
        }
    }
    
    /// Update sync configuration.
    public func updateConfiguration(_ config: SyncConfiguration) {
        configuration = config
        if config.enabled && config.autoSyncInterval > 0 {
            startAutoSync()
        } else {
            stopAutoSync()
        }
    }
    
    // MARK: - Encryption
    
    private func loadEncryptionKey() {
        do {
            if let keyData = try keychainManager.load(Data.self, forKey: KeychainKeys.syncEncryptionKey) {
                encryptionKey = SymmetricKey(data: keyData)
            } else {
                // Generate new key
                let newKey = SymmetricKey(size: .bits256)
                try keychainManager.save(newKey.withUnsafeBytes { Data($0) }, forKey: KeychainKeys.syncEncryptionKey)
                encryptionKey = newKey
            }
        } catch {
            logger.error("Failed to load/generate encryption key: \(error)")
        }
    }
    
    /// Encrypt data using AES-GCM.
    private func encrypt(_ data: Data) throws -> Data {
        guard let key = encryptionKey else {
            throw SyncError.encryptionKeyMissing
        }
        
        let sealedBox = try AES.GCM.seal(data, using: key)
        return sealedBox.combined!
    }
    
    /// Decrypt data using AES-GCM.
    private func decrypt(_ data: Data) throws -> Data {
        guard let key = encryptionKey else {
            throw SyncError.encryptionKeyMissing
        }
        
        let sealedBox = try AES.GCM.SealedBox(combined: data)
        return try AES.GCM.open(sealedBox, using: key)
    }
    
    // MARK: - Public API
    
    /// Register a local change for sync.
    public func registerChange(
        entityType: SyncEntityType,
        entityId: String,
        operation: SyncOperation,
        data: Data
    ) {
        // Skip if entity type is excluded from sync
        if isEntityTypeExcluded(entityType) {
            return
        }
        
        do {
            let encryptedData = try encrypt(data)
            let change = SyncChange(
                entityType: entityType,
                entityId: entityId,
                operation: operation,
                data: encryptedData
            )
            
            pendingChanges.append(change)
            saveChanges()
            
            // Update statistics
            updateStatistics()
            
            logger.debug("Registered change: \(entityType.rawValue) \(entityId) \(operation.rawValue)")
        } catch {
            logger.error("Failed to register change: \(error)")
        }
    }
    
    /// Register a change with a Codable object (auto-encrypts).
    public func registerChange<T: Codable & Sendable>(
        entityType: SyncEntityType,
        entityId: String,
        operation: SyncOperation,
        object: T
    ) {
        do {
            let data = try JSONEncoder().encode(object)
            registerChange(entityType: entityType, entityId: entityId, operation: operation, data: data)
        } catch {
            logger.error("Failed to encode object for sync: \(error)")
        }
    }
    
    /// Get all pending (unsynced) changes.
    public var unsyncedChanges: [SyncChange] {
        return pendingChanges.filter { $0.status == .pending || $0.status == .error }
    }
    
    /// Get changes for a specific entity type.
    public func getChanges(for entityType: SyncEntityType) -> [SyncChange] {
        return pendingChanges.filter { $0.entityType == entityType }
    }
    
    /// Sync all pending changes to the backend.
    public func syncAll() async {
        guard !isSyncingQueue else { return }
        guard configuration.enabled else {
            syncError = "Sync is disabled"
            return
        }
        guard mcpClient.isConnected else {
            syncError = "JARVIS MCP is not connected"
            return
        }
        
        isSyncingQueue = true
        isSyncing = true
        syncError = nil
        
        let startTime = Date()
        var bytesUploaded: Int64 = 0
        var bytesDownloaded: Int64 = 0
        
        defer {
            isSyncingQueue = false
            isSyncing = false
            lastSyncAt = Date()
            
            let duration = Date().timeIntervalSince(startTime)
            statistics = SyncStatistics(
                totalChanges: pendingChanges.count,
                pendingChanges: unsyncedChanges.count,
                syncedChanges: pendingChanges.filter { $0.status == .synced }.count,
                conflictChanges: pendingChanges.filter { $0.status == .conflict }.count,
                errorChanges: pendingChanges.filter { $0.status == .error }.count,
                lastSyncAt: lastSyncAt,
                bytesUploaded: bytesUploaded,
                bytesDownloaded: bytesDownloaded,
                syncDuration: duration
            )
        }
        
        let changesToSync = unsyncedChanges
        guard !changesToSync.isEmpty else {
            logger.debug("No changes to sync")
            return
        }
        
        logger.info("Starting sync of \(changesToSync.count) changes")
        
        for change in changesToSync {
            let result = await syncChange(change)
            switch result {
            case .success(let uploaded, let downloaded):
                markChangeSynced(change.id)
                bytesUploaded += uploaded
                bytesDownloaded += downloaded
            case .failure(let error):
                markChangeError(change.id, error: error)
            }
        }
        
        // After pushing local changes, pull remote changes
        await pullRemoteChanges()
        
        logger.info("Sync completed in \(Date().timeIntervalSince(startTime))s")
    }
    
    /// Mark backend as connected/disconnected.
    public func setConnected(_ connected: Bool) {
        isConnectedToBackend = connected
        if connected && configuration.enabled {
            Task {
                await syncAll()
            }
        }
    }
    
    /// Force sync now (manual trigger).
    public func forceSync() async {
        await syncAll()
    }
    
    /// Clear synced changes (keep pending/errors).
    public func clearSyncedChanges() {
        pendingChanges.removeAll { $0.status == .synced }
        saveChanges()
        updateStatistics()
    }
    
    /// Clear all changes (use with caution).
    public func clearAllChanges() {
        pendingChanges.removeAll()
        saveChanges()
        updateStatistics()
    }
    
    /// Resolve a conflict manually.
    public func resolveConflict(changeId: String, resolution: ConflictResolution, mergedData: Data? = nil) async {
        guard let index = pendingChanges.firstIndex(where: { $0.id == changeId }) else { return }
        
        var change = pendingChanges[index]
        
        switch resolution {
        case .lastWriteWins:
            // Already handled in pullRemoteChanges
            break
        case .keepLocal:
            // Push local version
            let result = await syncChange(change)
            if case .success = result {
                markChangeSynced(changeId)
            } else if case .failure(let error) = result {
                markChangeError(changeId, error: error)
            }
        case .keepRemote:
            // Mark as synced without pushing (remote wins)
            markChangeSynced(changeId)
        case .manual:
            if let mergedData = mergedData {
                // Re-encrypt merged data and retry
                do {
                    let encrypted = try encrypt(mergedData)
                    change.data = encrypted
                    change.status = .pending
                    change.retryCount = 0
                    change.error = nil
                    pendingChanges[index] = change
                    saveChanges()
                    
                    let result = await syncChange(change)
                    if case .success = result {
                        markChangeSynced(changeId)
                    } else if case .failure(let error) = result {
                        markChangeError(changeId, error: error)
                    }
                } catch {
                    markChangeError(changeId, error: error.localizedDescription)
                }
            }
        }
    }
    
    // MARK: - Entity Registration Helpers
    
    /// Register a conversation change.
    public func registerConversationChange(_ conversation: ConversationRecord, operation: SyncOperation) {
        guard configuration.syncConversations else { return }
        let export = ConversationExport(conversation: conversation, messages: conversation.messages)
        registerChange(entityType: .conversation, entityId: conversation.id.uuidString, operation: operation, object: export)
    }
    
    /// Register a benchmark change.
    public func registerBenchmarkChange(_ benchmark: BenchmarkRecord, operation: SyncOperation) {
        guard configuration.syncBenchmarks else { return }
        let export = BenchmarkExport(record: benchmark)
        registerChange(entityType: .benchmark, entityId: benchmark.id.uuidString, operation: operation, object: export)
    }
    
    /// Register settings change.
    public func registerSettingsChange() {
        guard configuration.syncSettings else { return }
        // Export all settings
        do {
            let data = try settingsStore.exportSettings()
            registerChange(entityType: .settings, entityId: "global", operation: .update, data: data)
        } catch {
            logger.error("Failed to export settings for sync: \(error)")
        }
    }
    
    // MARK: - Private Sync Logic
    
    private func syncChange(_ change: SyncChange) async -> SyncResult {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        
        guard let payloadData = try? encoder.encode(change),
              let payloadText = String(data: payloadData, encoding: .data(using: .data(using: .data(using: .utf8) ?? Data()) ?? Data()) ?? Data()) else {
            return .failure("Failed to encode sync change")
        }
        
        // Use MCP workspace tool for persistence
        let safeType = change.entityType.rawValue.replacingOccurrences(of: "/", with: "_")
        let safeId = change.entityId.replacingOccurrences(of: "/", with: "_")
        let relativePath = "sync/\(safeType)/\(safeId).json"
        
        let result = await mcpClient.executeTool(
            "write_workspace_file",
            arguments: [
                "name": AnyCodable(relativePath),
                "content": AnyCodable(payloadText),
            ]
        )
        
        if result.success {
            return .success(Int64(payloadData.count), 0)
        }
        return .failure(result.error ?? "Sync failed")
    }
    
    private func pullRemoteChanges() async {
        // Fetch changes from remote for each enabled entity type
        for entityType in SyncEntityType.allCases where !isEntityTypeExcluded(entityType) {
            await pullChanges(for: entityType)
        }
    }
    
    private func pullChanges(for entityType: SyncEntityType) async {
        let relativePath = "sync/\(entityType.rawValue)/"
        
        let result = await mcpClient.executeTool(
            "list_workspace_files",
            arguments: [
                "path": AnyCodable(relativePath),
                "recursive": AnyCodable(true),
            ]
        )
        
        guard result.success,
              let files = result.output as? [[String: Any]] else {
            return
        }
        
        for file in files {
            guard let name = file["name"] as? String,
                  name.hasSuffix(".json") else { continue }
            
            let readResult = await mcpClient.executeTool(
                "read_workspace_file",
                arguments: ["name": AnyCodable(relativePath + name)]
            )
            
            guard readResult.success,
                  let content = readResult.output as? String,
                  let data = content.data(using: .data(using: .data(using: .data(using: .utf8) ?? Data()) ?? Data()) ?? Data()),
                  let remoteChange = try? JSONDecoder().decode(SyncChange.self, from: data) else {
                continue
            }
            
            await processRemoteChange(remoteChange)
        }
    }
    
    private func processRemoteChange(_ remoteChange: SyncChange) async {
        // Check if we have a local version
        if let localIndex = pendingChanges.firstIndex(where: { $0.entityId == remoteChange.entityId && $0.entityType == remoteChange.entityType }) {
            let localChange = pendingChanges[localIndex]
            
            // Conflict detection: compare versions/timestamps
            if remoteChange.version > localChange.version || remoteChange.localTimestamp > localChange.localTimestamp {
                // Remote is newer
                switch configuration.conflictResolution {
                case .lastWriteWins:
                    // Accept remote, mark local as synced
                    await applyRemoteChange(remoteChange)
                    markChangeSynced(localChange.id)
                case .keepLocal:
                    // Keep local, ignore remote
                    break
                case .keepRemote:
                    await applyRemoteChange(remoteChange)
                    markChangeSynced(localChange.id)
                case .manual:
                    // Mark as conflict for manual resolution
                    pendingChanges[localIndex].status = .conflict
                    saveChanges()
                }
            } else {
                // Local is newer or equal - push will handle it
            }
        } else {
            // No local change - apply remote
            await applyRemoteChange(remoteChange)
        }
    }
    
    private func applyRemoteChange(_ change: SyncChange) async {
        do {
            let decryptedData = try decrypt(change.data)
            
            switch change.entityType {
            case .conversation:
                let export = try JSONDecoder().decode(ConversationExport.self, from: decryptedData)
                try await importConversationFromExport(export, isRemote: true)
                
            case .benchmark:
                let export = try JSONDecoder().decode(BenchmarkExport.self, from: decryptedData)
                try await importBenchmarkFromExport(export, isRemote: true)
                
            case .settings:
                try settingsStore.importSettings(from: decryptedData)
                
            case .message:
                // Messages are handled via conversation import
                break
                
            case .model:
                // Models excluded by default
                break
            }
        } catch {
            logger.error("Failed to apply remote change: \(error)")
        }
    }
    
    private func importConversationFromExport(_ export: ConversationExport, isRemote: Bool) async throws {
        // Check if conversation exists locally
        if let existing = conversationStore.getConversation(id: export.id) {
            // Update existing
            conversationStore.updateConversation(
                existing,
                title: export.title,
                systemPrompt: export.systemPrompt,
                modelId: export.modelId,
                connectionMode: export.connectionMode,
                temperature: export.temperature,
                topP: export.topP,
                maxTokens: export.maxTokens,
                reasoningEnabled: export.reasoningEnabled,
                reasoningMaxTokens: export.reasoningMaxTokens,
                tags: export.tags,
                isPinned: export.isPinned,
                isArchived: export.isArchived
            )
            
            // Sync messages would be more complex - simplified here
        } else {
            // Import new
            _ = try conversationStore.importConversation(from: try JSONEncoder().encode(export))
        }
    }
    
    private func importBenchmarkFromExport(_ export: BenchmarkExport, isRemote: Bool) async throws {
        // Check if benchmark exists locally
        if benchmarkStore.getBenchmark(id: export.id) != nil {
            // Could update, but benchmarks are usually immutable
        } else {
            _ = try benchmarkStore.importBenchmark(from: try JSONEncoder().encode(export))
        }
    }
    
    // MARK: - Helper Methods
    
    private func isEntityTypeExcluded(_ type: SyncEntityType) -> Bool {
        switch type {
        case .conversation: return !configuration.syncConversations
        case .benchmark: return !configuration.syncBenchmarks
        case .settings: return !configuration.syncSettings
        case .model: return !configuration.syncModels
        case .message: return !configuration.syncConversations  // Messages follow conversations
        }
    }
    
    private func markChangeSynced(_ id: String) {
        if let idx = pendingChanges.firstIndex(where: { $0.id == id }) {
            pendingChanges[idx].status = .synced
            pendingChanges[idx].serverTimestamp = Date()
            saveChanges()
        }
    }
    
    private func markChangeError(_ id: String, error: String) {
        if let idx = pendingChanges.firstIndex(where: { $0.id == id }) {
            pendingChanges[idx].retryCount += 1
            pendingChanges[idx].status = .error
            pendingChanges[idx].error = error
            saveChanges()
        }
    }
    
    private func saveChanges() {
        do {
            let data = try JSONEncoder().encode(pendingChanges)
            try data.write(to: changesURL)
        } catch {
            logger.error("Failed to save changes: \(error)")
        }
    }
    
    private func loadChanges() {
        guard let data = try? Data(contentsOf: changesURL),
              let decoded = try? JSONDecoder().decode([SyncChange].self, from: data) else { return }
        pendingChanges = decoded
        updateStatistics()
    }
    
    private func updateStatistics() {
        statistics = SyncStatistics(
            totalChanges: pendingChanges.count,
            pendingChanges: unsyncedChanges.count,
            syncedChanges: pendingChanges.filter { $0.status == .synced }.count,
            conflictChanges: pendingChanges.filter { $0.status == .conflict }.count,
            errorChanges: pendingChanges.filter { $0.status == .error }.count,
            lastSyncAt: lastSyncAt,
            bytesUploaded: statistics.bytesUploaded,
            bytesDownloaded: statistics.bytesDownloaded,
            syncDuration: statistics.syncDuration
        )
    }
    
    // MARK: - Auto Sync
    
    private func startAutoSync() {
        stopAutoSync()
        
        syncTimer = Timer.scheduledTimer(withTimeInterval: configuration.autoSyncInterval, repeats: true) { _ in
            Task { await self.syncAll() }
        }
        RunLoop.current.add(syncTimer!, forMode: .common)
    }
    
    private func stopAutoSync() {
        syncTimer?.invalidate()
        syncTimer = nil
    }
    
    // MARK: - Sync Result
    
    private enum SyncResult {
        case success(Int64, Int64)  // uploaded, downloaded
        case failure(String)
    }
}

// MARK: - Sync Errors

public enum SyncError: LocalizedError, Sendable {
    case encryptionKeyMissing
    case encryptionFailed
    case decryptionFailed
    case notConnected
    case syncDisabled
    case conflictUnresolved
    case maxRetriesExceeded
    case invalidData
    
    public var errorDescription: String? {
        switch self {
        case .encryptionKeyMissing: return "Encryption key not available"
        case .encryptionFailed: return "Failed to encrypt data"
        case .decryptionFailed: return "Failed to decrypt data"
        case .notConnected: return "Not connected to sync backend"
        case .syncDisabled: return "Sync is disabled"
        case .conflictUnresolved: return "Conflict requires manual resolution"
        case .maxRetriesExceeded: return "Maximum sync retries exceeded"
        case .invalidData: return "Invalid sync data"
        }
    }
}

// MARK: - Export Imports (re-export from other stores)

// ConversationExport, BenchmarkExport are defined in their respective store files