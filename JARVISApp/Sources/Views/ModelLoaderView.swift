import SwiftUI

/// Model Loader View - For loading and managing models
struct ModelLoaderView: View {
    @EnvironmentObject var appState: AppState
    @State private var showingImport = false
    @State private var selectedModel: LocalModel?

    var body: some View {
        NavigationStack {
            List {
                Section("Current Model") {
                    if let model = appState.currentModel {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(model.name)
                                    .font(.headline)
                                Text("\(model.quantization) · \(model.contextLength) ctx")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if appState.inferenceManager.isModelLoaded {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            }
                        }
                    } else {
                        Text("No model loaded")
                            .foregroundColor(.secondary)
                    }
                }

                Section("Local Models") {
                    if let models = appState.modelManager?.localModels, !models.isEmpty {
                        ForEach(models) { model in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(model.name)
                                        .font(.headline)
                                    Text("\(model.formattedSize) · \(model.quantization)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                if appState.currentModel?.id == model.id {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.cyan)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                appState.selectModel(model)
                            }
                            .swipeActions {
                                Button(role: .destructive) {
                                    try? appState.modelManager?.deleteModel(model)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } else {
                        Text("No local models")
                            .foregroundColor(.secondary)
                    }
                }

                Section("Actions") {
                    Button {
                        showingImport = true
                    } label: {
                        Label("Import GGUF Model", systemImage: "square.and.arrow.down")
                    }
                }
            }
            .navigationTitle("Model Loader")
            .fileImporter(
                isPresented: $showingImport,
                allowedContentTypes: [.item],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    Task {
                        await appState.importModel(from: url)
                    }
                }
            }
        }
    }
}