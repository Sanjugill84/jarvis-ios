import Foundation
import ActivityKit

/// Live Activity manager for JARVIS
@MainActor
final class LiveActivityManager: ObservableObject {
    static let shared = LiveActivityManager()

    @Published var activeActivities: [Activity<JARVISLiveActivityAttributes>] = []

    // Display settings (read from UserDefaults)
    var showTokenCount: Bool {
        UserDefaults.standard.object(forKey: "liveActivity.showTokenCount") as? Bool ?? true
    }
    
    var showTokensPerSecond: Bool {
        UserDefaults.standard.object(forKey: "liveActivity.showTokensPerSecond") as? Bool ?? true
    }
    
    var showProgressBar: Bool {
        UserDefaults.standard.object(forKey: "liveActivity.showProgressBar") as? Bool ?? true
    }
    
    var showOrb: Bool {
        UserDefaults.standard.object(forKey: "liveActivity.showOrb") as? Bool ?? true
    }
    
    var activityStyle: String {
        UserDefaults.standard.string(forKey: "liveActivity.style") ?? "compact"
    }

    private init() {}

    func initialize() {
        // Clean up stale activities on launch
        Task {
            await cleanupStaleActivities()
        }
    }

    /// Start a new inference live activity
    func startInferenceActivity(sessionId: String, modelName: String) async {
        let attributes = JARVISLiveActivityAttributes(
            sessionId: sessionId,
            startTime: Date()
        )
        
        let initialState = JARVISLiveActivityAttributes.ContentState(
            status: "Initializing...",
            progress: 0.0,
            modelName: modelName
        )

        do {
            let activity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: Date().addingTimeInterval(3600)),
                pushType: nil
            )
            activeActivities.append(activity)
        } catch {
            print("LiveActivityManager: Failed to start activity: \(error)")
        }
    }

    /// Update the live activity progress
    func updateProgress(sessionId: String, status: String, progress: Double) async {
        guard let activity = activeActivities.first(where: { $0.attributes.sessionId == sessionId }) else { return }

        let updatedState = JARVISLiveActivityAttributes.ContentState(
            status: status,
            progress: progress,
            modelName: activity.content.state.modelName
        )

        await activity.update(.init(state: updatedState, staleDate: Date().addingTimeInterval(3600)))
    }

    /// End the live activity
    func endActivity(sessionId: String, finalStatus: String = "Completed") async {
        guard let activity = activeActivities.first(where: { $0.attributes.sessionId == sessionId }) else { return }

        let finalState = JARVISLiveActivityAttributes.ContentState(
            status: finalStatus,
            progress: 1.0,
            modelName: activity.content.state.modelName
        )

        await activity.end(.init(state: finalState, staleDate: Date()), dismissalPolicy: .immediate)
        activeActivities.removeAll { $0.attributes.sessionId == sessionId }
    }

    /// Clean up stale activities
    private func cleanupStaleActivities() async {
        for activity in Activity<JARVISLiveActivityAttributes>.activities {
            if activity.activityState == .stale || activity.activityState == .ended {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        activeActivities = Activity<JARVISLiveActivityAttributes>.activities
    }
}

// MARK: - Live Activity Attributes

struct JARVISLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var status: String
        var progress: Double
        var modelName: String?
    }

    public var sessionId: String
    public var startTime: Date
}