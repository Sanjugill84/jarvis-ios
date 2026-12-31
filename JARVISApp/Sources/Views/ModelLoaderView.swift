//
//  ModelLoaderView.swift
//  JARVISApp
//
//  Legacy model management view — retained for compatibility.
//  New Brain view (BrainView) provides a richer experience with catalog,
//  downloads, and runtime stats. This view is kept for existing navigation
//  paths and tests.
//

import SwiftUI
import UniformTypeIdentifiers

struct ModelLoaderView: View {
    @EnvironmentObject var appState: AppState
    @State private var showingImport = false
    @State private var showingDownloadURL = false
    @State private var downloadURLText = ""

    var body: some View {
        List {
            Section("Local Models") {
                if appState.modelManager.localModels.isEmpty {
                    Text("No local models installed.")
                        .foregroundColor(Color.jarvisTextSecondary)
                        .italic()
                } else {
                    ForEach(appState.modelManager.localModels) { model in
                        ModelRow(model: model, isSelected: appState.currentModel?.id == model.id)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                appState.selectModel(model)
                            }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            let model = appState.modelManager.localModels[index]
                            try? appState.modelManager.deleteModel(model)
                        }
                    }
                }
            }

            Section("Add Model") {
                Button("Import from Files...") {
                    showingImport = true
                }
                Button("Download from URL...") {
                    showingDownloadURL = true
                }
            }

            Section("Status") {
                HStack {
                    Text("Selected")
                    Spacer()
                    Text(appState.currentModel?.name ?? "None")
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                HStack {
                    Text("Loaded")
                    Spacer()
                    Image(systemName: appState.inferenceManager.isModelLoaded ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundColor(appState.inferenceManager.isModelLoaded ? Color.jarvisOnline : Color.jarvisOffline)
                }
                if let progress = appState.modelManager.downloadsInProgress.first {
                    HStack {
                        Text(progress.key)
                        Spacer()
                        ProgressView(value: progress.value)
                        Text("\(Int(progress.value * 100))%")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                }
            }
        }
        .navigationTitle("Models")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .fileImporter(
            isPresented: $showingImport,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                Task {
                    try? await appState.modelManager.importModel(from: url)
                }
            }
        }
        .alert("Download Model", isPresented: $showingDownloadURL) {
            TextField("Model URL", text: $downloadURLText)
            Button("Cancel", role: .cancel) { }
            Button("Download") {
                let urlText = downloadURLText
                Task {
                    try? await appState.modelManager.downloadModel(
                        from: urlText, modelId: (urlText as NSString).lastPathComponent)
                }
            }
        } message: {
            Text("Enter a direct URL to a .gguf model file")
        }
    }
}

struct ModelRow: View {
    let model: ModelInfo
    let isSelected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(model.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(Color.jarvisTextPrimary)
                    if model.isLoaded {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(Color.jarvisOnline)
                            .font(.caption)
                    }
                }
                Text("\(model.format.rawValue.uppercased()) • \(String(format: "%.1f", model.sizeMB)) MB")
                    .font(.caption)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundColor(Color.jarvisCyan)
            }
        }
        .padding(.vertical, 2)
    }
}