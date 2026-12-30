//
//  JARVISBackgroundScheduler.swift
//  JARVISApp
//
//  Persistent task queue with iOS BGTaskScheduler integration.
//  iOS decides when refresh/processing tasks run; this is not a 24/7 daemon.
//

import Foundation
import BackgroundTasks

public struct BackgroundTask: Codable, Sendable, Identifiable {
    public let id: String
    public let type: TaskType
    public let payload: [String: AnyCodable]
    public var scheduledAt: Date
    public let deadline: Date?
    public let maxRetries: Int
    public var retryCount: Int
    public var status: TaskStatus
    public let createdAt: Date
    public var completedAt: Date?
    public var result: String?
    public var error: String?

    public enum TaskType: String, Codable, Sendable, CaseIterable {
        case memorySync = "memory_sync"
        case modelUpdate = "model_update"
        case diagnostics = "diagnostics"
        case remoteTask = "remote_task"
        case notificationCheck = "notification_check"
        case dataPrune = "data_prune"
        case healthCheck = "health_check"
    }

    public enum TaskStatus: String, Codable, Sendable, CaseIterable {
        case pending = "pending"
        case scheduled = "scheduled"
        case running = "running"
        case completed = "completed"
        case failed = "failed"
        case cancelled = "cancelled"
        case retrying = "retrying"
    }

    public init(id: String = UUID().uuidString, type: TaskType, payload: [String: AnyCodable] = [:],
                scheduledAt: Date = Date(), deadline: Date? = nil,
                maxRetries: Int = 3, retryCount: Int = 0,
                status: TaskStatus = .pending, createdAt: Date = Date(),
                completedAt: Date? = nil, result: String? = nil, error: String? = nil) {
        self.id = id
        self.type = type
        self.payload = payload
        self.scheduledAt = scheduledAt
        self.deadline = deadline
        self.maxRetries = maxRetries
        self.retryCount = retryCount
        self.status = status
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.result = result
        self.error = error
    }
}

@MainActor
public final class JARVISBackgroundScheduler: ObservableObject, Sendable {
    public static let shared = JARVISBackgroundScheduler()
    public static let refreshIdentifier = "com.sanju.jarvis.agi.refresh"
    public static let processingIdentifier = "com.sanju.jarvis.agi.processing"

    @Published public var tasks: [BackgroundTask] = []
    @Published public var isProcessing = false
    @Published public var lastRunAt: Date?
    @Published public var lastBackgroundRunAt: Date?
    @Published public var lastBackgroundError: String?

    private let tasksURL: URL
    private let legacyTasksURL: URL
    private let vaultPurpose = "background-task-queue"
    private var hasLoadedPersistedTasks = false
    private var vaultReadFailed = false
    private var isProcessingQueue = false
    private var backgroundWorkTask: Task<Void, Never>?

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        tasksURL = docs.appendingPathComponent("background_tasks.vault", isDirectory: false)
        legacyTasksURL = docs.appendingPathComponent("background_tasks.json", isDirectory: false)
        loadTasks()
        registerBackgroundTasks()
    }

    // MARK: - Scheduling

    @discardableResult
    public func schedule(_ type: BackgroundTask.TaskType,
                         payload: [String: AnyCodable] = [:],
                         scheduledAt: Date = Date(),
                         deadline: Date? = nil,
                         maxRetries: Int = 3) -> String {
        let task = BackgroundTask(type: type, payload: payload, scheduledAt: scheduledAt,
                                  deadline: deadline, maxRetries: maxRetries)
        tasks.append(task)
        saveTasks()
        scheduleBackgroundWork()
        return task.id
    }

    /// Add a recurring seed task only when no active copy already exists.
    public func ensureRecurringTask(_ type: BackgroundTask.TaskType, scheduledAt: Date) {
        let exists = tasks.contains { task in
            guard task.type == type else { return false }
            return task.status == .pending || task.status == .scheduled ||
                   task.status == .running || task.status == .retrying
        }
        guard !exists else { return }
        _ = schedule(type, scheduledAt: scheduledAt)
    }

    /// Requests background opportunities; iOS chooses the actual execution time.
    public func scheduleBackgroundWork() {
        scheduleAppRefresh()
        scheduleProcessing()
    }

    private func scheduleAppRefresh() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshIdentifier)
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            lastBackgroundError = "Refresh scheduling failed: \(error.localizedDescription)"
        }
    }

    private func scheduleProcessing() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.processingIdentifier)
        let request = BGProcessingTaskRequest(identifier: Self.processingIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(30 * 60)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            lastBackgroundError = "Processing scheduling failed: \(error.localizedDescription)"
        }
    }

    private func registerBackgroundTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshIdentifier, using: nil) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor [weak self] in
                self?.handleBackgroundTask(refreshTask)
            }
        }

        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.processingIdentifier, using: nil) { [weak self] task in
            guard let processingTask = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            Task { @MainActor [weak self] in
                self?.handleBackgroundTask(processingTask)
            }
        }
    }

    private func handleBackgroundTask(_ task: BGTask) {
        task.expirationHandler = { [weak self] in
            Task { @MainActor [weak self] in
                self?.backgroundWorkTask?.cancel()
            }
        }

        backgroundWorkTask = Task { @MainActor in
            await self.processPendingTasks()
            let succeeded = !Task.isCancelled
            self.lastBackgroundRunAt = Date()
            task.setTaskCompleted(success: succeeded)
            self.scheduleBackgroundWork()
        }
    }

    // MARK: - Task Queue

    public func cancelTask(_ id: String) {
        if let index = tasks.firstIndex(where: { $0.id == id }) {
            tasks[index].status = .cancelled
            saveTasks()
        }
    }

    public var pendingTasks: [BackgroundTask] {
        tasks.filter { task in
            let isQueued = task.status == .pending || task.status == .scheduled || task.status == .retrying
            return isQueued && task.scheduledAt <= Date()
        }.sorted { $0.scheduledAt < $1.scheduledAt }
    }

    public var retryableTasks: [BackgroundTask] {
        tasks.filter { $0.status == .failed && $0.retryCount < $0.maxRetries }
            .sorted { $0.createdAt < $1.createdAt }
    }

    public var allTasks: [BackgroundTask] {
        tasks.sorted { $0.createdAt > $1.createdAt }
    }

    public func completeTask(_ id: String, result: String? = nil) {
        if let index = tasks.firstIndex(where: { $0.id == id }) {
            tasks[index].status = .completed
            tasks[index].completedAt = Date()
            tasks[index].result = result
            tasks[index].error = nil
            saveTasks()
        }
    }

    public func failTask(_ id: String, error: String) {
        if let index = tasks.firstIndex(where: { $0.id == id }) {
            tasks[index].retryCount += 1
            tasks[index].error = error
            if tasks[index].retryCount >= tasks[index].maxRetries {
                tasks[index].status = .failed
                tasks[index].completedAt = Date()
            } else {
                tasks[index].status = .retrying
                tasks[index].scheduledAt = Date().addingTimeInterval(pow(2.0, Double(tasks[index].retryCount)) * 60.0)
            }
            saveTasks()
        }
    }

    public func processPendingTasks() async {
        if !hasLoadedPersistedTasks {
            loadTasks()
        }
        guard hasLoadedPersistedTasks else {
            lastBackgroundError = "Encrypted task queue is unavailable; background work was not started."
            return
        }
        guard !isProcessingQueue else { return }
        isProcessingQueue = true
        isProcessing = true
        lastRunAt = Date()
        defer {
            isProcessingQueue = false
            isProcessing = false
        }

        let tasksToProcess = pendingTasks + retryableTasks
        for task in tasksToProcess {
            guard !Task.isCancelled else { return }

            if let deadline = task.deadline, deadline < Date() {
                failTask(task.id, error: "Task expired before execution.")
                continue
            }
            if let index = tasks.firstIndex(where: { $0.id == task.id }) {
                tasks[index].status = .running
                saveTasks()
            }

            switch await executeTask(task) {
            case .success(let output):
                completeTask(task.id, result: output)
            case .failure(let error):
                failTask(task.id, error: error)
            }
        }
    }

    private enum TaskResult {
        case success(String?)
        case failure(String)
    }

    private func executeTask(_ task: BackgroundTask) async -> TaskResult {
        switch task.type {
        case .memorySync:
            return await syncMemoryWithBackend()
        case .modelUpdate:
            return .failure("Model catalogue endpoint is not configured; no update was claimed.")
        case .diagnostics:
            return await runDeviceDiagnostics()
        case .remoteTask:
            return await executeRemoteTask(task.payload)
        case .notificationCheck:
            return .failure("No backend notification feed is configured.")
        case .dataPrune:
            return await pruneOldData()
        case .healthCheck:
            return await performHealthCheck()
        }
    }

    // MARK: - Real Task Implementations

    private func syncMemoryWithBackend() async -> TaskResult {
        guard MCPClient.shared.isConnected else {
            return .failure("JARVIS MCP is disconnected.")
        }
        do {
            let conversations = MemoryManager.shared.allConversations
            let data = try JSONEncoder().encode(conversations)
            guard let json = String(data: data, encoding: .utf8) else {
                return .failure("Could not encode local memory.")
            }
            let result = await MCPClient.shared.callTool("write_workspace_file", arguments: [
                "name": AnyCodable("sync/iphone/conversations.json"),
                "content": AnyCodable(json)
            ])
            return result.success ? .success("Synced \(conversations.count) conversations.")
                                 : .failure(result.error ?? "Memory sync failed.")
        } catch {
            return .failure("Memory sync error: \(error.localizedDescription)")
        }
    }

    private func runDeviceDiagnostics() async -> TaskResult {
        let report = await InferenceManager.shared.runDiagnostics()
        return .success("Diagnostics captured at \(report.timestamp.formatted()).")
    }

    private func executeRemoteTask(_ payload: [String: AnyCodable]) async -> TaskResult {
        guard MCPClient.shared.isConnected else {
            return .failure("JARVIS MCP is disconnected.")
        }
        guard let topic = payload["topic"]?.value as? String,
              !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure("Remote task requires a non-empty topic payload.")
        }

        var input = ToolInput()
        input.parameters["topic"] = AnyCodable(topic)
        input.parameters["priority"] = payload["priority"] ?? AnyCodable("P2")
        input.parameters["maxAgents"] = payload["maxAgents"] ?? AnyCodable(3)
        let result = await JARVISToolManager.shared.execute(
            toolId: StartResearchMissionTool.toolId,
            input: input
        )
        guard result.success else {
            return .failure(result.error ?? "Research mission request failed.")
        }
        let missionId = result.output?.result["missionId"]?.value as? String ?? "accepted"
        return .success("Research mission accepted: \(missionId)")
    }

    private func pruneOldData() async -> TaskResult {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 60 * 60)
        let originalCount = tasks.count
        tasks.removeAll { task in
            let terminal = task.status == .completed || task.status == .failed || task.status == .cancelled
            return terminal && (task.completedAt ?? task.createdAt) < cutoff
        }
        let removed = originalCount - tasks.count
        saveTasks()
        return .success("Removed \(removed) terminal tasks older than 30 days.")
    }

    private func performHealthCheck() async -> TaskResult {
        if !MCPClient.shared.isConnected {
            await MCPClient.shared.connectToJarvisMCP(token: MCPKeychain.load())
        }
        guard MCPClient.shared.isConnected else {
            return .failure(MCPClient.shared.lastError ?? "JARVIS MCP health check failed.")
        }
        return .success("JARVIS MCP connected; \(MCPClient.shared.availableTools.count) tools discovered.")
    }

    // MARK: - Persistence

    private func saveTasks() {
        guard hasLoadedPersistedTasks, !vaultReadFailed else {
            lastBackgroundError = "Task queue save blocked until the existing encrypted or legacy queue is safely loaded."
            return
        }
        do {
            let data = try JSONEncoder().encode(tasks)
            try JARVISLocalVault.write(data, to: tasksURL, purpose: vaultPurpose)
            lastBackgroundError = nil
        } catch {
            lastBackgroundError = "Encrypted task queue save failed: \(error.localizedDescription)"
        }
    }

    private func loadTasks() {
        if FileManager.default.fileExists(atPath: tasksURL.path) {
            do {
                let data = try JARVISLocalVault.read(from: tasksURL, purpose: vaultPurpose)
                tasks = try JSONDecoder().decode([BackgroundTask].self, from: data)
                vaultReadFailed = false
                hasLoadedPersistedTasks = true
                // Finish cleanup if an earlier migration was interrupted after vault write.
                if FileManager.default.fileExists(atPath: legacyTasksURL.path) {
                    try? FileManager.default.removeItem(at: legacyTasksURL)
                }
            } catch {
                // Keep the vault intact and block writes until its original key is available.
                vaultReadFailed = true
                lastBackgroundError = "Encrypted task queue could not be opened: \(error.localizedDescription)"
                hasLoadedPersistedTasks = false
            }
            return
        }

        guard let legacyData = try? Data(contentsOf: legacyTasksURL),
              let decoded = try? JSONDecoder().decode([BackgroundTask].self, from: legacyData) else {
            if FileManager.default.fileExists(atPath: legacyTasksURL.path) {
                vaultReadFailed = true
                lastBackgroundError = "Legacy task queue could not be decoded; original file was preserved."
                hasLoadedPersistedTasks = false
            } else {
                hasLoadedPersistedTasks = true
            }
            return
        }

        tasks = decoded
        // Temporarily mark the validated legacy queue as loaded so saveTasks()
        // can write the first encrypted version. Processing is only resumed
        // after the encrypted envelope passes read-back verification below.
        hasLoadedPersistedTasks = true
        saveTasks()
        guard FileManager.default.fileExists(atPath: tasksURL.path),
              let verification = try? JARVISLocalVault.read(from: tasksURL, purpose: vaultPurpose),
              (try? JSONDecoder().decode([BackgroundTask].self, from: verification)) != nil else {
            vaultReadFailed = FileManager.default.fileExists(atPath: tasksURL.path)
            lastBackgroundError = "Task queue migration failed; original JSON was preserved."
            hasLoadedPersistedTasks = false
            return
        }

        do {
            try FileManager.default.removeItem(at: legacyTasksURL)
            hasLoadedPersistedTasks = true
        } catch {
            lastBackgroundError = "Encrypted task queue is active, but legacy JSON cleanup failed: \(error.localizedDescription)"
            hasLoadedPersistedTasks = true
        }
    }

    public func clearCompletedTasks() {
        tasks.removeAll { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }
        saveTasks()
    }
}
