import SwiftUI
import WidgetKit

/// JARVIS Widget Bundle
struct JARVISWidgetBundle: WidgetBundle {
    var body: some Widget {
        JARVISStatusWidget()
        JARVISModelWidget()
        JARVISVoiceWidget()
        JARVISQuickActionsWidget()
    }
}

/// Status Widget - Shows connection and model status
struct JARVISStatusWidget: Widget {
    let kind: String = "JARVISStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StatusProvider()) { entry in
            StatusWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Status")
        .description("Shows JARVIS connection and model status")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Model Widget - Shows current model info
struct JARVISModelWidget: Widget {
    let kind: String = "JARVISModelWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ModelProvider()) { entry in
            ModelWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Model")
        .description("Shows current model information")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// Voice Widget - Quick voice controls
struct JARVISVoiceWidget: Widget {
    let kind: String = "JARVISVoiceWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VoiceProvider()) { entry in
            VoiceWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Voice")
        .description("Quick voice session controls")
        .supportedFamilies([.systemSmall])
    }
}

/// Quick Actions Widget
struct JARVISQuickActionsWidget: Widget {
    let kind: String = "JARVISQuickActionsWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuickActionsProvider()) { entry in
            QuickActionsWidgetView(entry: entry)
        }
        .configurationDisplayName("JARVIS Quick Actions")
        .description("Quick access to JARVIS actions")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Timeline Providers

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry {
        StatusEntry(date: Date(), isConnected: true, modelName: "Qwen 3.5 3B", mcpStatus: "Connected")
    }

    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) {
        let entry = StatusEntry(date: Date(), isConnected: AppState.shared.mcpConnected, modelName: AppState.shared.currentModel?.name ?? "None", mcpStatus: AppState.shared.mcpConnected ? "Connected" : "Disconnected")
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        let currentDate = Date()
        let entry = StatusEntry(date: currentDate, isConnected: AppState.shared.mcpConnected, modelName: AppState.shared.currentModel?.name ?? "None", mcpStatus: AppState.shared.mcpConnected ? "Connected" : "Disconnected")
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: currentDate)!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

struct ModelProvider: TimelineProvider {
    func placeholder(in context: Context) -> ModelEntry {
        ModelEntry(date: Date(), modelName: "Qwen 3.5 3B", quantization: "Q4_K_M", contextLength: 4096, isLoaded: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (ModelEntry) -> Void) {
        let model = AppState.shared.currentModel
        let entry = ModelEntry(date: Date(), modelName: model?.name ?? "No Model", quantization: model?.quantization ?? "—", contextLength: model?.contextLength ?? 0, isLoaded: AppState.shared.inferenceManager.isModelLoaded)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ModelEntry>) -> Void) {
        let currentDate = Date()
        let model = AppState.shared.currentModel
        let entry = ModelEntry(date: currentDate, modelName: model?.name ?? "No Model", quantization: model?.quantization ?? "—", contextLength: model?.contextLength ?? 0, isLoaded: AppState.shared.inferenceManager.isModelLoaded)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: currentDate)!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

struct VoiceProvider: TimelineProvider {
    func placeholder(in context: Context) -> VoiceEntry {
        VoiceEntry(date: Date(), isListening: false, isSpeaking: false, voiceEnabled: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (VoiceEntry) -> Void) {
        let vm = VoiceManager.shared
        let entry = VoiceEntry(date: Date(), isListening: vm.isListening, isSpeaking: vm.isSpeaking, voiceEnabled: vm.voiceEnabled)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VoiceEntry>) -> Void) {
        let currentDate = Date()
        let vm = VoiceManager.shared
        let entry = VoiceEntry(date: currentDate, isListening: vm.isListening, isSpeaking: vm.isSpeaking, voiceEnabled: vm.voiceEnabled)
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 5, to: currentDate)!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

struct QuickActionsProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickActionsEntry {
        QuickActionsEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (QuickActionsEntry) -> Void) {
        completion(QuickActionsEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickActionsEntry>) -> Void) {
        let entry = QuickActionsEntry(date: Date())
        let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: Date())!
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

// MARK: - Timeline Entries

struct StatusEntry: TimelineEntry {
    let date: Date
    let isConnected: Bool
    let modelName: String
    let mcpStatus: String
}

struct ModelEntry: TimelineEntry {
    let date: Date
    let modelName: String
    let quantization: String
    let contextLength: Int
    let isLoaded: Bool
}

struct VoiceEntry: TimelineEntry {
    let date: Date
    let isListening: Bool
    let isSpeaking: Bool
    let voiceEnabled: Bool
}

struct QuickActionsEntry: TimelineEntry {
    let date: Date
}

// MARK: - Widget Views

struct StatusWidgetView: View {
    let entry: StatusEntry

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "brain.head.profile")
                    .font(.title2)
                    .foregroundColor(.jarvisCyan)
                Spacer()
                ConnectionIndicator(isConnected: entry.isConnected)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("JARVIS Status")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(entry.modelName)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Text(entry.mcpStatus)
                    .font(.caption)
                    .foregroundColor(entry.isConnected ? .green : .red)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

struct ModelWidgetView: View {
    let entry: ModelEntry

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "cpu")
                    .font(.title2)
                    .foregroundColor(.jarvisTeal)
                Spacer()
                ModelLoadedIndicator(isLoaded: entry.isLoaded)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Active Model")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(entry.modelName)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Label(entry.quantization, systemImage: "doc.text")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Label("\(entry.contextLength) ctx", systemImage: "text.alignleft")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

struct VoiceWidgetView: View {
    let entry: VoiceEntry

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: entry.isListening ? "mic.fill" : (entry.isSpeaking ? "speaker.wave.2.fill" : "waveform"))
                .font(.system(size: 40))
                .foregroundColor(entry.isListening ? .red : (entry.isSpeaking ? .teal : .cyan))
                .symbolEffect(.pulse, options: entry.isListening ? .repeating : .nonRepeating, value: entry.isListening)

            Text(entry.isListening ? "Listening..." : (entry.isSpeaking ? "Speaking..." : "Tap to Speak"))
                .font(.headline)
                .foregroundColor(.primary)

            if !entry.voiceEnabled {
                Text("Voice Disabled")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

struct QuickActionsWidgetView: View {
    let entry: QuickActionsEntry

    var body: some View {
        VStack(spacing: 12) {
            Text("Quick Actions")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                QuickActionWidgetButton(title: "Voice", icon: "waveform", color: .cyan)
                QuickActionWidgetButton(title: "Chat", icon: "bubble", color: .teal)
                QuickActionWidgetButton(title: "Model", icon: "brain", color: .orange)
                QuickActionWidgetButton(title: "Diagnostics", icon: "stethoscope", color: .green)
            }
        }
        .padding()
        .containerBackground(.background, for: .widget)
    }
}

struct QuickActionWidgetButton: View {
    let title: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            Text(title)
                .font(.caption)
                .foregroundColor(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.15))
        .cornerRadius(12)
    }
}

// MARK: - Indicators

struct ConnectionIndicator: View {
    let isConnected: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isConnected ? Color.green : Color.red)
                .frame(width: 8, height: 8)
            Text(isConnected ? "Online" : "Offline")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
}

struct ModelLoadedIndicator: View {
    let isLoaded: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isLoaded ? Color.green : Color.gray)
                .frame(width: 8, height: 8)
            Text(isLoaded ? "Loaded" : "Not Loaded")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Preview

#Preview(as: .systemSmall) {
    JARVISStatusWidget()
} timeline: {
    StatusEntry(date: Date(), isConnected: true, modelName: "Qwen 3.5 3B", mcpStatus: "Connected")
}

#Preview(as: .systemMedium) {
    JARVISModelWidget()
} timeline: {
    ModelEntry(date: Date(), modelName: "Qwen 3.5 3B", quantization: "Q4_K_M", contextLength: 4096, isLoaded: true)
}