//
//  ModelToggleControl.swift
//  JARVISApp
//
//  Control Center control to cycle through recent models.
//

import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Model Toggle Control

struct ModelToggleControl: ControlWidget {
    static let kind: String = "ModelToggleControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: ModelToggleProvider()) { value in
            ControlWidgetButton(action: CycleModelIntent()) {
                Label {
                    Text(value.currentModelName)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                } icon: {
                    Image(systemName: value.isLocal ? "cpu.fill" : "cloud.fill")
                        .foregroundStyle(value.isLocal ? .cyan : .blue)
                }
            }
            .controlWidgetValue("\(value.currentModelName)")
        }
        .displayName("JARVIS Model")
        .description("Cycle through recent models")
    }
}

// MARK: - Provider

struct ModelToggleProvider: ControlValueProvider {
    var previewValue: ModelValue {
        ModelValue(currentModelName: "Qwen 3.5 1.5B", isLocal: true, recentModels: [
            RecentModel(name: "Qwen 3.5 1.5B", id: "qwen3.5-1.5b", isLocal: true),
            RecentModel(name: "Llama 3.2 1B", id: "llama3.2-1b", isLocal: true),
            RecentModel(name: "JARVIS VM", id: "jarvis-vm", isLocal: false)
        ])
    }

    func currentValue() async throws -> ModelValue {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }

        let currentModel = await MainActor.run { appState.currentModel }
        let recentModels = await MainActor.run { modelManager.availableModels.prefix(5).map { model in
            RecentModel(name: model.name, id: model.id, isLocal: model.isLocal)
        }}

        return ModelValue(
            currentModelName: currentModel?.name ?? "No Model",
            isLocal: currentModel?.isLocal ?? false,
            recentModels: recentModels
        )
    }

    func values(for keys: [String]) async throws -> [String: ModelValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

// MARK: - Value Type

struct ModelValue: Equatable {
    let currentModelName: String
    let isLocal: Bool
    let recentModels: [RecentModel]

    struct RecentModel: Equatable {
        let name: String
        let id: String
        let isLocal: Bool
    }
}

// MARK: - Cycle Model Intent

@available(iOS 18.0, *)
struct CycleModelIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Cycle JARVIS Model"
    static let description = IntentDescription("Switch to the next available model")

    func perform() async throws -> some IntentResult {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let models = await MainActor.run { modelManager.availableModels }
        let currentId = await MainActor.run { appState.currentModel?.id }

        guard !models.isEmpty else {
            throw IntentError("No models available")
        }

        // Find current index and get next
        var nextIndex = 0
        if let currentId = currentId,
           let currentIndex = models.firstIndex(where: { $0.id == currentId }) {
            nextIndex = (currentIndex + 1) % models.count
        }

        let nextModel = models[nextIndex]
        await MainActor.run { modelManager.selectModel(nextModel) }
        await MainActor.run { appState.currentModel = nextModel }

        return .result(
            dialog: "Switched to \(nextModel.name)",
            value: "\(nextModel.name)"
        )
    }
}

/// Alternative: Model selector menu
@available(iOS 18.0, *)
struct ModelSelectorControl: ControlWidget {
    static let kind: String = "ModelSelectorControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: ModelSelectorProvider()) { value in
            ControlWidgetMenu(action: SelectModelIntent()) {
                Label {
                    Text(value.currentModelName)
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: value.isLocal ? "cpu.fill" : "cloud.fill")
                        .foregroundStyle(value.isLocal ? .cyan : .blue)
                }
            } children: { value in
                ForEach(value.recentModels) { model in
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
            }
            .controlWidgetValue("\(value.currentModelName)")
        }
        .displayName("JARVIS Model Selector")
        .description("Select from all available models")
    }
}

struct ModelSelectorProvider: ControlValueProvider {
    var previewValue: ModelSelectorValue {
        ModelSelectorValue(
            currentModelName: "Qwen 3.5 1.5B",
            isLocal: true,
            recentModels: [
                ModelSelectorModel(name: "Qwen 3.5 1.5B", id: "qwen3.5-1.5b", isLocal: true, isCurrent: true),
                ModelSelectorModel(name: "Llama 3.2 1B", id: "llama3.2-1b", isLocal: true, isCurrent: false),
                ModelSelectorModel(name: "Phi 3.5 Mini", id: "phi3.5-mini", isLocal: true, isCurrent: false),
                ModelSelectorModel(name: "JARVIS VM (Cloud)", id: "jarvis-vm", isLocal: false, isCurrent: false)
            ]
        )
    }

    func currentValue() async throws -> ModelSelectorValue {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }

        let currentModel = await MainActor.run { appState.currentModel }
        let currentId = currentModel?.id
        let models = await MainActor.run { modelManager.availableModels.prefix(8).map { model in
            ModelSelectorModel(
                name: model.name,
                id: model.id,
                isLocal: model.isLocal,
                isCurrent: model.id == currentId
            )
        }}

        return ModelSelectorValue(
            currentModelName: currentModel?.name ?? "No Model",
            isLocal: currentModel?.isLocal ?? false,
            recentModels: models
        )
    }

    func values(for keys: [String]) async throws -> [String: ModelSelectorValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct ModelSelectorValue: Equatable {
    let currentModelName: String
    let isLocal: Bool
    let recentModels: [ModelSelectorModel]

    struct ModelSelectorModel: Equatable, Identifiable {
        let name: String
        let id: String
        let isLocal: Bool
        let isCurrent: Bool
        var id: String { self.id }
    }
}

@available(iOS 18.0, *)
struct SelectModelIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Select JARVIS Model"
    static let description = IntentDescription("Select a specific model")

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
            throw IntentError("Model not found")
        }

        await MainActor.run { modelManager.selectModel(model) }
        await MainActor.run { appState.currentModel = model }

        return .result(
            dialog: "Selected \(model.name)",
            value: "\(model.name)"
        )
    }
}
