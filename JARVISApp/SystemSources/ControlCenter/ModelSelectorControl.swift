//
//  ModelSelectorControl.swift
//  JARVISApp
//
//  Control Center menu control with all available models.
//

import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Model Selector Control (Menu)

struct ModelSelectorControl: ControlWidget {
    static let kind: String = "ModelSelectorControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: ModelSelectorProvider()) { value in
            ControlWidgetMenu(action: SelectModelIntent(modelId: value.currentModelId)) {
                Label {
                    Text(value.currentModelName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                } icon: {
                    Image(systemName: value.isCurrentLocal ? "cpu.fill" : "cloud.fill")
                        .foregroundStyle(value.isCurrentLocal ? .cyan : .blue)
                }
            } children: { value in
                ForEach(value.availableModels) { model in
                    ControlWidgetButton(action: SelectModelIntent(modelId: model.id)) {
                        Label {
                            Text(model.name)
                                .font(.caption)
                        } icon: {
                            Image(systemName: model.isLocal ? "cpu.fill" : "cloud.fill")
                                .foregroundStyle(model.isLocal ? .cyan : .blue)
                        }
                    }
                    .controlWidgetRole(model.isCurrent ? .destructive : .none)
                }

                // Divider section for actions
                ControlWidgetButton(action: RefreshModelsIntent()) {
                    Label {
                        Text("Refresh Models")
                            .font(.caption)
                    } icon: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundStyle(.gray)
                    }
                }

                ControlWidgetButton(action: OpenModelManagerIntent()) {
                    Label {
                        Text("Manage Models…")
                            .font(.caption)
                    } icon: {
                        Image(systemName: "gear")
                            .foregroundStyle(.gray)
                    }
                }
            }
            .controlWidgetValue("\(value.currentModelName)")
        }
        .displayName("JARVIS Model Selector")
        .description("Select from all available models")
    }
}

// MARK: - Provider

struct ModelSelectorProvider: ControlValueProvider {
    var previewValue: ModelSelectorValue {
        ModelSelectorValue(
            currentModelName: "Qwen 3.5 1.5B",
            currentModelId: "qwen3.5-1.5b",
            isCurrentLocal: true,
            availableModels: [
                AvailableModel(name: "Qwen 3.5 1.5B", id: "qwen3.5-1.5b", isLocal: true, isCurrent: true, isLoaded: true),
                AvailableModel(name: "Llama 3.2 1B", id: "llama3.2-1b", isLocal: true, isCurrent: false, isLoaded: false),
                AvailableModel(name: "Phi 3.5 Mini", id: "phi3.5-mini", isLocal: true, isCurrent: false, isLoaded: false),
                AvailableModel(name: "Gemma 2 2B", id: "gemma2-2b", isLocal: true, isCurrent: false, isLoaded: false),
                AvailableModel(name: "JARVIS VM (Cloud)", id: "jarvis-vm", isLocal: false, isCurrent: false, isLoaded: false)
            ]
        )
    }

    func currentValue() async throws -> ModelSelectorValue {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let currentModel = await MainActor.run { appState.currentModel }
        let currentId = currentModel?.id
        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }

        let models = await MainActor.run { modelManager.availableModels.map { model in
            AvailableModel(
                name: model.name,
                id: model.id,
                isLocal: model.isLocal,
                isCurrent: model.id == currentId,
                isLoaded: model.id == currentId && isLoaded
            )
        }}

        return ModelSelectorValue(
            currentModelName: currentModel?.name ?? "No Model",
            currentModelId: currentId ?? "",
            isCurrentLocal: currentModel?.isLocal ?? false,
            availableModels: models
        )
    }

    func values(for keys: [String]) async throws -> [String: ModelSelectorValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

// MARK: - Value Types

struct ModelSelectorValue: Equatable {
    let currentModelName: String
    let currentModelId: String
    let isCurrentLocal: Bool
    let availableModels: [AvailableModel]

    struct AvailableModel: Equatable, Identifiable {
        let name: String
        let id: String
        let isLocal: Bool
        let isCurrent: Bool
        let isLoaded: Bool
        var id: String { self.id }
    }
}

// MARK: - Select Model Intent

@available(iOS 18.0, *)
struct SelectModelIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Select JARVIS Model"
    static let description = IntentDescription("Select a specific model to use")

    @Parameter(title: "Model ID")
    var modelId: String

    init() {}

    init(modelId: String) {
        self.modelId = modelId
    }

    func perform() async throws -> some IntentResult {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        guard let model = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == modelId }) }) else {
            throw IntentError("Model not found: \(modelId)")
        }

        await MainActor.run { modelManager.selectModel(model) }
        await MainActor.run { appState.currentModel = model }

        return .result(
            dialog: "Selected \(model.name)",
            value: "\(model.name)"
        )
    }
}

/// Refresh models intent
@available(iOS 18.0, *)
struct RefreshModelsIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Refresh JARVIS Models"
    static let description = IntentDescription("Refresh the model list from disk")

    func perform() async throws -> some IntentResult {
        let modelManager = await MainActor.run { ModelManager.shared }
        await MainActor.run { modelManager.refreshModels() }
        return .result(dialog: "Model list refreshed", value: "Refreshed")
    }
}

/// Open model manager intent
@available(iOS 18.0, *)
struct OpenModelManagerIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Open JARVIS Model Manager"
    static let description = IntentDescription("Open the model management screen in the app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening model manager")
    }
}

/// Quick model switcher (toggle between last 2 models)
@available(iOS 18.0, *)
struct QuickModelSwitchControl: ControlWidget {
    static let kind: String = "QuickModelSwitchControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: QuickModelSwitchProvider()) { value in
            ControlWidgetButton(action: QuickSwitchModelIntent()) {
                Label {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(value.currentName)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Text("Tap to switch to \(value.previousName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                } icon: {
                    Image(systemName: value.isCurrentLocal ? "cpu.fill" : "cloud.fill")
                        .foregroundStyle(value.isCurrentLocal ? .cyan : .blue)
                }
            }
            .controlWidgetValue("\(value.currentName) ↔ \(value.previousName)")
        }
        .displayName("JARVIS Quick Switch")
        .description("Toggle between last two used models")
    }
}

struct QuickModelSwitchProvider: ControlValueProvider {
    var previewValue: QuickModelSwitchValue {
        QuickModelSwitchValue(
            currentName: "Qwen 3.5 1.5B",
            currentId: "qwen3.5-1.5b",
            previousName: "Llama 3.2 1B",
            previousId: "llama3.2-1b",
            isCurrentLocal: true
        )
    }

    func currentValue() async throws -> QuickModelSwitchValue {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }

        let currentModel = await MainActor.run { appState.currentModel }
        let models = await MainActor.run { modelManager.availableModels }

        // Get previous model from UserDefaults
        let previousId = UserDefaults.standard.string(forKey: "jarvis.previousModelId")
        let previousModel = previousId.flatMap { id in models.first(where: { $0.id == id }) }

        return QuickModelSwitchValue(
            currentName: currentModel?.name ?? "No Model",
            currentId: currentModel?.id ?? "",
            previousName: previousModel?.name ?? "Select Model",
            previousId: previousModel?.id ?? "",
            isCurrentLocal: currentModel?.isLocal ?? false
        )
    }

    func values(for keys: [String]) async throws -> [String: QuickModelSwitchValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct QuickModelSwitchValue: Equatable {
    let currentName: String
    let currentId: String
    let previousName: String
    let previousId: String
    let isCurrentLocal: Bool
}

@available(iOS 18.0, *)
struct QuickSwitchModelIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Quick Switch JARVIS Model"
    static let description = IntentDescription("Switch to the previously used model")

    func perform() async throws -> some IntentResult {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let currentId = await MainActor.run { appState.currentModel?.id }
        let previousId = UserDefaults.standard.string(forKey: "jarvis.previousModelId")
        let models = await MainActor.run { modelManager.availableModels }

        // If we have a previous model and it's different from current, switch to it
        if let prevId = previousId,
           let prevModel = models.first(where: { $0.id == prevId }),
           prevId != currentId {
            // Save current as previous
            if let currentId = currentId {
                UserDefaults.standard.set(currentId, forKey: "jarvis.previousModelId")
            }

            await MainActor.run { modelManager.selectModel(prevModel) }
            await MainActor.run { appState.currentModel = prevModel }

            return .result(dialog: "Switched to \(prevModel.name)", value: prevModel.name)
        }

        // Otherwise, cycle to next model
        guard !models.isEmpty else {
            throw IntentError("No models available")
        }

        var nextIndex = 0
        if let currentId = currentId,
           let currentIndex = models.firstIndex(where: { $0.id == currentId }) {
            nextIndex = (currentIndex + 1) % models.count
        }

        let nextModel = models[nextIndex]

        // Save current as previous
        if let currentId = currentId {
            UserDefaults.standard.set(currentId, forKey: "jarvis.previousModelId")
        }

        await MainActor.run { modelManager.selectModel(nextModel) }
        await MainActor.run { appState.currentModel = nextModel }

        return .result(dialog: "Switched to \(nextModel.name)", value: nextModel.name)
    }
}

/// Model info display control
@available(iOS 18.0, *)
struct ModelInfoControl: ControlWidget {
    static let kind: String = "ModelInfoControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: ModelInfoProvider()) { value in
            ControlWidgetButton(action: ShowModelInfoIntent()) {
                Label {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(value.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Image(systemName: value.isLocal ? "cpu.fill" : "cloud.fill")
                                .font(.caption2)
                                .foregroundStyle(value.isLocal ? .cyan : .blue)
                            Text(value.isLocal ? "Local" : "Cloud")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if value.isLoaded {
                                Text("• Loaded")
                                    .font(.caption2)
                                    .foregroundStyle(.green)
                            }
                            if value.supportsTools {
                                Text("• Tools")
                                    .font(.caption2)
                                    .foregroundStyle(.purple)
                            }
                        }
                    }
                } icon: {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.gray)
                }
            }
            .controlWidgetValue("\(value.name)")
        }
        .displayName("JARVIS Model Info")
        .description("View current model details")
    }
}

struct ModelInfoProvider: ControlValueProvider {
    var previewValue: ModelInfoValue {
        ModelInfoValue(
            name: "Qwen 3.5 1.5B",
            isLocal: true,
            isLoaded: true,
            supportsTools: true,
            contextLength: 4096,
            sizeMB: 950
        )
    }

    func currentValue() async throws -> ModelInfoValue {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let currentModel = await MainActor.run { appState.currentModel }
        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let runtimeInfo = await MainActor.run { inferenceManager.runtimeInfo }

        return ModelInfoValue(
            name: currentModel?.name ?? "No Model",
            isLocal: currentModel?.isLocal ?? false,
            isLoaded: isLoaded,
            supportsTools: currentModel?.supportsTools ?? false,
            contextLength: currentModel?.contextLength ?? 0,
            sizeMB: currentModel?.sizeMB ?? 0
        )
    }

    func values(for keys: [String]) async throws -> [String: ModelInfoValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct ModelInfoValue: Equatable {
    let name: String
    let isLocal: Bool
    let isLoaded: Bool
    let supportsTools: Bool
    let contextLength: Int
    let sizeMB: Double
}

@available(iOS 18.0, *)
struct ShowModelInfoIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Show JARVIS Model Info"
    static let description = IntentDescription("Open model details in the app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening model information")
    }
}
