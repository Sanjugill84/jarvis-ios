//
//  SecureSyncEngine.swift
//  JARVISApp
//
//  JARVIS Native Core — Secure Synchronization Engine
//  Synchronizes memory, tasks, and state between iPhone and JARVIS backend.
//  Uses Tailscale/private authenticated connectivity.
//  Offline-first: works when server is unavailable, syncs on reconnection.
//

import Foundation

/// Sync status for a syncable entity.
public enum SyncStatus: String, Codable, Sendable {
    case synced = "synced"
    case pending = "pending"
    case conflict = "conflict"
    case error = "error"
}

/// A syncable change record.
public struct SyncChange: Codable, Sendable, Identifiable {
    public let id: String
    public let entityType: String      // "conversation", "memory", "task", "model"
    public let entityId: String
    public let operation: SyncOperation
    public let data: [String: AnyCodable]
    public let localTimestamp: Date
    public var serverTimestamp: Date?
    public var status: SyncStatus
    public var retryCount: Int
    public var error: String?

    public enum SyncOperation: String, Codable, Sendable {
        case create = "create"
        case update = "update"
        case delete = "delete"
    }

    public init(id: String = UUID().uuidString, entityType: String, entityId: String,
                operation: SyncOperation, data: [String: AnyCodable],
                localTimestamp: Date = Date(), serverTimestamp: Date? = nil,
                status: SyncStatus = .pending, retryCount: Int = 0, error: String? = nil) {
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
    }
}

/// Secure Sync Engine — synchronizes JARVIS data between iPhone and backend.
/// Local queue state is AES-GCM encrypted; transport is authenticated by MCP/Tailscale.
@MainActor
public final class SecureSyncEngine: ObservableObject, Sendable {
    public static let shared = SecureSyncEngine()

    @Published public var isSyncing = false
    @Published public var lastSyncAt: Date?
    @Published public var syncError: String?
    @Published public var pendingChanges: [SyncChange] = []
    @Published public var isConnectedToBackend = false

    private let changesURL: URL
    private let legacyChangesURL: URL
    private let vaultPurpose = "sync-queue"
    private var vaultReadFailed = false
    private let syncQueue = DispatchQueue(label: "com.jarvis.secure.sync", qos: .utility)
    private var isSyncingQueue = false

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.changesURL = docs.appendingPathComponent("sync_changes.vault", isDirectory: false)
        self.legacyChangesURL = docs.appendingPathComponent("sync_changes.json", isDirectory: false)
        loadChanges()
    }

    /// Register a local change that needs to be synced.
    public func registerChange(entityType: String, entityId: String,
                                operation: SyncChange.SyncOperation,
                                data: [String: AnyCodable]) {
        let change = SyncChange(entityType: entityType, entityId: entityId,
                                operation: operation, data: data)
        pendingChanges.append(change)
        saveChanges()
    }

    /// Get all pending (unsynced) changes.
    public var unsyncedChanges: [SyncChange] {
        return pendingChanges.filter { $0.status == .pending || $0.status == .error }
    }

    /// Sync all pending changes to the backend.
    public func syncAll() async {
        guard !isSyncingQueue else { return }
        isSyncingQueue = true
        isSyncing = true
        lastSyncAt = Date()

        defer {
            isSyncingQueue = false
            isSyncing = false
        }

        let changesToSync = unsyncedChanges
        guard !changesToSync.isEmpty else {
            syncError = nil
            return
        }

        syncError = nil

        for change in changesToSync {
            let result = await syncChange(change)
            switch result {
            case .success:
                markChangeSynced(change.id)
            case .failure(let error):
                markChangeError(change.id, error: error)
            }
        }

        lastSyncAt = Date()
    }

    /// Mark backend as connected/disconnected.
    public func setConnected(_ connected: Bool) {
        isConnectedToBackend = connected
        if connected {
            Task {
                await syncAll()
            }
        }
    }

    /// Get count of unsynced changes.
    public var unsyncedCount: Int {
        return unsyncedChanges.count
    }

    // MARK: - Private Sync Logic

    private func syncChange(_ change: SyncChange) async -> SyncResult {
        guard MCPClient.shared.isConnected else {
            return .failure("JARVIS MCP is not connected")
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let payloadData = try? encoder.encode(change),
              let payloadText = String(data: payloadData, encoding: .utf8) else {
            return .failure("Failed to encode sync change")
        }

        // Persist the change through the existing MCP workspace tool so the
        // backend needs no additional endpoint. Path stays inside the sandbox
        // enforced by jarvis-mcp's safe_path().
        let safeType = change.entityType.replacingOccurrences(of: "/", with: "_")
        let safeId = change.entityId.replacingOccurrences(of: "/", with: "_")
        let relativePath = "sync/\(safeType)/\(safeId).json"
        let result = await MCPClient.shared.callTool(
            "write_workspace_file",
            arguments: [
                "name": AnyCodable(relativePath),
                "content": AnyCodable(payloadText),
            ]
        )
        if result.success {
            return .success
        }
        return .failure(result.error ?? "Sync failed")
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

    private enum SyncResult {
        case success
        case failure(String)
    }

    // MARK: - Persistence

    private func saveChanges() {
        guard !vaultReadFailed else {
            syncError = "Sync queue save blocked to protect the unreadable encrypted vault."
            return
        }
        do {
            let data = try JSONEncoder().encode(pendingChanges)
            try JARVISLocalVault.write(data, to: changesURL, purpose: vaultPurpose)
            syncError = nil
        } catch {
            syncError = "Encrypted sync queue save failed: \(error.localizedDescription)"
        }
    }

    private func loadChanges() {
        if FileManager.default.fileExists(atPath: changesURL.path) {
            do {
                let data = try JARVISLocalVault.read(from: changesURL, purpose: vaultPurpose)
                pendingChanges = try JSONDecoder().decode([SyncChange].self, from: data)
                vaultReadFailed = false
                // Complete cleanup after an interrupted successful migration.
                if FileManager.default.fileExists(atPath: legacyChangesURL.path) {
                    do {
                        try FileManager.default.removeItem(at: legacyChangesURL)
                    } catch {
                        syncError = "Encrypted sync queue is active, but legacy JSON cleanup failed: \(error.localizedDescription)"
                    }
                }
            } catch {
                vaultReadFailed = true
                syncError = "Encrypted sync queue could not be opened: \(error.localizedDescription)"
            }
            return
        }

        guard let legacyData = try? Data(contentsOf: legacyChangesURL),
              let decoded = try? JSONDecoder().decode([SyncChange].self, from: legacyData) else {
            if FileManager.default.fileExists(atPath: legacyChangesURL.path) {
                vaultReadFailed = true
                syncError = "Legacy sync queue could not be decoded; original JSON was preserved."
            }
            return
        }

        pendingChanges = decoded
        saveChanges()
        guard FileManager.default.fileExists(atPath: changesURL.path),
              let verification = try? JARVISLocalVault.read(from: changesURL, purpose: vaultPurpose),
              (try? JSONDecoder().decode([SyncChange].self, from: verification)) != nil else {
            vaultReadFailed = FileManager.default.fileExists(atPath: changesURL.path)
            vaultReadFailed = FileManager.default.fileExists(atPath: changesURL.path)
            syncError = "Sync queue migration failed; the original JSON file was preserved."
            return
        }
        do {
            try FileManager.default.removeItem(at: legacyChangesURL)
        } catch {
            syncError = "Encrypted sync queue is active, but legacy JSON cleanup failed: \(error.localizedDescription)"
        }
    }

    /// Clear synced changes (keep pending/errors).
    public func clearSyncedChanges() {
        pendingChanges.removeAll { $0.status == .synced }
        saveChanges()
    }
}
