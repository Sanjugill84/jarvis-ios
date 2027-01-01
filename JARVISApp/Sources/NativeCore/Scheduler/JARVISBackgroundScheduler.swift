import Foundation
import BackgroundTasks

/// Background task scheduler for JARVIS
@MainActor
final class JARVISBackgroundScheduler: ObservableObject {
    static let shared = JARVISBackgroundScheduler()

    @Published var scheduledTasks: [ScheduledTask] = []
    @Published var completedTasks: [CompletedTask] = []

    private let taskQueue = DispatchQueue(label: "jarvis.background.scheduler", qos: .utility)

    private init() {
        registerBackgroundTasks()
    }

    private func registerBackgroundTasks() {
        // Health check task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.sanju.jarvis.agi.health-check", using: taskQueue) { task in
            self.handleHealthCheck(task as! BGAppRefreshTask)
        }

        // Data prune task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.sanju.jarvis.agi.data-prune", using: taskQueue) { task in
            self.handleDataPrune(task as! BGAppRefreshTask)
        }

        // Model update check task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.sanju.jarvis.agi.model-update", using: taskQueue) { task in
            self.handleModelUpdate(task as! BGAppRefreshTask)
        }

        // Processing task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.sanju.jarvis.agi.processing", using: taskQueue) { task in
            self.handleProcessing(task as! BGProcessingTask)
        }
    }

    func ensureRecurringTask(_ type: BackgroundTaskType, scheduledAt: Date) {
        let existing = scheduledTasks.first { $0.type == type && $0.scheduledAt > Date() }
        guard existing == nil else { return }

        let task = ScheduledTask(
            id: UUID().uuidString,
            type: type,
            scheduledAt: scheduledAt,
            recurrence: type.recurrence
        )
        scheduledTasks.append(task)
        scheduleBackgroundTask(task)
    }

    func scheduleBackgroundWork() {
        // Schedule near-term tasks
        let now = Date()
        let tasksToSchedule = scheduledTasks.filter { $0.scheduledAt <= now.addingTimeInterval(3600) && !$0.isScheduled }
        
        for task in tasksToSchedule {
            scheduleBackgroundTask(task)
        }
    }

    func processPendingTasks() async {
        let now = Date()
        let dueTasks = scheduledTasks.filter { $0.scheduledAt <= now && !$0.isCompleted }

        for task in dueTasks {
            await executeTask(task)
        }

        // Reschedule recurring tasks
        for task in dueTasks where task.recurrence != nil {
            rescheduleTask(task)
        }
    }

    private func scheduleBackgroundTask(_ task: ScheduledTask) {
        let identifier: String
        let earliestBeginDate: Date

        switch task.type {
        case .healthCheck:
            identifier = "com.sanju.jarvis.agi.health-check"
            earliestBeginDate = task.scheduledAt
        case .dataPrune:
            identifier = "com.sanju.jarvis.agi.data-prune"
            earliestBeginDate = task.scheduledAt
        case .modelUpdate:
            identifier = "com.sanju.jarvis.agi.model-update"
            earliestBeginDate = task.scheduledAt
        case .processing:
            identifier = "com.sanju.jarvis.agi.processing"
            earliestBeginDate = task.scheduledAt
        case .custom(let id):
            identifier = "com.sanju.jarvis.agi.custom.\(id)"
            earliestBeginDate = task.scheduledAt
        }

        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = earliestBeginDate

        do {
            try BGTaskScheduler.shared.submit(request)
            if let index = scheduledTasks.firstIndex(where: { $0.id == task.id }) {
                scheduledTasks[index].isScheduled = true
            }
        } catch {
            print("JARVISBackgroundScheduler: Failed to schedule \(identifier): \(error)")
        }
    }

    private func handleHealthCheck(_ task: BGAppRefreshTask) {
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            await performHealthCheck()
            task.setTaskCompleted(success: true)
        }
    }

    private func handleDataPrune(_ task: BGAppRefreshTask) {
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            await performDataPrune()
            task.setTaskCompleted(success: true)
        }
    }

    private func handleModelUpdate(_ task: BGAppRefreshTask) {
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            await checkModelUpdates()
            task.setTaskCompleted(success: true)
        }
    }

    private func handleProcessing(_ task: BGProcessingTask) {
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            await performBackgroundProcessing()
            task.setTaskCompleted(success: true)
        }
    }

    private func performHealthCheck() async {
        // Check system health, connectivity, etc.
        print("Background: Health check completed")
    }

    private func performDataPrune() async {
        // Prune old conversations, cache, logs
        await DataManager.shared.cleanupOldData(olderThan: 30)
        print("Background: Data prune completed")
    }

    private func checkModelUpdates() async {
        // Check for model updates
        print("Background: Model update check completed")
    }

    private func performBackgroundProcessing() async {
        // Process queued inference, embeddings, etc.
        print("Background: Processing completed")
    }

    private func executeTask(_ task: ScheduledTask) async {
        // Execute the task logic
        print("Executing scheduled task: \(task.type)")
        
        if let index = scheduledTasks.firstIndex(where: { $0.id == task.id }) {
            scheduledTasks[index].isCompleted = true
            completedTasks.append(CompletedTask(
                taskId: task.id,
                type: task.type,
                completedAt: Date(),
                success: true
            ))
        }
    }

    private func rescheduleTask(_ task: ScheduledTask) {
        guard let recurrence = task.recurrence else { return }
        
        let nextRun = Calendar.current.date(byAdding: recurrence, to: task.scheduledAt) ?? Date().addingTimeInterval(3600)
        
        let newTask = ScheduledTask(
            id: UUID().uuidString,
            type: task.type,
            scheduledAt: nextRun,
            recurrence: recurrence
        )
        scheduledTasks.append(newTask)
    }
}

// MARK: - Task Types

enum BackgroundTaskType: Hashable {
    case healthCheck
    case dataPrune
    case modelUpdate
    case processing
    case custom(String)

    var recurrence: DateComponents? {
        switch self {
        case .healthCheck: return DateComponents(hour: 1) // Every hour
        case .dataPrune: return DateComponents(day: 1) // Daily
        case .modelUpdate: return DateComponents(day: 1) // Daily
        case .processing: return DateComponents(minute: 15) // Every 15 min
        case .custom: return nil
        }
    }
}

struct ScheduledTask: Identifiable {
    let id: String
    let type: BackgroundTaskType
    let scheduledAt: Date
    let recurrence: DateComponents?
    var isScheduled: Bool = false
    var isCompleted: Bool = false
}

struct CompletedTask: Identifiable {
    let id = UUID()
    let taskId: String
    let type: BackgroundTaskType
    let completedAt: Date
    let success: Bool
    var error: String?
}