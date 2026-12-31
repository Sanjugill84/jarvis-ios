//
//  SwitchModelShortcut.swift
//  JARVISApp
//
//  Shortcuts for quick model switching.
//

import Foundation
import AppIntents

// MARK: - Switch Model Shortcut

@available(iOS 16.0, *)
struct SwitchModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Switch Model"
    static var description: LocalizedStringResource = "Switch to a different JARVIS model"

    static var phrases: [LocalizedStringResource] = [
        "Switch model in \(.applicationName)",
        "Change \(.applicationName) model",
        "Use different model with \(.applicationName)",
        "Switch JARVIS model"
    ]

    static var intent: some AppIntent {
        SwitchModelIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Switch to \(\.$model)")
    }
}

/// Shortcut to switch to last used model
@available(iOS 16.0, *)
struct SwitchToLastModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Last Model"
    static var description: LocalizedStringResource = "Switch back to the previously used model"

    static var phrases: [LocalizedStringResource] = [
        "Last model in \(.applicationName)",
        "Previous model \(.applicationName)",
        "Switch back \(.applicationName)",
        "JARVIS last model"
    ]

    static var intent: some AppIntent {
        QuickSwitchModelShortcutIntent()
    }
}

/// Intent for quick switch to previous model
@available(iOS 16.0, *)
struct QuickSwitchModelShortcutIntent: AppIntent {
    static let title: LocalizedStringResource = "Switch to Last Model"
    static let description = IntentDescription("Switch back to the previously used model")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let currentId = await MainActor.run { appState.currentModel?.id }
        let previousId = UserDefaults.standard.string(forKey: "jarvis.previousModelId")
        let models = await MainActor.run { modelManager.availableModels }

        guard !models.isEmpty else {
            throw IntentError("No models available")
        }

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

            return .result(
                value: "Switched to \(prevModel.name)",
                dialog: "Switched to \(prevModel.name)"
            )
        }

        // Otherwise, cycle to next model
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

        return .result(
            value: "Switched to \(nextModel.name)",
            dialog: "Switched to \(nextModel.name)"
        )
    }
}

/// Shortcut to use local model
@available(iOS 16.0, *)
struct UseLocalModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Use Local Model"
    static var description: LocalizedStringResource = "Switch to a local on-device model"

    static var phrases: [LocalizedStringResource] = [
        "Use local model in \(.applicationName)",
        "Local model \(.applicationName)",
        "On device \(.applicationName)"
    ]

    static var intent: some AppIntent {
        UseLocalModelIntent()
    }
}

@available(iOS 16.0, *)
struct UseLocalModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Use Local Model"
    static let description = IntentDescription("Switch to the best available local model")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let localModels = await MainActor.run { modelManager.localModels }
        guard !localModels.isEmpty else {
            throw IntentError("No local models available. Download a model first.")
        }

        // Prefer the recommended model or first available
        let recommended = localModels.first(where: { ModelCatalog.models.first(where: { $0.id == $0.id })?.isRecommended == true })
        let model = recommended ?? localModels.first!

        // Save current as previous
        if let currentId = await MainActor.run ({ appState.currentModel?.id }) {
            UserDefaults.standard.set(currentId, forKey: "jarvis.previousModelId")
        }

        await MainActor.run { modelManager.selectModel(model) }
        await MainActor.run { appState.currentModel = model }

        return .result(
            value: "Switched to local model: \(model.name)",
            dialog: "Now using \(model.name) locally"
        )
    }
}

/// Shortcut to use cloud model
@available(iOS 16.0, *)
struct UseCloudModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Use Cloud Model"
    static var description: LocalizedStringResource = "Switch to JARVIS VM cloud model"

    static var phrases: [LocalizedStringResource] = [
        "Use cloud model in \(.applicationName)",
        "Cloud model \(.applicationName)",
        "Remote model \(.applicationName)",
        "JARVIS VM \(.applicationName)"
    ]

    static var intent: some AppIntent {
        UseCloudModelIntent()
    }
}

@available(iOS 16.0, *)
struct UseCloudModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Use Cloud Model"
    static let description = IntentDescription("Switch to JARVIS VM cloud model")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let remoteModels = await MainActor.run { modelManager.remoteModels }
        guard let cloudModel = remoteModels.first(where: { $0.id == ModelManager.remoteVMId }) else {
            throw IntentError("JARVIS VM cloud model not available")
        }

        // Save current as previous
        if let currentId = await MainActor.run ({ appState.currentModel?.id }) {
            UserDefaults.standard.set(currentId, forKey: "jarvis.previousModelId")
        }

        await MainActor.run { modelManager.selectModel(cloudModel) }
        await MainActor.run { appState.currentModel = cloudModel }

        return .result(
            value: "Switched to cloud model: \(cloudModel.name)",
            dialog: "Now using JARVIS VM cloud model"
        )
    }
}

/// Shortcut to list models
@available(iOS 16.0, *)
struct ListModelsShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "List Models"
    static var description: LocalizedStringResource = "Show all available JARVIS models"

    static var phrases: [LocalizedStringResource] = [
        "List models in \(.applicationName)",
        "Show \(.applicationName) models",
        "What models \(.applicationName)",
        "JARVIS models"
    ]

    static var intent: some AppIntent {
        ListModelsIntent()
    }
}

/// Shortcut to download recommended model
@available(iOS 16.0, *)
struct DownloadRecommendedModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Download Recommended"
    static var description: LocalizedStringResource = "Download the recommended model for this device"

    static var phrases: [LocalizedStringResource] = [
        "Download recommended model \(.applicationName)",
        "Get recommended model \(.applicationName)",
        "Install model \(.applicationName)"
    ]

    static var intent: some AppIntent {
        DownloadRecommendedModelIntent()
    }
}

@available(iOS 16.0, *)
struct DownloadRecommendedModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Download Recommended Model"
    static let description = IntentDescription("Download the recommended model from the catalog")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelManager = await MainActor.run { ModelManager.shared }

        // Find recommended model in catalog
        let recommendedCatalog = ModelCatalog.models.first(where: { $0.isRecommended })
        guard let catalogModel = recommendedCatalog else {
            throw IntentError("No recommended model in catalog")
        }

        // Check if already downloaded
        if let existing = await MainActor.run ({ modelManager.localModel(forCatalogModel: catalogModel) }) {
            return .result(
                value: "Model already downloaded: \(existing.name)",
                dialog: "\(existing.name) is already available"
            )
        }

        // Start download
        do {
            let downloaded = try await modelManager.downloadCatalogModel(catalogModel)
            return .result(
                value: "Downloaded \(downloaded.name) (\(String(format: "%.1f", downloaded.sizeMB)) MB)",
                dialog: "Download complete. Model ready to use."
            )
        } catch {
            throw IntentError("Download failed: \(error.localizedDescription)")
        }
    }
}
