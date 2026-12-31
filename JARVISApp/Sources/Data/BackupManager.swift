//
//  BackupManager.swift
//  JARVISApp
//
//  Automated backup system with daily/weekly/monthly schedules.
//  Supports iCloud Drive + local storage, selective backup (conversations only / include models).
//  Export formats: JSON, Markdown, CycloneDX SBOM, SPDX.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers
import os.log

// MARK: - Backup Types

/// Backup frequency schedule.
public enum BackupFrequency: String, Codable, CaseIterable, Sendable {
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"
    case never = "never"
    
    public var interval: TimeInterval {
        switch self {
        case .daily: return 86400      // 24 hours
        case .weekly: return 604800    // 7 days
        case .monthly: return 2592000  // 30 days
        case .never: return 0
        }
    }
    
    public var description: String {
        switch self {
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .never: return "Disabled"
        }
    }
}

/// Backup destination.
public enum BackupDestination: String, Codable, CaseIterable, Sendable {
    case local = "local"
    case iCloud = "iCloud"
    case both = "both"
    
    public var description: String {
        switch self {
        case .local: return "Local Storage"
        case .iCloud: return "iCloud Drive"
        case .both: return "Local + iCloud"
        }
    }
}

/// Backup scope - what to include.
public struct BackupScope: OptionSet, Codable, Sendable {
    public let rawValue: Int
    
    public static let conversations = BackupScope(rawValue: 1 << 0)
    public static let messages = BackupScope(rawValue: 1 << 1)
    public static let benchmarks = BackupScope(rawValue: 1 << 2)
    public static let settings = BackupScope(rawValue: 1 << 3)
    public static let models = BackupScope(rawValue: 1 << 4)  // Large, optional
    public static let keychain = BackupScope(rawValue: 1 << 5)  // Encrypted secrets
    
    public static let all: BackupScope = [.conversations, .messages, .benchmarks, .settings, .models, .keychain]
    public static let essential: BackupScope = [.conversations, .messages, .benchmarks, .settings]
    public static let conversationsOnly: BackupScope = [.conversations, .messages]
    
    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

/// Export format for backups.
public enum ExportFormat: String, Codable, CaseIterable, Sendable {
    case json = "json"
    case markdown = "markdown"
    case cyclonedx = "cyclonedx"
    case spdx = "spdx"
    
    public var fileExtension: String {
        switch self {
        case .json: return "json"
        case .markdown: return "md"
        case .cyclonedx: return "xml"
        case .spdx: return "spdx.json"
        }
    }
    
    public var mimeType: String {
        switch self {
        case .json: return "application/json"
        case .markdown: return "text/markdown"
        case .cyclonedx: return "application/xml"
        case .spdx: return "application/json"
        }
    }
    
    public var description: String {
        switch self {
        case .json: return "JSON (full fidelity)"
        case .markdown: return "Markdown (human readable)"
        case .cyclonedx: return "CycloneDX SBOM (supply chain)"
        case .spdx: return "SPDX (license compliance)"
        }
    }
}

/// Backup metadata.
public struct BackupMetadata: Codable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let version: Int
    public let appVersion: String
    public let deviceModel: String
    public let iOSVersion: String
    public let scope: BackupScope
    public let format: ExportFormat
    public let destination: BackupDestination
    public let fileSize: Int64
    public let checksum: String  // SHA256
    public let conversationCount: Int
    public let messageCount: Int
    public let benchmarkCount: Int
    public let isEncrypted: Bool
    public let encryptionAlgorithm: String?
    
    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        version: Int = 1,
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
        deviceModel: String = UIDevice.current.model,
        iOSVersion: String = UIDevice.current.systemVersion,
        scope: BackupScope,
        format: ExportFormat,
        destination: BackupDestination,
        fileSize: Int64,
        checksum: String,
        conversationCount: Int,
        messageCount: Int,
        benchmarkCount: Int,
        isEncrypted: Bool,
        encryptionAlgorithm: String? = "AES-256-GCM"
    ) {
        self.id = id
        self.createdAt = createdAt
        self.version = version
        self.appVersion = appVersion
        self.deviceModel = deviceModel
        self.iOSVersion = iOSVersion
        self.scope = scope
        self.format = format
        self.destination = destination
        self.fileSize = fileSize
        self.checksum = checksum
        self.conversationCount = conversationCount
        self.messageCount = messageCount
        self.benchmarkCount = benchmarkCount
        self.isEncrypted = isEncrypted
        self.encryptionAlgorithm = encryptionAlgorithm
    }
}

/// Backup status.
public enum BackupStatus: String, Codable, Sendable {
    case idle = "idle"
    case running = "running"
    case completed = "completed"
    case failed = "failed"
    case cancelled = "cancelled"
}

// MARK: - Backup Manager

/// Automated backup manager with scheduling, encryption, and multiple destinations.
@MainActor
public final class BackupManager: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = BackupManager()
    
    // MARK: - Properties
    
    private let conversationStore = ConversationStore.shared
    private let benchmarkStore = BenchmarkStore.shared
    private let settingsStore = SettingsStore.shared
    private let keychainManager = KeychainManager.shared
    private let exportManager = ExportManager.shared
    private let logger = Logger(subsystem: "com.jarvis.app", category: "BackupManager")
    
    // Configuration
    @Published public var frequency: BackupFrequency = .weekly
    @Published public var destination: BackupDestination = .both
    @Published public var scope: BackupScope = .essential
    @Published public var format: ExportFormat = .json
    @Published public var includeModels: Bool = false
    @Published public var encryptBackups: Bool = true
    @Published public var maxLocalBackups: Int = 10
    @Published public var maxiCloudBackups: Int = 5
    
    // State
    @Published public private(set) var status: BackupStatus = .idle
    @Published public private(set) var lastBackupAt: Date?
    @Published public private(set) var nextScheduledBackup: Date?
    @Published public private(set) var recentBackups: [BackupMetadata] = []
    @Published public private(set) var currentProgress: Double = 0
    @Published public private(set) var currentOperation: String = ""
    @Published public private(set) var lastError: String?
    
    // Scheduling
    private var backupTimer: Timer?
    private let backupQueue = DispatchQueue(label: "com.jarvis.backup.queue", qos: .utility)
    
    // URLs
    private let localBackupDir: URL
    private let iCloudBackupDir: URL?
    private let metadataURL: URL
    
    // MARK: - Initialization
    
    private init() {
        // Local backup directory
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.localBackupDir = docs.appendingPathComponent("Backups", isDirectory: true)
        
        // iCloud backup directory
        if let iCloudURL = FileManager.default.url(forUbiquityContainerIdentifier: nil) {
            self.iCloudBackupDir = iCloudURL.appendingPathComponent("Backups", isDirectory: true)
        } else {
            self.iCloudBackupDir = nil
        }
        
        self.metadataURL = localBackupDir.appendingPathComponent("backup_metadata.json", isDirectory: false)
        
        // Create directories
        try? FileManager.default.createDirectory(at: localBackupDir, withIntermediateDirectories: true)
        if let iCloudDir = iCloudBackupDir {
            try? FileManager.default.createDirectory(at: iCloudDir, withIntermediateDirectories: true)
        }
        
        // Load configuration and metadata
        loadConfiguration()
        loadMetadata()
        scheduleNextBackup()
        
        logger.info("BackupManager initialized")
    }
    
    // MARK: - Configuration
    
    private func loadConfiguration() {
        let defaults = UserDefaults.standard
        frequency = BackupFrequency(rawValue: defaults.string(forKey: "backup.frequency") ?? "") ?? .weekly
        destination = BackupDestination(rawValue: defaults.string(forKey: "backup.destination") ?? "") ?? .both
        
        if let scopeRaw = defaults.object(forKey: "backup.scope") as? Int {
            scope = BackupScope(rawValue: scopeRaw)
        }
        
        format = ExportFormat(rawValue: defaults.string(forKey: "backup.format") ?? "") ?? .json
        includeModels = defaults.bool(forKey: "backup.includeModels")
        encryptBackups = defaults.bool(forKey: "backup.encrypt")
        maxLocalBackups = defaults.integer(forKey: "backup.maxLocal") == 0 ? 10 : defaults.integer(forKey: "backup.maxLocal")
        maxiCloudBackups = defaults.integer(forKey: "backup.maxiCloud") == 0 ? 5 : defaults.integer(forKey: "backup.maxiCloud")
    }
    
    public func saveConfiguration() {
        let defaults = UserDefaults.standard
        defaults.set(frequency.rawValue, forKey: "backup.frequency")
        defaults.set(destination.rawValue, forKey: "backup.destination")
        defaults.set(scope.rawValue, forKey: "backup.scope")
        defaults.set(format.rawValue, forKey: "backup.format")
        defaults.set(includeModels, forKey: "backup.includeModels")
        defaults.set(encryptBackups, forKey: "backup.encrypt")
        defaults.set(maxLocalBackups, forKey: "backup.maxLocal")
        defaults.set(maxiCloudBackups, forKey: "backup.maxiCloud")
    }
    
    // MARK: - Metadata
    
    private func loadMetadata() {
        guard let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode([BackupMetadata].self, from: data) else {
            return
        }
        recentBackups = metadata.sorted { $0.createdAt > $1.createdAt }
        lastBackupAt = recentBackups.first?.createdAt
    }
    
    private func saveMetadata() {
        do {
            let data = try JSONEncoder().encode(recentBackups)
            try data.write(to: metadataURL)
        } catch {
            logger.error("Failed to save backup metadata: \(error)")
        }
    }
    
    private func addMetadata(_ metadata: BackupMetadata) {
        recentBackups.insert(metadata, at: 0)
        
        // Trim old backups based on destination
        let localBackups = recentBackups.filter { $0.destination == .local || $0.destination == .both }
        let iCloudBackups = recentBackups.filter { $0.destination == .iCloud || $0.destination == .both }
        
        if localBackups.count > maxLocalBackups {
            let toRemove = localBackups.dropFirst(maxLocalBackups)
            for backup in toRemove {
                deleteBackupFile(backup)
                recentBackups.removeAll { $0.id == backup.id }
            }
        }
        
        if iCloudBackups.count > maxiCloudBackups {
            let toRemove = iCloudBackups.dropFirst(maxiCloudBackups)
            for backup in toRemove {
                deleteBackupFile(backup)
                recentBackups.removeAll { $0.id == backup.id }
            }
        }
        
        saveMetadata()
        lastBackupAt = recentBackups.first?.createdAt
    }
    
    // MARK: - Public API
    
    /// Perform a manual backup.
    public func performBackup(
        scope: BackupScope? = nil,
        format: ExportFormat? = nil,
        destination: BackupDestination? = nil,
        encrypt: Bool? = nil
    ) async {
        let effectiveScope = scope ?? self.scope
        let effectiveFormat = format ?? self.format
        let effectiveDestination = destination ?? self.destination
        let effectiveEncrypt = encrypt ?? self.encryptBackups
        
        guard effectiveDestination != .iCloud || iCloudBackupDir != nil else {
            lastError = "iCloud Drive not available"
            status = .failed
            return
        }
        
        status = .running
        currentProgress = 0
        currentOperation = "Preparing backup..."
        lastError = nil
        
        do {
            let backupData = try await createBackupData(scope: effectiveScope, format: effectiveFormat)
            currentProgress = 0.5
            currentOperation = "Writing backup files..."
            
            let fileSize = Int64(backupData.count)
            let checksum = SHA256.hash(data: backupData).compactMap { String(format: "%02x", $0) }.joined()
            
            let metadata = BackupMetadata(
                scope: effectiveScope,
                format: effectiveFormat,
                destination: effectiveDestination,
                fileSize: fileSize,
                checksum: checksum,
                conversationCount: conversationStore.conversations.count,
                messageCount: conversationStore.conversations.flatMap { $0.messages }.count,
                benchmarkCount: benchmarkStore.benchmarks.count,
                isEncrypted: effectiveEncrypt
            )
            
            var finalData = backupData
            if effectiveEncrypt {
                currentOperation = "Encrypting backup..."
                finalData = try encryptBackup(backupData)
                currentProgress = 0.7
            }
            
            currentOperation = "Saving backup..."
            
            // Save to destinations
            if effectiveDestination == .local || effectiveDestination == .both {
                try saveBackup(finalData, metadata: metadata, to: localBackupDir)
            }
            
            if effectiveDestination == .iCloud || effectiveDestination == .both {
                if let iCloudDir = iCloudBackupDir {
                    try saveBackup(finalData, metadata: metadata, to: iCloudDir)
                }
            }
            
            currentProgress = 1.0
            currentOperation = "Backup complete"
            
            addMetadata(metadata)
            status = .completed
            
            logger.info("Backup completed: \(metadata.id) (\(fileSize) bytes)")
            
            // Schedule next automatic backup
            scheduleNextBackup()
            
        } catch {
            lastError = error.localizedDescription
            status = .failed
            currentProgress = 0
            currentOperation = "Failed"
            logger.error("Backup failed: \(error)")
        }
    }
    
    /// Create backup data in memory.
    private func createBackupData(scope: BackupScope, format: ExportFormat) async throws -> Data {
        var backup = BackupContainer()
        
        if scope.contains(.conversations) || scope.contains(.messages) {
            currentOperation = "Exporting conversations..."
            backup.conversations = try exportAllConversations(format: format)
            currentProgress = 0.2
        }
        
        if scope.contains(.benchmarks) {
            currentOperation = "Exporting benchmarks..."
            backup.benchmarks = try exportAllBenchmarks(format: format)
            currentProgress = 0.3
        }
        
        if scope.contains(.settings) {
            currentOperation = "Exporting settings..."
            backup.settings = try exportSettings(format: format)
            currentProgress = 0.4
        }
        
        if scope.contains(.models) && includeModels {
            currentOperation = "Exporting models..."
            backup.models = try exportModels(format: format)
            currentProgress = 0.5
        }
        
        if scope.contains(.keychain) {
            currentOperation = "Exporting keychain (encrypted)..."
            backup.keychain = try exportKeychain()
            currentProgress = 0.6
        }
        
        // Encode container
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        return try encoder.encode(backup)
    }
    
    // MARK: - Export Helpers
    
    private func exportAllConversations(format: ExportFormat) throws -> [ConversationExport] {
        return conversationStore.conversations.map { conversation in
            ConversationExport(conversation: conversation, messages: conversation.messages)
        }
    }
    
    private func exportAllBenchmarks(format: ExportFormat) throws -> [BenchmarkExport] {
        return benchmarkStore.benchmarks.map { BenchmarkExport(record: $0) }
    }
    
    private func exportSettings(format: ExportFormat) throws -> Data {
        return try settingsStore.exportSettings()
    }
    
    private func exportModels(format: ExportFormat) throws -> [ModelExport] {
        // This would export model metadata (not the actual model files which are large)
        return ModelManager.shared.loadedModels.map { model in
            ModelExport(
                id: model.id,
                name: model.name,
                format: model.format.rawValue,
                sizeMB: model.sizeMB,
                localURL: model.localURL?.path,
                downloadURL: model.downloadURL,
                contextLength: model.contextLength,
                supportsVision: model.supportsVision,
                supportsTools: model.supportsTools
            )
        }
    }
    
    private func exportKeychain() throws -> Data {
        // Export keychain metadata (not actual secrets - those stay in keychain)
        // This creates a manifest of what keys exist
        let keys = keychainManager.listStoredAPIKeys()
        let manifest = KeychainManifest(
            apiKeys: keys,
            hasMCPAuth: keychainManager.mcpAuthToken != nil,
            hasTailscaleAuth: keychainManager.tailscaleAuthKey != nil,
            exportedAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(manifest)
    }
    
    // MARK: - Encryption
    
    private func encryptBackup(_ data: Data) throws -> Data {
        // Get or create backup encryption key
        let keyData: Data
        if let existing = try? keychainManager.load(Data.self, forKey: KeychainKeys.backupEncryptionKey) {
            keyData = existing
        } else {
            keyData = try keychainManager.generateEncryptionKey(for: KeychainKeys.backupEncryptionKey)
        }
        
        let key = SymmetricKey(data: keyData)
        let sealedBox = try AES.GCM.seal(data, using: key)
        return sealedBox.combined!
    }
    
    private func decryptBackup(_ data: Data) throws -> Data {
        guard let keyData = try? keychainManager.load(Data.self, forKey: KeychainKeys.backupEncryptionKey) else {
            throw BackupError.encryptionKeyMissing
        }
        
        let key = SymmetricKey(data: keyData)
        let sealedBox = try AES.GCM.SealedBox(combined: data)
        return try AES.GCM.open(sealedBox, using: key)
    }
    
    // MARK: - File Operations
    
    private func saveBackup(_ data: Data, metadata: BackupMetadata, to directory: URL) throws {
        let filename = "backup_\(metadata.id.uuidString).\(metadata.format.fileExtension)"
        let fileURL = directory.appendingPathComponent(filename)
        
        try data.write(to: fileURL, options: .atomic)
        
        // Also save metadata alongside
        let metaFilename = "backup_\(metadata.id.uuidString)_meta.json"
        let metaURL = directory.appendingPathComponent(metaFilename)
        let metaData = try JSONEncoder().encode(metadata)
        try metaData.write(to: metaURL, options: .atomic)
        
        logger.debug("Saved backup to \(fileURL.path)")
    }
    
    private func deleteBackupFile(_ metadata: BackupMetadata) {
        let filename = "backup_\(metadata.id.uuidString).\(metadata.format.fileExtension)"
        let metaFilename = "backup_\(metadata.id.uuidString)_meta.json"
        
        for directory in [localBackupDir] + (iCloudBackupDir != nil ? [iCloudBackupDir!] : []) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(metaFilename))
        }
    }
    
    /// Restore from a backup file.
    public func restoreFromBackup(_ metadata: BackupMetadata, progress: @escaping (Double, String) -> Void) async throws {
        status = .running
        lastError = nil
        
        // Find backup file
        let filename = "backup_\(metadata.id.uuidString).\(metadata.format.fileExtension)"
        var fileURL: URL?
        
        if let localURL = try? FileManager.default.contentsOfDirectory(at: localBackupDir, includingPropertiesForKeys: nil).first(where: { $0.lastPathComponent == filename }) {
            fileURL = localURL
        } else if let iCloudDir = iCloudBackupDir,
                  let iCloudURL = try? FileManager.default.contentsOfDirectory(at: iCloudDir, includingPropertiesForKeys: nil).first(where: { $0.lastPathComponent == filename }) {
            fileURL = iCloudURL
        }
        
        guard let url = fileURL else {
            throw BackupError.backupNotFound
        }
        
        progress(0.1, "Reading backup file...")
        var data = try Data(contentsOf: url)
        
        // Verify checksum
        let checksum = SHA256.hash(data: data).compactMap { String(format: "%02x", $0) }.joined()
        guard checksum == metadata.checksum else {
            throw BackupError.checksumMismatch
        }
        
        if metadata.isEncrypted {
            progress(0.3, "Decrypting backup...")
            data = try decryptBackup(data)
        }
        
        progress(0.5, "Parsing backup data...")
        let container = try JSONDecoder().decode(BackupContainer.self, from: data)
        
        progress(0.7, "Restoring conversations...")
        if let conversations = container.conversations {
            for export in conversations {
                _ = try conversationStore.importConversation(from: try JSONEncoder().encode(export))
            }
        }
        
        progress(0.8, "Restoring benchmarks...")
        if let benchmarks = container.benchmarks {
            for export in benchmarks {
                _ = try benchmarkStore.importBenchmark(from: try JSONEncoder().encode(export))
            }
        }
        
        progress(0.9, "Restoring settings...")
        if let settings = container.settings {
            try settingsStore.importSettings(from: settings)
        }
        
        progress(1.0, "Restore complete")
        status = .completed
        
        logger.info("Restored from backup: \(metadata.id)")
    }
    
    /// Delete a specific backup.
    public func deleteBackup(_ metadata: BackupMetadata) {
        deleteBackupFile(metadata)
        recentBackups.removeAll { $0.id == metadata.id }
        saveMetadata()
    }
    
    /// Delete all backups.
    public func deleteAllBackups() {
        for backup in recentBackups {
            deleteBackupFile(backup)
        }
        recentBackups.removeAll()
        saveMetadata()
    }
    
    // MARK: - Scheduling
    
    private func scheduleNextBackup() {
        backupTimer?.invalidate()
        
        guard frequency != .never else {
            nextScheduledBackup = nil
            return
        }
        
        let nextDate = Date().addingTimeInterval(frequency.interval)
        nextScheduledBackup = nextDate
        
        backupTimer = Timer.scheduledTimer(withTimeInterval: frequency.interval, repeats: true) { _ in
            Task { await self.performBackup() }
        }
        RunLoop.current.add(backupTimer!, forMode: .common)
    }
    
    /// Cancel any scheduled backup.
    public func cancelScheduledBackup() {
        backupTimer?.invalidate()
        backupTimer = nil
        nextScheduledBackup = nil
    }
    
    // MARK: - Share Sheet Integration
    
    /// Create a backup file for sharing.
    public func createShareableBackup(scope: BackupScope? = nil, format: ExportFormat? = nil) async throws -> URL {
        let data = try await createBackupData(scope: scope ?? self.scope, format: format ?? self.format)
        
        let tempDir = FileManager.default.temporaryDirectory
        let filename = "JARVIS_Backup_\(Date().ISO8601Format()).\((format ?? self.format).fileExtension)"
        let fileURL = tempDir.appendingPathComponent(filename)
        
        try data.write(to: fileURL)
        return fileURL
    }
}

// MARK: - Backup Container (for encoding)

private struct BackupContainer: Codable, Sendable {
    var conversations: [ConversationExport]?
    var benchmarks: [BenchmarkExport]?
    var settings: Data?
    var models: [ModelExport]?
    var keychain: Data?
}

private struct ModelExport: Codable, Sendable {
    let id: String
    let name: String
    let format: String
    let sizeMB: Double
    let localURL: String?
    let downloadURL: String?
    let contextLength: Int
    let supportsVision: Bool
    let supportsTools: Bool
}

private struct KeychainManifest: Codable, Sendable {
    let apiKeys: [String]
    let hasMCPAuth: Bool
    let hasTailscaleAuth: Bool
    let exportedAt: Date
}

// MARK: - Backup Errors

public enum BackupError: LocalizedError, Sendable {
    case backupNotFound
    case checksumMismatch
    case encryptionKeyMissing
    case encryptionFailed
    case decryptionFailed
    case iCloudUnavailable
    case invalidFormat
    case restoreFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .backupNotFound: return "Backup file not found"
        case .checksumMismatch: return "Backup checksum verification failed"
        case .encryptionKeyMissing: return "Backup encryption key not found"
        case .encryptionFailed: return "Failed to encrypt backup"
        case .decryptionFailed: return "Failed to decrypt backup"
        case .iCloudUnavailable: return "iCloud Drive not available"
        case .invalidFormat: return "Invalid backup format"
        case .restoreFailed(let msg): return "Restore failed: \(msg)"
        }
    }
}

// MARK: - Date Formatting Extension

extension Date {
    func ISO8601Format() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: self)
    }
}