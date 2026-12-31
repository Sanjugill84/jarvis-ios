//
//  DownloadLiveActivity.swift
//  JARVISApp
//
//  Live Activity for background model downloads showing progress, speed, ETA.
//

import ActivityKit
import SwiftUI
import AppIntents

// MARK: - Live Activity Attributes

struct DownloadLiveActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var modelName: String
        var modelId: String
        var progress: Double // 0.0 to 1.0
        var bytesDownloaded: Int64
        var totalBytes: Int64
        var speedBytesPerSec: Int64
        var etaSeconds: Int
        var status: DownloadStatus
        var errorMessage: String?
    }

    enum DownloadStatus: String, Codable, CaseIterable, Sendable {
        case preparing = "preparing"
        case downloading = "downloading"
        case verifying = "verifying"
        case completing = "completing"
        case completed = "completed"
        case failed = "failed"
        case paused = "paused"
    }

    let downloadId: String
    let modelName: String
    let modelId: String
    let totalBytes: Int64
    let startTime: Date
    let source: String // "catalog" or "import"
}

// MARK: - Live Activity View

struct DownloadLiveActivityView: View {
    let context: ActivityViewContext<DownloadLiveActivityAttributes>

    var body: some View {
        let state = context.state
        let attributes = context.attributes

        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: statusIcon(for: state.status))
                    .foregroundColor(statusColor(for: state.status))
                    .symbolEffect(.pulse, options: .repeating, value: state.status == .downloading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Downloading Model")
                        .font(.headline.weight(.semibold))
                    Text(state.modelName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                // Status badge
                HStack(spacing: 4) {
                    Circle()
                        .fill(statusColor(for: state.status))
                        .frame(width: 6, height: 6)
                    Text(state.status.rawValue.capitalized)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)

            // Progress bar
            VStack(spacing: 6) {
                HStack {
                    Text("\(Int(state.progress * 100))%")
                        .font(.title3.weight(.bold).monospaced())
                        .foregroundColor(.primary)
                    Spacer()
                    Text("\(formatBytes(state.bytesDownloaded)) / \(formatBytes(state.totalBytes))")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.gray.opacity(0.2))
                            .frame(height: 10)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(progressGradient(for: state.status))
                            .frame(width: geo.size.width * CGFloat(state.progress), height: 10)
                            .animation(.easeInOut(duration: 0.3), value: state.progress)
                    }
                }
                .frame(height: 10)

                // Speed & ETA
                HStack(spacing: 16) {
                    Label("\(formatBytes(state.speedBytesPerSec))/s", systemImage: "speedometer")
                        .font(.caption.monospaced())
                        .foregroundColor(.teal)

                    Label(etaString(for: state), systemImage: "clock")
                        .font(.caption.monospaced())
                        .foregroundColor(.orange)

                    Spacer()

                    if state.status == .downloading {
                        Label("\(Int(state.progress * 100))%", systemImage: "arrow.down.circle")
                            .font(.caption.monospaced())
                            .foregroundColor(.cyan)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            // Source & timing
            HStack {
                Label(attributes.source == "catalog" ? "Model Catalog" : "File Import",
                      systemImage: attributes.source == "catalog" ? "square.grid.2x2" : "doc.badge.plus")
                    .font(.caption2)
                    .foregroundColor(.secondary)

                Spacer()

                Text("Elapsed: \(formatDuration(Date().timeIntervalSince(attributes.startTime)))")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            // Error display
            if let error = state.errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
        }
        .activityBackgroundTint(Color(UIColor.systemBackground))
        .activitySystemActionForegroundColor(Color.accentColor)
    }

    private func statusIcon(for status: ContentState.DownloadStatus) -> String {
        switch status {
        case .preparing: return "arrow.clockwise"
        case .downloading: return "arrow.down.circle.fill"
        case .verifying: return "checkmark.shield.fill"
        case .completing: return "checkmark.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .paused: return "pause.circle.fill"
        }
    }

    private func statusColor(for status: ContentState.DownloadStatus) -> Color {
        switch status {
        case .preparing: return .orange
        case .downloading: return .cyan
        case .verifying: return .blue
        case .completing: return .green
        case .completed: return .green
        case .failed: return .red
        case .paused: return .orange
        }
    }

    private func progressGradient(for status: ContentState.DownloadStatus) -> LinearGradient {
        switch status {
        case .completed:
            return LinearGradient(colors: [.green, .mint], startPoint: .leading, endPoint: .trailing)
        case .failed:
            return LinearGradient(colors: [.red, .pink], startPoint: .leading, endPoint: .trailing)
        case .downloading:
            return LinearGradient(colors: [.cyan, .teal, .blue], startPoint: .leading, endPoint: .trailing)
        case .verifying, .completing:
            return LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)
        default:
            return LinearGradient(colors: [.gray, .gray], startPoint: .leading, endPoint: .trailing)
        }
    }

    private func etaString(for state: ContentState) -> String {
        if state.status == .completed { return "Done" }
        if state.status == .failed { return "Failed" }
        if state.etaSeconds <= 0 { return "Calculating…" }
        let mins = state.etaSeconds / 60
        let secs = state.etaSeconds % 60
        if mins > 0 { return "\(mins)m \(secs)s" }
        return "\(secs)s"
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let mins = Int(seconds) / 60
        let secs = Int(seconds) % 60
        if mins > 0 { return "\(mins)m \(secs)s" }
        return "\(secs)s"
    }
}

// MARK: - Compact View (Dynamic Island)

struct DownloadLiveActivityCompactView: View {
    let context: ActivityViewContext<DownloadLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: statusIcon(for: state.status))
                .foregroundStyle(statusColor(for: state.status))
                .symbolEffect(.pulse, options: .repeating, value: state.status == .downloading)

            VStack(alignment: .leading, spacing: 2) {
                Text(state.modelName)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                Text("\(Int(state.progress * 100))% • \(formatBytes(state.speedBytesPerSec))/s")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.status == .downloading {
                Text("\(Int(state.progress * 100))%")
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(.cyan)
            }
        }
    }

    private func statusIcon(for status: DownloadLiveActivityAttributes.ContentState.DownloadStatus) -> String {
        switch status {
        case .downloading: return "arrow.down.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        default: return "arrow.clockwise"
        }
    }

    private func statusColor(for status: DownloadLiveActivityAttributes.ContentState.DownloadStatus) -> Color {
        switch status {
        case .downloading: return .cyan
        case .completed: return .green
        case .failed: return .red
        default: return .orange
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Minimal View (Lock Screen)

struct DownloadLiveActivityMinimalView: View {
    let context: ActivityViewContext<DownloadLiveActivityAttributes>

    var body: some View {
        let state = context.state

        HStack(spacing: 8) {
            Image(systemName: statusIcon(for: state.status))
                .foregroundStyle(statusColor(for: state.status))

            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(state.progress * 100))%")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                Text(state.modelName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if state.status == .downloading {
                Text(formatBytes(state.speedBytesPerSec) + "/s")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.teal)
            }
        }
    }

    private func statusIcon(for status: DownloadLiveActivityAttributes.ContentState.DownloadStatus) -> String {
        switch status {
        case .downloading: return "arrow.down.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        default: return "arrow.clockwise"
        }
    }

    private func statusColor(for status: DownloadLiveActivityAttributes.ContentState.DownloadStatus) -> Color {
        switch status {
        case .downloading: return .cyan
        case .completed: return .green
        case .failed: return .red
        default: return .orange
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

// MARK: - Live Activity Manager

@MainActor
class DownloadLiveActivityManager: ObservableObject {
    static let shared = DownloadLiveActivityManager()

    private var currentActivity: Activity<DownloadLiveActivityAttributes>?

    private init() {}

    func startActivity(
        downloadId: String,
        modelName: String,
        modelId: String,
        totalBytes: Int64,
        source: String
    ) async throws {
        let attributes = DownloadLiveActivityAttributes(
            downloadId: downloadId,
            modelName: modelName,
            modelId: modelId,
            totalBytes: totalBytes,
            startTime: Date(),
            source: source
        )

        let initialState = DownloadLiveActivityAttributes.ContentState(
            modelName: modelName,
            modelId: modelId,
            progress: 0,
            bytesDownloaded: 0,
            totalBytes: totalBytes,
            speedBytesPerSec: 0,
            etaSeconds: 0,
            status: .preparing,
            errorMessage: nil
        )

        let activity = try await Activity<DownloadLiveActivityAttributes>.request(
            attributes: attributes,
            contentState: initialState,
            pushType: .none
        )

        currentActivity = activity
    }

    func updateProgress(
        progress: Double,
        bytesDownloaded: Int64,
        speedBytesPerSec: Int64,
        etaSeconds: Int,
        status: DownloadLiveActivityAttributes.ContentState.DownloadStatus
    ) async {
        guard let activity = currentActivity else { return }

        let newState = DownloadLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            progress: progress,
            bytesDownloaded: bytesDownloaded,
            totalBytes: activity.attributes.totalBytes,
            speedBytesPerSec: speedBytesPerSec,
            etaSeconds: etaSeconds,
            status: status,
            errorMessage: nil
        )

        await activity.update(using: newState)
    }

    func complete() async {
        await endActivity(status: .completed)
    }

    func fail(error: String) async {
        await endActivity(status: .failed, errorMessage: error)
    }

    func pause() async {
        await updateActivity(status: .paused)
    }

    func resume() async {
        await updateActivity(status: .downloading)
    }

    private func updateActivity(status: DownloadLiveActivityAttributes.ContentState.DownloadStatus) async {
        guard let activity = currentActivity else { return }

        let newState = DownloadLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            progress: activity.contentState.progress,
            bytesDownloaded: activity.contentState.bytesDownloaded,
            totalBytes: activity.attributes.totalBytes,
            speedBytesPerSec: activity.contentState.speedBytesPerSec,
            etaSeconds: activity.contentState.etaSeconds,
            status: status,
            errorMessage: activity.contentState.errorMessage
        )

        await activity.update(using: newState)
    }

    private func endActivity(status: DownloadLiveActivityAttributes.ContentState.DownloadStatus, errorMessage: String? = nil) async {
        guard let activity = currentActivity else { return }

        let finalState = DownloadLiveActivityAttributes.ContentState(
            modelName: activity.attributes.modelName,
            modelId: activity.attributes.modelId,
            progress: status == .completed ? 1.0 : activity.contentState.progress,
            bytesDownloaded: activity.contentState.bytesDownloaded,
            totalBytes: activity.attributes.totalBytes,
            speedBytesPerSec: 0,
            etaSeconds: 0,
            status: status,
            errorMessage: errorMessage
        )

        let dismissalPolicy: ActivityUIDismissalPolicy = status == .completed ? .after(Date().addingTimeInterval(60)) : .immediate
        await activity.end(using: finalState, dismissalPolicy: dismissalPolicy)
        currentActivity = nil
    }
}

// MARK: - App Intents

struct StartDownloadLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Download Live Activity"
    static var description: IntentDescription = "Start a Live Activity for model download"

    @Parameter(title: "Download ID")
    var downloadId: String

    @Parameter(title: "Model Name")
    var modelName: String

    @Parameter(title: "Model ID")
    var modelId: String

    @Parameter(title: "Total Bytes")
    var totalBytes: Int

    @Parameter(title: "Source")
    var source: String

    func perform() async throws -> some IntentResult {
        try await DownloadLiveActivityManager.shared.startActivity(
            downloadId: downloadId,
            modelName: modelName,
            modelId: modelId,
            totalBytes: Int64(totalBytes),
            source: source
        )
        return .result(dialog: "Started download Live Activity for \(modelName)")
    }
}

struct UpdateDownloadLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Update Download Live Activity"
    static var description: IntentDescription = "Update download progress"

    @Parameter(title: "Progress (0-1)")
    var progress: Double

    @Parameter(title: "Bytes Downloaded")
    var bytesDownloaded: Int

    @Parameter(title: "Speed (bytes/sec)")
    var speedBytesPerSec: Int

    @Parameter(title: "ETA (seconds)")
    var etaSeconds: Int

    @Parameter(title: "Status")
    var status: String

    func perform() async throws -> some IntentResult {
        let downloadStatus = DownloadLiveActivityAttributes.ContentState.DownloadStatus(rawValue: status) ?? .downloading
        await DownloadLiveActivityManager.shared.updateProgress(
            progress: progress,
            bytesDownloaded: Int64(bytesDownloaded),
            speedBytesPerSec: Int64(speedBytesPerSec),
            etaSeconds: etaSeconds,
            status: downloadStatus
        )
        return .result(dialog: "Updated download Live Activity")
    }
}

struct EndDownloadLiveActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "End Download Live Activity"
    static var description: IntentDescription = "End the download Live Activity"

    @Parameter(title: "Success")
    var success: Bool

    @Parameter(title: "Error Message")
    var errorMessage: String?

    func perform() async throws -> some IntentResult {
        if success {
            await DownloadLiveActivityManager.shared.complete()
        } else {
            await DownloadLiveActivityManager.shared.fail(error: errorMessage ?? "Download failed")
        }
        return .result(dialog: success ? "Download completed" : "Download failed")
    }
}
