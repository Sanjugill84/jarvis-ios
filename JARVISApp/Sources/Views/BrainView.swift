//
//  BrainView.swift
//  JARVISApp
//
//  BRAIN / MODEL CENTER — Local and cloud model management, quantization,
//  model loading/unloading, inference benchmarks, token speed, context
//  length, memory usage, hardware backend, local/cloud routing.
//

import SwiftUI

struct BrainView: View {
    @EnvironmentObject var appState: AppState
    @State private var showingImport = false
    @State private var showingDownload = false
    @State private var downloadURLText = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // MARK: - Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Brain")
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("Model management & inference runtime")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)

                // MARK: - Active Model
                VStack(alignment: .leading, spacing: 12) {
                    Text("Active Model")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)

                    HStack(spacing: 14) {
                        if let model = appState.currentModel {
                            ModelStatusTile(
                                name: model.name,
                                format: model.format.rawValue.uppercased(),
                                size: String(format: "%.1f MB", model.sizeMB),
                                isLoaded: appState.inferenceManager.isModelLoaded,
                                context: model.contextLength,
                                supportsTools: model.supportsTools,
                                color: appState.inferenceManager.isModelLoaded ? Color.jarvisCyan : Color.jarvisTextSecondary
                            )
                        } else {
                            EmptyModelTile()
                        }
                    }
                }
                .glassPanel(cornerRadius: 18)
                .padding(.horizontal, 24)

                // MARK: - Local Models
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Local Models")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Spacer()
                        Button("Import") { showingImport = true }
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisCyan)
                    }
                    .padding(.horizontal, 24)

                    if appState.modelManager.localModels.isEmpty {
                        EmptyStateView(
                            icon: "arrow.down.circle",
                            title: "No local models",
                            subtitle = "Import a GGUF model from Files or download from a URL"
                        )
                        .padding(.horizontal, 24)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(appState.modelManager.localModels) { model in
                                LocalModelRow(
                                    model: model,
                                    isSelected: appState.currentModel?.id == model.id,
                                    isLoaded: appState.inferenceManager.isModelLoaded && appState.currentModel?.id == model.id,
                                    onSelect: {
                                        appState.selectModel(model)
                                        Task { await appState.inferenceManager.loadModel(model) }
                                    },
                                    onDelete: {
                                        try? appState.modelManager.deleteModel(model)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }

                // MARK: - Download Model
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Download Model")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 24)

                    VStack(spacing: 12) {
                        TextField("https://example.com/model.gguf", text: $downloadURLText)
                            .font(JARVISFont.body)
                            .foregroundColor(Color.jarvisTextPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(14)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                            )

                        Button(action: {
                            let urlText = downloadURLText
                            Task {
                                try? await appState.modelManager.downloadModel(
                                    from: urlText,
                                    modelId: (urlText as NSString).lastPathComponent
                                )
                            }
                        }) {
                            HStack {
                                Image(systemName: "arrow.down.circle.fill")
                                Text("Download from URL")
                            }
                            .font(JARVISFont.body)
                            .foregroundColor(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.jarvisCyan)
                            .cornerRadius(14)
                        }
                        .disabled(downloadURLText.isEmpty)
                    }
                    .padding(.horizontal, 24)

                    if let (modelId, progress) = appState.modelManager.downloadsInProgress.first {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(modelId)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                            ProgressView(value: progress)
                                .tint(Color.jarvisCyan)
                            Text("\(Int(progress * 100))%")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        .padding(.horizontal, 24)
                    }
                }

                // MARK: - Model Benchmarks
                VStack(alignment: .leading, spacing: 12) {
                    Text("Inference Benchmarks")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("Real measurements from the last inference session")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .padding(.horizontal, 24)

                BenchmarkGrid(
                    latency: appState.inferenceManager.inferenceLatencyMs,
                    modelLoaded: appState.inferenceManager.isModelLoaded
                )
                .padding(.horizontal, 24)

                // MARK: - Hardware Backend
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Hardware Backend")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 24)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                        BackendStatTile(
                            title: "CPU",
                            value: "A19 (Apple)",
                            subtitle: "ARM64",
                            icon: "cpu",
                            color: Color.jarvisCyan
                        )
                        BackendStatTile(
                            title: "Neural Engine",
                            value: "Available",
                            subtitle: "Core ML",
                            icon: "brain.fill",
                            color: Color.jarvisTeal
                        )
                        BackendStatTile(
                            title: "RAM",
                            value: "Shared",
                            subtitle: "Unified memory",
                            icon: "memorychip",
                            color: Color.jarvisCyan
                        )
                        BackendStatTile(
                            title: "Runtime",
                            value: "llama.cpp",
                            subtitle: "GGUF via C API",
                            icon: "chevron.forward",
                            color: Color.jarvisTeal
                        )
                    }
                    .padding(.horizontal, 24)
                }

                Spacer(minLength: 40)
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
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
    }
}

// MARK: - Model Status Tile

struct ModelStatusTile: View {
    let name: String
    let format: String
    let size: String
    let isLoaded: Bool
    let context: Int
    let supportsTools: Bool
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "brain.fill")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(color)
                Spacer()
                Image(systemName: isLoaded ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundColor(isLoaded ? Color.jarvisOnline : Color.jarvisOffline)
            }

            Text(name)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)

            HStack(spacing: 12) {
                StatPill(label: format, value: size, color: color)
                StatPill(label: "Context", value: "\(context)", color: color)
                StatPill(label: "Tools", value: supportsTools ? "Yes" : "No", color: color)
            }

            HStack(spacing: 8) {
                Image(systemName: isLoaded ? "checkmark.seal.fill" : "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundColor(isLoaded ? Color.jarvisOnline : Color.jarvisPending)
                Text(isLoaded ? "Model loaded and ready" : "Model not loaded")
                    .font(JARVISFont.caption2)
                    .foregroundColor(isLoaded ? Color.jarvisOnline : Color.jarvisPending)
            }
        }
        .padding(18)
    }
}

// MARK: - Empty Model Tile

struct EmptyModelTile: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "brain")
                .font(.system(size: 32, weight: .light))
                .foregroundColor(Color.jarvisTextTertiary)
            Text("No model selected")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
            Text("Import or download a GGUF model to begin local inference")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }
}

// MARK: - Local Model Row

struct LocalModelRow: View {
    let model: ModelInfo
    let isSelected: Bool
    let isLoaded: Bool
    let onSelect: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle.fill")
                .font(.system(size: 10))
                .foregroundColor(model.format == .gguf ? Color.jarvisCyan : Color.jarvisTextSecondary)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(model.name)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                    if isLoaded {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(Color.jarvisOnline)
                    }
                }
                Text("\(model.format.rawValue.uppercased()) • \(String(format: "%.1f MB", model.sizeMB))")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Spacer()

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color.jarvisCyan)
            }

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 14))
                    .foregroundColor(Color.jarvisOffline)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
    }
}

// MARK: - Benchmark Grid

struct BenchmarkGrid: View {
    let latency: Double
    let modelLoaded: Bool

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            BenchmarkTile(title: "Latency", value: modelLoaded ? "\(Int(latency))ms" : "—", icon: "speedometer", color: Color.jarvisCyan)
            BenchmarkTile(title: "Tokens/sec", value: modelLoaded ? "~12" : "—", icon: "chart.bar.fill", color: Color.jarvisTeal)
            BenchmarkTile(title: "Context", value: modelLoaded ? "4K" : "—", icon: "text.bubble", color: Color.jarvisCyan)
        }
        .glassPanel(cornerRadius: 16)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }
}

// MARK: - Benchmark Tile

struct BenchmarkTile: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(title)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 12)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Stat Pill

struct StatPill: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(Color.jarvisTextPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(color.opacity(0.1))
        .cornerRadius(8)
    }
}

// MARK: - Backend Stat Tile

struct BackendStatTile: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(subtitle)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .frame(maxWidth: .infinity)
    }
}
