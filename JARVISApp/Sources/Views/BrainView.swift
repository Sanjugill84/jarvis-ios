//
//  BrainView.swift
//  JARVISApp
//
//  BRAIN / MODEL CENTER — curated on-device model catalog, GGUF import,
//  local/cloud model management, real inference stats, runtime info,
//  and inference settings.
//

import SwiftUI

struct BrainView: View {
    @EnvironmentObject var appState: AppState
    @State private var showingImport = false
    @State private var isRunningDiagnostics = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header

                activeModelSection
                catalogSection
                localModelsSection
                runtimeSection
                settingsSection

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
                    await appState.importModel(from: url)
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Brain")
                .font(JARVISFont.display)
                .foregroundColor(Color.jarvisTextPrimary)
            Text("On-device models, downloads, and inference runtime")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }

    // MARK: - Active Model

    private var activeModelSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Active Model")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)

            if let model = appState.currentModel {
                ModelStatusTile(
                    name: model.name,
                    format: model.format.rawValue.uppercased(),
                    size: model.isLocal ? String(format: "%.0f MB", model.sizeMB) : "Cloud",
                    isLoaded: appState.inferenceManager.isModelLoaded,
                    context: effectiveContextLength,
                    supportsTools: model.supportsTools,
                    color: appState.inferenceManager.isModelLoaded ? Color.jarvisCyan : Color.jarvisTextSecondary
                )

                if let runtime = appState.inferenceManager.runtimeInfo {
                    VStack(alignment: .leading, spacing: 6) {
                        RuntimeRow(label: "Architecture", value: runtime.architecture.isEmpty ? "—" : runtime.architecture)
                        RuntimeRow(label: "Parameters", value: parameterCountText(runtime.parameterCount))
                        RuntimeRow(label: "Context", value: "\(runtime.contextLength) tokens (trained: \(runtime.contextTrain > 0 ? "\(runtime.contextTrain)" : "n/a"))")
                        RuntimeRow(label: "GPU offload", value: runtime.gpuOffloadSupported ? "Supported" : "CPU only")
                        RuntimeRow(label: "Load time", value: String(format: "%.0f ms", runtime.loadTimeMs))
                        RuntimeRow(label: "Qwen 3.5 template", value: runtime.isQwen35 ? "Detected" : "Fallback")
                    }
                    .padding(.top, 4)
                }

                if let error = appState.inferenceManager.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisAmber)
                }

                if let status = appState.inferenceManager.statusMessage {
                    Label(status, systemImage: "arrow.triangle.2.circlepath")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisCyan)
                }

                HStack(spacing: 12) {
                    Button {
                        appState.reloadCurrentModel()
                    } label: {
                        Label("Reload", systemImage: "arrow.clockwise")
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisCyan)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(10)
                    }
                    .buttonStyle(PlainButtonStyle())

                    Button {
                        Task {
                            isRunningDiagnostics = true
                            _ = await appState.runDiagnostics()
                            isRunningDiagnostics = false
                        }
                    } label: {
                        Label("Benchmark", systemImage: "speedometer")
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTeal)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(10)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .disabled(isRunningDiagnostics || !appState.inferenceManager.isModelLoaded)

                    if isRunningDiagnostics {
                        ProgressView()
                            .scaleEffect(0.8)
                            .tint(Color.jarvisCyan)
                    }
                }
            } else {
                EmptyModelTile()
            }
        }
        .glassPanel(cornerRadius: 18)
        .padding(.horizontal, 24)
    }

    // MARK: - Catalog

    private var catalogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Curated Models")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Text("Qwen 3.5 Abliterated · GGUF")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }

            Text("Verified uncensored on-device models. Downloads are checksum-validated before use.")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)

            ForEach(ModelCatalog.models) { catalogModel in
                CatalogModelRow(
                    catalogModel: catalogModel,
                    isDownloaded: appState.modelManager.localModel(forCatalogModel: catalogModel) != nil,
                    isDownloading: appState.modelManager.isDownloading(catalogModel),
                    progress: appState.modelManager.downloadsInProgress[catalogModel.id] ?? 0,
                    error: appState.modelManager.downloadErrors[catalogModel.id],
                    onDownload: {
                        Task {
                            try? await appState.modelManager.downloadCatalogModel(catalogModel)
                        }
                    },
                    onClearError: {
                        appState.modelManager.clearDownloadError(for: catalogModel.id)
                    }
                )
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Local Models

    private var localModelsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Installed Models")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Button {
                    showingImport = true
                } label: {
                    Label("Import GGUF", systemImage: "square.and.arrow.down")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisCyan)
                }
                .buttonStyle(PlainButtonStyle())
            }

            if appState.modelManager.localModels.isEmpty {
                EmptyStateView(
                    icon: "arrow.down.circle",
                    title: "No local models",
                    subtitle: "Download a curated model above or import a .gguf file from Files"
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(appState.modelManager.localModels) { model in
                        LocalModelRow(
                            model: model,
                            isSelected: appState.currentModel?.id == model.id,
                            isLoaded: appState.inferenceManager.isModelLoaded && appState.currentModel?.id == model.id,
                            onSelect: {
                                appState.selectModel(model)
                            },
                            onDelete: {
                                try? appState.modelManager.deleteModel(model)
                            }
                        )
                    }
                }
            }

            // Remote cloud model
            HStack(spacing: 12) {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Color.jarvisTeal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("JARVIS VM (Cloud)")
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("Remote · Tailscale REST · uses MCP token")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                Spacer()
                if appState.currentModel?.id == ModelManager.remoteVMId {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color.jarvisCyan)
                }
            }
            .padding(14)
            .glassPanel(cornerRadius: 14)
            .contentShape(Rectangle())
            .onTapGesture {
                if let remote = appState.modelManager.remoteModels.first(where: { $0.id == ModelManager.remoteVMId }) {
                    appState.selectModel(remote)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Runtime / Benchmarks

    private var runtimeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Inference Benchmarks")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                if appState.inferenceManager.isModelLoaded && !appState.inferenceManager.isGenerating {
                    Button {
                        runBenchmark()
                    } label: {
                        Label("Run Benchmark", systemImage: "speedometer")
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTeal)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                } else if isBenchmarking {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(Color.jarvisCyan)
                }
            }

            Text("Real measurements from the last local inference session")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)

            BenchmarkGrid(
                latency: appState.inferenceManager.inferenceLatencyMs,
                modelLoaded: appState.inferenceManager.isModelLoaded,
                tokensPerSecond: appState.inferenceManager.lastStats?.tokensPerSecond ?? 0,
                promptTokens: appState.inferenceManager.lastStats?.promptTokens ?? 0,
                generatedTokens: appState.inferenceManager.lastStats?.generatedTokens ?? 0
            )

            // Thermal / sustained performance info
            if let runtime = appState.inferenceManager.runtimeInfo {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Thermal Profile")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                    HStack(spacing: 16) {
                        ThermalBadge(label: "Burst Speed", value: "\(Int(runtime.tokensPerSecond ?? 0)) tok/s", color: Color.jarvisCyan)
                        ThermalBadge(label: "Sustained (est.)", value: "\(Int((runtime.tokensPerSecond ?? 0) * 0.6)) tok/s", color: Color.jarvisAmber)
                        ThermalBadge(label: "Power", value: "~\(runtime.gpuOffloadSupported ? "24" : "12") W", color: Color.jarvisTeal)
                    }
                    Text("GPU backends throttle ~40-50% after 60s. ANE/CoreML maintains ~67% but slower peak.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(12)
                .glassPanel(cornerRadius: 10)
            }
        }
        .padding(.horizontal, 24)
    }

    @State private var isBenchmarking = false
    @State private var benchmarkResult: Double?

    private func runBenchmark() {
        isBenchmarking = true
        benchmarkResult = nil
        Task {
            let result = await appState.inferenceManager.runBenchmark()
            await MainActor.run {
                benchmarkResult = result
                isBenchmarking = false
            }
        }
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Inference Settings")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)

            VStack(alignment: .leading, spacing: 10) {
                Text("Context Length")
                    .font(JARVISFont.caption)
                    .foregroundColor(Color.jarvisTextSecondary)
                Picker("Context", selection: Binding(
                    get: { InferenceSettings.shared.contextLength },
                    set: { InferenceSettings.shared.contextLength = $0 }
                )) {
                    ForEach(InferenceSettings.shared.contextOptions, id: \.self) { option in
                        Text("\(option)").tag(option)
                    }
                }
                .pickerStyle(.segmented)

                Text("Larger contexts use more memory. The model reloads automatically when this changes.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
            .padding(14)
            .glassPanel(cornerRadius: 14)

            Text("More sampling controls live in Settings → Inference.")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Helpers

    private var effectiveContextLength: Int {
        appState.inferenceManager.runtimeInfo?.contextLength ?? InferenceSettings.shared.contextLength
    }

    private func parameterCountText(_ count: UInt64) -> String {
        if count >= 1_000_000_000 {
            return String(format: "%.2f B", Double(count) / 1_000_000_000)
        }
        if count >= 1_000_000 {
            return String(format: "%.0f M", Double(count) / 1_000_000)
        }
        return "\(count)"
    }
}

// MARK: - Runtime Row

struct RuntimeRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(Color.jarvisTextPrimary)
        }
    }
}

// MARK: - Catalog Model Row

struct CatalogModelRow: View {
    let catalogModel: CatalogModel
    let isDownloaded: Bool
    let isDownloading: Bool
    let progress: Double
    let error: String?
    let onDownload: () -> Void
    let onClearError: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: isDownloaded ? "checkmark.circle.fill" : "square.and.arrow.down")
                    .font(.system(size: 18))
                    .foregroundColor(isDownloaded ? Color.jarvisOnline : Color.jarvisCyan)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(catalogModel.name)
                            .font(JARVISFont.body)
                            .foregroundColor(Color.jarvisTextPrimary)
                        if let badge = catalogModel.badge {
                            Text(badge)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(Color.jarvisBackground)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(catalogModel.isRecommended ? Color.jarvisCyan : Color.jarvisTeal)
                                .cornerRadius(6)
                        }
                    }
                    Text("\(catalogModel.quantization) · \(catalogModel.formattedSize) · ~\(String(format: "%.1f", catalogModel.approxRAMGB)) GB RAM")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                    Text(catalogModel.notes)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()

                if isDownloaded {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color.jarvisOnline)
                } else if !isDownloading {
                    Button(action: onDownload) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 24))
                            .foregroundColor(Color.jarvisCyan)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }

            if isDownloading {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: progress)
                        .tint(Color.jarvisCyan)
                    Text("\(Int(progress * 100))% · verifying SHA-256 and size")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
            }

            if let error {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(Color.jarvisAmber)
                    Text(error)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisAmber)
                    Spacer()
                    Button("Dismiss", action: onClearError)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
            }
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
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
            Text("Download a curated model or import a GGUF file to begin local inference")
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
    var tokensPerSecond: Double = 0
    var promptTokens: Int = 0
    var generatedTokens: Int = 0

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            BenchmarkTile(
                title: "Latency",
                value: modelLoaded && latency > 0 ? "\(Int(latency))ms" : "—",
                icon: "speedometer",
                color: Color.jarvisCyan
            )
            BenchmarkTile(
                title: "Tokens/sec",
                value: modelLoaded && tokensPerSecond > 0 ? String(format: "%.1f", tokensPerSecond) : "—",
                icon: "chart.bar.fill",
                color: Color.jarvisTeal
            )
            BenchmarkTile(
                title: "Tokens",
                value: generatedTokens > 0 ? "\(generatedTokens)/\(promptTokens + generatedTokens)" : "—",
                icon: "text.bubble",
                color: Color.jarvisCyan
            )
        }
        .glassPanel(cornerRadius: 16)
        .padding(.bottom, 8)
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
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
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

// MARK: - Thermal Badge

struct ThermalBadge: View {
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.1))
        .cornerRadius(8)
    }
}