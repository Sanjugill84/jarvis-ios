//
//  QuickPromptWidget.swift
//  JARVISApp
//
//  Widget with one-tap prompts and voice trigger.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget Configuration

struct QuickPromptWidget: Widget {
    let kind: String = "QuickPromptWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: QuickPromptWidgetIntent.self, provider: QuickPromptWidgetProvider()) { entry in
            QuickPromptWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("JARVIS Quick Prompts")
        .description("One-tap prompts and voice trigger")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

// MARK: - Widget Intent

struct QuickPromptWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Quick Prompt Widget"
    static var description: IntentDescription = "Configure quick prompts widget"

    @Parameter(title: "Prompt Set", default: .general)
    var promptSet: PromptSet

    @Parameter(title: "Show Voice Button", default: true)
    var showVoiceButton: Bool

    @Parameter(title: "Custom Prompts", default: [])
    var customPrompts: [String]
}

enum PromptSet: String, AppEnum, CaseIterable, Sendable {
    case general = "general"
    case coding = "coding"
    case creative = "creative"
    case analysis = "analysis"
    case custom = "custom"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Prompt Set"
    static var caseDisplayRepresentations: [PromptSet: DisplayRepresentation] = [
        .general: "General Assistant",
        .coding: "Code Helper",
        .creative: "Creative Writing",
        .analysis: "Data Analysis",
        .custom: "Custom Prompts"
    ]
}

// MARK: - Widget Provider

struct QuickPromptWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = QuickPromptWidgetEntry
    typealias Intent = QuickPromptWidgetIntent

    func placeholder(in context: Context) -> QuickPromptWidgetEntry {
        QuickPromptWidgetEntry.placeholder()
    }

    func snapshot(for configuration: QuickPromptWidgetIntent, in context: Context) async -> QuickPromptWidgetEntry {
        await QuickPromptWidgetEntry.current(configuration: configuration)
    }

    func timeline(for configuration: QuickPromptWidgetIntent, in context: Context) async -> Timeline<QuickPromptWidgetEntry> {
        // Quick prompt widget doesn't need frequent updates
        let entry = await QuickPromptWidgetEntry.current(configuration: configuration)
        return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(3600)))
    }
}

// MARK: - Widget Entry

struct QuickPromptWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: QuickPromptWidgetIntent
    let prompts: [PromptButton]
    let isModelLoaded: Bool
    let modelName: String

    struct PromptButton: Identifiable {
        let id: String
        let title: String
        let prompt: String
        let icon: String
        let color: Color
    }

    static func placeholder() -> QuickPromptWidgetEntry {
        QuickPromptWidgetEntry(
            date: Date(),
            configuration: QuickPromptWidgetIntent(),
            prompts: defaultPrompts(for: .general),
            isModelLoaded: true,
            modelName: "Qwen 3.5 1.5B"
        )
    }

    static func current(configuration: QuickPromptWidgetIntent, date: Date = Date()) async -> QuickPromptWidgetEntry {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let modelName = await MainActor.run { appState.currentModel?.name ?? "No Model" }

        let prompts: [PromptButton]
        if configuration.promptSet == .custom {
            prompts = configuration.customPrompts.enumerated().map { index, prompt in
                PromptButton(
                    id: "custom_\(index)",
                    title: String(prompt.prefix(20)),
                    prompt: prompt,
                    icon: "text.bubble",
                    color: .purple
                )
            }
        } else {
            prompts = defaultPrompts(for: configuration.promptSet)
        }

        return QuickPromptWidgetEntry(
            date: date,
            configuration: configuration,
            prompts: prompts,
            isModelLoaded: isLoaded,
            modelName: modelName
        )
    }

    static func defaultPrompts(for set: PromptSet) -> [PromptButton] {
        switch set {
        case .general:
            return [
                PromptButton(id: "gen_1", title: "Explain", prompt: "Explain this concept simply:", icon: "lightbulb", color: .yellow),
                PromptButton(id: "gen_2", title: "Summarize", prompt: "Summarize the key points:", icon: "doc.text", color: .blue),
                PromptButton(id: "gen_3", title: "Brainstorm", prompt: "Brainstorm ideas for:", icon: "brain", color: .purple),
                PromptButton(id: "gen_4", title: "Plan", prompt: "Create a step-by-step plan for:", icon: "list.bullet", color: .green)
            ]
        case .coding:
            return [
                PromptButton(id: "code_1", title: "Review", prompt: "Review this code for bugs and improvements:", icon: "magnifyingglass", color: .orange),
                PromptButton(id: "code_2", title: "Refactor", prompt: "Refactor this code to be cleaner:", icon: "arrow.triangle.2.circlepath", color: .blue),
                PromptButton(id: "code_3", title: "Explain", prompt: "Explain what this code does:", icon: "questionmark.circle", color: .cyan),
                PromptButton(id: "code_4", title: "Test", prompt: "Write unit tests for this code:", icon: "checkmark.shield", color: .green)
            ]
        case .creative:
            return [
                PromptButton(id: "cre_1", title: "Story", prompt: "Write a short story about:", icon: "book", color: .pink),
                PromptButton(id: "cre_2", title: "Dialogue", prompt: "Write dialogue between characters:", icon: "bubble.left.and.bubble.right", color: .purple),
                PromptButton(id: "cre_3", title: "Poem", prompt: "Write a poem about:", icon: "text.quote", color: .blue),
                PromptButton(id: "cre_4", title: "Script", prompt: "Write a script scene for:", icon: "film", color: .orange)
            ]
        case .analysis:
            return [
                PromptButton(id: "ana_1", title: "Analyze", prompt: "Analyze this data and find insights:", icon: "chart.bar", color: .green),
                PromptButton(id: "ana_2", title: "Compare", prompt: "Compare these options:", icon: "scale.3d", color: .blue),
                PromptButton(id: "ana_3", title: "Pros/Cons", prompt: "List pros and cons of:", icon: "list.bullet.rectangle", color: .orange),
                PromptButton(id: "ana_4", title: "Research", prompt: "Research and summarize:", icon: "magnifyingglass", color: .cyan)
            ]
        case .custom:
            return []
        }
    }
}

// MARK: - Widget Views

struct QuickPromptWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: QuickPromptWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall:
            SmallQuickPromptView(entry: entry)
        case .systemMedium:
            MediumQuickPromptView(entry: entry)
        default:
            SmallQuickPromptView(entry: entry)
        }
    }
}

struct SmallQuickPromptView: View {
    var entry: QuickPromptWidgetEntry

    var body: some View {
        VStack(spacing: 8) {
            // Header
            HStack {
                Image(systemName: "bolt.fill")
                    .foregroundColor(.yellow)
                Text("Quick Prompts")
                    .font(.caption.weight(.semibold))
                Spacer()
                if entry.configuration.showVoiceButton {
                    VoiceWidgetButton()
                }
            }

            // Prompt buttons
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(entry.prompts.prefix(4)) { prompt in
                    PromptWidgetButton(prompt: prompt, isModelLoaded: entry.isModelLoaded)
                }
            }

            // Model status
            HStack {
                Circle()
                    .fill(entry.isModelLoaded ? Color.green : Color.red)
                    .frame(width: 6, height: 6)
                Text(entry.modelName)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding()
    }
}

struct MediumQuickPromptView: View {
    var entry: QuickPromptWidgetEntry

    var body: some View {
        HStack(spacing: 16) {
            // Left: Prompts
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: "bolt.fill")
                        .foregroundColor(.yellow)
                    Text("Quick Prompts")
                        .font(.headline.weight(.semibold))
                    Spacer()
                    if entry.configuration.showVoiceButton {
                        VoiceWidgetButton()
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(entry.prompts) { prompt in
                        MediumPromptButton(prompt: prompt, isModelLoaded: entry.isModelLoaded)
                    }
                }
            }

            Spacer()

            // Right: Status & actions
            VStack(alignment: .trailing, spacing: 12) {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(entry.modelName)
                        .font(.subheadline.weight(.medium))
                    HStack {
                        Circle()
                            .fill(entry.isModelLoaded ? .green : .red)
                            .frame(width: 6, height: 6)
                        Text(entry.isModelLoaded ? "Ready" : "Not Loaded")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                Divider()

                // Quick actions
                VStack(spacing: 8) {
                    WidgetActionButton(icon: "bubble.left", label: "New Chat", color: .cyan)
                    WidgetActionButton(icon: "brain", label: "Models", color: .blue)
                    WidgetActionButton(icon: "speedometer", label: "Benchmark", color: .green)
                    WidgetActionButton(icon: "gear", label: "Settings", color: .orange)
                }
            }
            .frame(width: 110)
        }
        .padding()
    }
}

// MARK: - Helper Views

struct PromptWidgetButton: View {
    let prompt: QuickPromptWidgetEntry.PromptButton
    let isModelLoaded: Bool

    var body: some View {
        Button(intent: QuickPromptActionIntent(prompt: prompt.prompt)) {
            VStack(spacing: 4) {
                Image(systemName: prompt.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(prompt.color)
                Text(prompt.title)
                    .font(.caption2.weight(.medium))
                    .foregroundColor(isModelLoaded ? .primary : .secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(isModelLoaded ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.quaternarySystemFill))
            .cornerRadius(8)
            .opacity(isModelLoaded ? 1.0 : 0.5)
        }
        .buttonStyle(.plain)
    }
}

struct MediumPromptButton: View {
    let prompt: QuickPromptWidgetEntry.PromptButton
    let isModelLoaded: Bool

    var body: some View {
        Button(intent: QuickPromptActionIntent(prompt: prompt.prompt)) {
            VStack(spacing: 6) {
                Image(systemName: prompt.icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(prompt.color)
                Text(prompt.title)
                    .font(.caption.weight(.medium))
                    .foregroundColor(isModelLoaded ? .primary : .secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(isModelLoaded ? Color(UIColor.tertiarySystemBackground) : Color(UIColor.quaternarySystemFill))
            .cornerRadius(10)
            .opacity(isModelLoaded ? 1.0 : 0.5)
        }
        .buttonStyle(.plain)
    }
}

struct VoiceWidgetButton: View {
    var body: some View {
        Button(intent: ToggleVoiceIntent(action: .listenOnce)) {
            Image(systemName: "mic.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.red)
                .padding(6)
                .background(Color.red.opacity(0.1))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

struct WidgetActionButton: View {
    let icon: String
    let label: String
    let color: Color

    var body: some View {
        Button(intent: OpenAppIntent()) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(color)
                Text(label)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(UIColor.tertiarySystemBackground))
            .cornerRadius(8)
        }
        .buttonStyle(.plain)
    }
}

struct OpenAppIntent: AppIntent {
    static let title: LocalizedStringResource = "Open JARVIS"
    static let description = IntentDescription("Open the JARVIS app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening JARVIS")
    }
}

/// App Intent for quick prompt action
@available(iOS 16.0, *)
struct QuickPromptActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Quick Prompt"
    static let description = IntentDescription("Send a quick prompt to JARVIS")

    @Parameter(title: "Prompt")
    var prompt: String

    init() {}

    init(prompt: String) {
        self.prompt = prompt
    }

    func perform() async throws -> some IntentResult {
        // This would trigger the AskJARVISIntent with the prompt
        // For widget buttons, we use the intent system to launch the app with the prompt
        return .result(dialog: "Sending prompt to JARVIS")
    }
}
