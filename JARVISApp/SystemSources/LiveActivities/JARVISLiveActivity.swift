import SwiftUI
import ActivityKit
import WidgetKit

/// JARVIS Live Activity for inference sessions
struct JARVISLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var status: String
        var progress: Double
        var modelName: String?
        var tokensPerSecond: Double?
        var latencyMs: Double?
        var startTime: Date
    }

    public var sessionId: String
    public var sessionType: SessionType

    public enum SessionType: String, Codable {
        case inference = "Inference"
        case download = "Model Download"
        case benchmark = "Benchmark"
        case voice = "Voice Session"
    }
}

/// Live Activity View
struct JARVISLiveActivityView: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>

    var body: some View {
        VStack(spacing: 12) {
            // Header
            HStack {
                Image(systemName: sessionIcon)
                    .font(.title2)
                    .foregroundColor(sessionColor)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.sessionType.rawValue)
                        .font(.headline)
                        .foregroundColor(.primary)
                    if let model = context.state.modelName {
                        Text(model)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // Progress ring
                ZStack {
                    Circle()
                        .stroke(Color.gray.opacity(0.3), lineWidth: 4)
                        .frame(width: 40, height: 40)
                    
                    Circle()
                        .trim(from: 0, to: context.state.progress)
                        .stroke(sessionColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 40, height: 40)
                        .rotationEffect(.degrees(-90))
                    
                    Text("\(Int(context.state.progress * 100))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                }
            }

            // Status
            Text(context.state.status)
                .font(.subheadline)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Metrics
            if let tps = context.state.tokensPerSecond, let latency = context.state.latencyMs {
                HStack(spacing: 20) {
                    MetricView(label: "Speed", value: "\(String(format: "%.1f", tps)) tok/s", icon: "speedometer")
                    MetricView(label: "Latency", value: "\(Int(latency))ms", icon: "timer")
                    MetricView(label: "Duration", value: durationString, icon: "clock")
                }
            } else {
                MetricView(label: "Elapsed", value: durationString, icon: "clock")
            }
        }
        .padding()
        .activityBackgroundTint(Color.black.opacity(0.9))
        .activitySystemActionForegroundColor(sessionColor)
    }

    private var sessionIcon: String {
        switch context.attributes.sessionType {
        case .inference: return "brain.head.profile"
        case .download: return "arrow.down.circle"
        case .benchmark: return "speedometer"
        case .voice: return "waveform"
        }
    }

    private var sessionColor: Color {
        switch context.attributes.sessionType {
        case .inference: return .cyan
        case .download: return .blue
        case .benchmark: return .green
        case .voice: return .red
        }
    }

    private var durationString: String {
        let elapsed = Date().timeIntervalSince(context.state.startTime)
        let minutes = Int(elapsed) / 60
        let seconds = Int(elapsed) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

struct MetricView: View {
    let label: String
    let value: String
    let icon: String

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundColor(.primary)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Lock Screen View
struct JARVISLiveActivityLockView: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: sessionIcon)
                .font(.title2)
                .foregroundColor(sessionColor)
                .frame(width: 40, height: 40)
                .background(sessionColor.opacity(0.2))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.sessionType.rawValue)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Text(context.state.status)
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                ProgressView(value: context.state.progress)
                    .tint(sessionColor)
            }

            Spacer()

            if let tps = context.state.tokensPerSecond {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(String(format: "%.1f", tps)) tok/s")
                        .font(.system(.title3, design: .monospaced).weight(.bold))
                        .foregroundColor(.primary)
                    Text("SPEED")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal)
    }

    private var sessionIcon: String {
        switch context.attributes.sessionType {
        case .inference: return "brain.head.profile"
        case .download: return "arrow.down.circle"
        case .benchmark: return "speedometer"
        case .voice: return "waveform"
        }
    }

    private var sessionColor: Color {
        switch context.attributes.sessionType {
        case .inference: return .cyan
        case .download: return .blue
        case .benchmark: return .green
        case .voice: return .red
        }
    }
}

/// Dynamic Island Views
struct JARVISLiveActivityDynamicIsland: View {
    let context: ActivityViewContext<JARVISLiveActivityAttributes>

    var body: some View {
        DynamicIsland {
            // Expanded
            DynamicIslandExpandedRegion(.leading) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(context.attributes.sessionType.rawValue, systemImage: sessionIcon)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(sessionColor)
                    Text(context.state.status)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            DynamicIslandExpandedRegion(.trailing) {
                if let tps = context.state.tokensPerSecond {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(String(format: "%.1f", tps)) tok/s")
                            .font(.caption.weight(.bold))
                        Text("SPEED")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            DynamicIslandExpandedRegion(.bottom) {
                ProgressView(value: context.state.progress)
                    .tint(sessionColor)
            }
        } compactLeading: {
            Image(systemName: sessionIcon)
                .foregroundColor(sessionColor)
        } compactTrailing: {
            if let tps = context.state.tokensPerSecond {
                Text("\(String(format: "%.0f", tps))")
                    .font(.caption.weight(.bold))
                    .foregroundColor(sessionColor)
            } else {
                Text("\(Int(context.state.progress * 100))%")
                    .font(.caption.weight(.bold))
            }
        } minimal: {
            Image(systemName: sessionIcon)
                .foregroundColor(sessionColor)
        }
        .keylineTint(sessionColor)
    }

    private var sessionIcon: String {
        switch context.attributes.sessionType {
        case .inference: return "brain.head.profile"
        case .download: return "arrow.down.circle"
        case .benchmark: return "speedometer"
        case .voice: return "waveform"
        }
    }

    private var sessionColor: Color {
        switch context.attributes.sessionType {
        case .inference: return .cyan
        case .download: return .blue
        case .benchmark: return .green
        case .voice: return .red
        }
    }
}

// MARK: - Live Activity Manager Extension

extension LiveActivityManager {
    func startInferenceActivity(sessionId: String, modelName: String) async {
        let attributes = JARVISLiveActivityAttributes(
            sessionId: sessionId,
            sessionType: .inference
        )
        
        let initialState = JARVISLiveActivityAttributes.ContentState(
            status: "Initializing...",
            progress: 0.0,
            modelName: modelName,
            tokensPerSecond: nil,
            latencyMs: nil,
            startTime: Date()
        )

        do {
            let activity = try Activity<JARVISLiveActivityAttributes>.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: Date().addingTimeInterval(3600)),
                pushType: nil
            )
            await MainActor.run {
                self.activeActivities.append(activity)
            }
        } catch {
            print("LiveActivityManager: Failed to start inference activity: \(error)")
        }
    }

    func updateInferenceActivity(sessionId: String, status: String, progress: Double, tokensPerSecond: Double? = nil, latencyMs: Double? = nil) async {
        guard let activity = activeActivities.first(where: { $0.attributes.sessionId == sessionId }) else { return }

        let updatedState = JARVISLiveActivityAttributes.ContentState(
            status: status,
            progress: progress,
            modelName: activity.content.state.modelName,
            tokensPerSecond: tokensPerSecond,
            latencyMs: latencyMs,
            startTime: activity.content.state.startTime
        )

        await activity.update(.init(state: updatedState, staleDate: Date().addingTimeInterval(3600)))
    }

    func endInferenceActivity(sessionId: String, finalStatus: String = "Completed") async {
        guard let activity = activeActivities.first(where: { $0.attributes.sessionId == sessionId }) else { return }

        let finalState = JARVISLiveActivityAttributes.ContentState(
            status: finalStatus,
            progress: 1.0,
            modelName: activity.content.state.modelName,
            tokensPerSecond: activity.content.state.tokensPerSecond,
            latencyMs: activity.content.state.latencyMs,
            startTime: activity.content.state.startTime
        )

        await activity.end(.init(state: finalState, staleDate: Date()), dismissalPolicy: .immediate)
        await MainActor.run {
            self.activeActivities.removeAll { $0.attributes.sessionId == sessionId }
        }
    }
}

// MARK: - Preview

#Preview("Dynamic Island", as: .dynamicIsland(.compact)) {
    JARVISLiveActivityAttributes.preview
} content: {
    JARVISLiveActivityAttributes.ContentState(
        status: "Generating...",
        progress: 0.65,
        modelName: "Qwen 3.5 3B",
        tokensPerSecond: 42.3,
        latencyMs: 85,
        startTime: Date().addingTimeInterval(-30)
    )
}

#Preview("Lock Screen", as: .lockScreen) {
    JARVISLiveActivityAttributes.preview
} content: {
    JARVISLiveActivityAttributes.ContentState(
        status: "Generating response...",
        progress: 0.45,
        modelName: "Qwen 3.5 3B",
        tokensPerSecond: 38.7,
        latencyMs: 92,
        startTime: Date().addingTimeInterval(-45)
    )
}