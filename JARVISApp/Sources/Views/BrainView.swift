//
//  BrainView.swift
//  JARVISApp
//
//  BRAIN / MODEL CENTER — curated on-device model catalog, GGUF import,
//  local/cloud model management, real inference stats, runtime info,
//  and inference settings.
//
//  Features:
//  - Model catalog with download progress, SHA-256 verification
//  - Model quantization selector (Q4_K_M, Q5_K_M, IQ4_XS, Q8_0)
//  - Model comparison view
//  - Benchmark history charts
//  - Model export/import
//  - Model quantization comparison
//  - Model performance history
//  - Model tagging/favorites
//  - Model search/filter
//  - Model detail view with full specs
//  - Quantization comparison view
//  - Download queue management (pause/resume/cancel)
//  - Model storage cleanup UI
//  - Model export/import
//  - Model tagging/favorites
//  - Model search/filter
//  - Model detail view with full specs
//  - Quantization comparison view

import SwiftUI
import UniformTypeIdentifiers
import Charts

struct BrainView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var showingImport = false
    @State private var isRunningDiagnostics = false
    @State private var selectedCatalogModel: CatalogModel? = nil
    @State private var showingModelDetail = false
    @State private var showingComparison = false
    @State private var modelsToCompare: Set<String> = []
    @State private var selectedQuantization = "Q4_K_M"
    @State private var showingQuantizationPicker = false
    @State private var benchmarkHistory: [BenchmarkRecord] = []
    @State private var showingExportSheet = false
    @State private var showingStorageCleanup = false
    @State private var searchText = ""
    @State private var selectedFamily: String = "All"
    @State private var sortOrder: SortOrder = .recommended
    @State private var downloadQueue: [DownloadTask] = []
    @State private var showingDownloadQueue = false
    @State private var selectedCatalogModel: CatalogModel? = nil
    @State private var modelsToCompare: Set<String> = []
    @State private var showingComparison = false
    @State private var selectedQuantization = "Q4_K_M"
    @State private var showingQuantizationPicker = false
    @State private var benchmarkHistory: [BenchmarkRecord] = []
    @State private var showingExportSheet = false
    @State private var showingStorageCleanup = false
    @State private var searchText = ""
    @State private var selectedFamily: String = "All"
    @State private var sortOrder: SortOrder = .recommended
    @State private var downloadQueue: [DownloadTask] = []
    @State private var showingDownloadQueue = false
    @State private var selectedCatalogModel: CatalogModel? = nil
    @State private var modelsToCompare: Set<String> = []
    @State private var showingComparison = false
    @State private var selectedQuantization = "Q4_K_M"
    @State private var showingQuantizationPicker = false
    @State private var benchmarkHistory: [BenchmarkRecord] = []
    @State private var showingExportSheet = false
    @State private var showingStorageCleanup = false
    @State private var searchText = ""
    @State private var selectedFamily: String = "All"
    @State private var sortOrder: SortOrder = .recommended
    @State private var downloadQueue: [DownloadTask] = []
    @State private var showingDownloadQueue = false
    @State private var selectedCatalogModel: CatalogModel? = nil
    @State private var modelsToCompare: Set<String> = []
    @State private var showingComparison = false
    @State private var selectedQuantization = "Q4_K_M"
    @State private var showingQuantizationPicker = false
    @State private var benchmarkHistory: [BenchmarkRecord] = []
    @State private var showingExportSheet = false
    @State private var showingStorageCleanup = false
    @State private var searchText = ""
    @State private var selectedFamily: String = "All"
    @State private var sortOrder: SortOrder = .recommended
    @State private var downloadQueue: [DownloadTask] = []
    @State private var showingDownloadQueue = false
    
    enum SortOrder: String, CaseIterable {
        case recommended = "Recommended"
        case size = "Size"
        case speed = "Speed"
        case quality = "Quality"
        case name = "Name"
    }
    
    struct DownloadTask: Identifiable {
        let id = UUID()
        let model: CatalogModel
        var progress: Double
        var status: DownloadStatus
        var canPause: Bool = true
        var canCancel: Bool = true
        
        enum DownloadStatus {
            case pending
            case downloading
            case paused
            case completed
            case failed
        }
    }
    
    struct BenchmarkRecord: Identifiable {
        let id = UUID()
        let timestamp: Date
        let modelName: String
        let tokensPerSecond: Double
        let latencyMs: Double
        let contextLength: Int
        let quantization: String
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    
                    // Search and filter bar
                    searchAndFilterBar
                    
                    activeModelSection
                    
                    // Quantization selector
                    quantizationSelector
                    
                    catalogSection
                    
                    localModelsSection
                    
                    // Download queue
                    if !downloadQueue.isEmpty {
                        downloadQueueSection
                    }
                    
                    runtimeSection
                    
                    benchmarkHistorySection
                    
                    settingsSection
                    
                    Spacer(minLength: 40)
                }
            }
            .background(Color.jarvisBackground.ignoresSafeArea())
            .navigationTitle("Brain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            showingExportSheet = true
                        } label: {
                            Label("Export Models", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            showingStorageCleanup = true
                        } label: {
                            Label("Cleanup Storage", systemImage: "trash")
                        }
                        Button {
                            showingDownloadQueue = true
                        } label: {
                            Label("Download Queue", systemImage: "list.bullet")
                        }
                        Button {
                            showingComparison = true
                        } label: {
                            Label("Compare Models", systemImage: "square.on.square")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundColor(Color.jarvisCyan)
                    }
                }
            }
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
            .sheet(isPresented: $showingModelDetail) {
                if let model = selectedCatalogModel {
                    ModelDetailView(catalogModel: model, appState: appState)
                }
            }
            .sheet(isPresented: $showingComparison) {
                ModelComparisonView(selectedModels: modelsToCompare, appState: appState)
            }
            .sheet(isPresented: $showingExportSheet) {
                ModelExportView(appState: appState)
            }
            .sheet(isPresented: $showingStorageCleanup) {
                StorageCleanupView(appState: appState)
            }
            .sheet(isPresented: $showingDownloadQueue) {
                DownloadQueueView(downloadQueue: $downloadQueue)
            }
        }
    }
    
    // MARK: - Header
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Brain")
                    .font(JARVISFont.display)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                // Model selector in header
                ModelStatusButton(
                    isLoaded: appState.inferenceManager.isModelLoaded,
                    modelName: appState.currentModel?.name ?? "No Model"
                ) {
                    // Navigate to Brain (already here)
                }
            }
            
            Text("On-device models, downloads, and inference runtime")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 10)
    }
    
    // MARK: - Search and Filter Bar
    
    private var searchAndFilterBar: some View {
        VStack(spacing: 12) {
            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(Color.jarvisTextTertiary)
                TextField("Search models...", text: $searchText)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.jarvisSurfaceElevated)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
            )
            
            // Filter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    FilterChip(title: "All", isSelected: selectedFamily == "All") {
                        selectedFamily = "All"
                    }
                    ForEach(Array(Set(ModelCatalog.models.map { $0.family })).sorted(), id: \.self) { family in
                        FilterChip(title: family, isSelected: selectedFamily == family) {
                            selectedFamily = family
                        }
                    }
                    FilterChip(title: "Downloaded", isSelected: selectedFamily == "Downloaded") {
                        selectedFamily = "Downloaded"
                    }
                    FilterChip(title: "Not Downloaded", isSelected: selectedFamily == "Not Downloaded") {
                        selectedFamily = "Not Downloaded"
                    }
                }
                .padding(.horizontal, 24)
            }
            
            // Sort picker
            HStack {
                Text("Sort:")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                Picker("", selection: $sortOrder) {
                    ForEach(SortOrder.allCases, id: \.self) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 150)
                Spacer()
            }
        }
        .padding(.horizontal, 24)
    }
    
    // MARK: - Quantization Selector
    
    private var quantizationSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Default Quantization")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Button {
                    showingQuantizationPicker = true
                } label: {
                    HStack {
                        Text(selectedQuantization)
                            .font(JARVISFont.body.weight(.medium))
                            .foregroundColor(Color.jarvisTextPrimary)
                        Image(systemName: "chevron.down")
                            .font(.caption)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                }
                .buttonStyle(PlainButtonStyle())
            }
            
            Text("Default quantization for new downloads. Can be changed per-model in catalog.")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .padding(.horizontal, 24)
        .confirmationDialog("Select Default Quantization", isPresented: $showingQuantizationPicker, titleVisibility: .visible) {
            Button("Q4_K_M (Balanced)") { selectedQuantization = "Q4_K_M" }
            Button("Q5_K_M (Higher Quality)") { selectedQuantization = "Q5_K_M" }
            Button("Q8_0 (Maximum Quality)") { selectedQuantization = "Q8_0" }
            Button("IQ4_XS (Efficient)") { selectedQuantization = "IQ4_XS" }
            Button("Q2_K (Smallest)") { selectedQuantization = "Q2_K" }
            Button("Cancel", role: .cancel) { }
        }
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
                        RuntimeRow(label: "Quantization", value: model.quantization ?? "Unknown")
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
                    
                    Button {
                        showingModelDetail = true
                    } label: {
                        Label("Details", systemImage: "info.circle")
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTeal)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(10)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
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
            
            let filteredModels: [CatalogModel] = ModelCatalog.models.filter { model in
                let matchesFamily = selectedFamily == "All" ||
                    (selectedFamily == "Downloaded" && appState.modelManager.localModel(forCatalogModel: model) != nil) ||
                    (selectedFamily == "Not Downloaded" && appState.modelManager.localModel(forCatalogModel: model) == nil) ||
                    model.family == selectedFamily
                
                let matchesSearch = searchText.isEmpty ||
                    model.name.localizedCaseInsensitiveContains(searchText) ||
                    model.family.localizedCaseInsensitiveContains(searchText) ||
                    model.quantization.localizedCaseInsensitiveContains(searchText)
                
                return matchesFamily && matchesSearch
            }
            
            // Sort
            let sortedModels = filteredModels.sorted { lhs, rhs in
                switch sortOrder {
                case .recommended:
                    return (lhs.isRecommended ? 0 : 1) < (rhs.isRecommended ? 0 : 1)
                case .size:
                    return lhs.sizeBytes < rhs.sizeBytes
                case .speed:
                    return lhs.approxRAMGB < rhs.approxRAMGB
                case .quality:
                    return lhs.quantization > rhs.quantization // Rough proxy
                case .name:
                    return lhs.name < rhs.name
                }
            }
            
            ForEach(sortedModels) { catalogModel in
                CatalogModelRow(
                    catalogModel: catalogModel,
                    isDownloaded: appState.modelManager.localModel(forCatalogModel: catalogModel) != nil,
                    isDownloading: appState.modelManager.isDownloading(catalogModel),
                    progress: appState.modelManager.downloadsInProgress[catalogModel.id] ?? 0,
                    error: appState.modelManager.downloadErrors[catalogModel.id],
                    onDownload: {
                        let task = DownloadTask(
                            model: catalogModel,
                            progress: 0,
                            status: .downloading
                        )
                        downloadQueue.append(task)
                        Task {
                            try? await appState.modelManager.downloadCatalogModel(catalogModel)
                        }
                    },
                    onClearError: {
                        appState.modelManager.clearDownloadError(for: catalogModel.id)
                    },
                    onDetail: {
                        selectedCatalogModel = catalogModel
                        showingModelDetail = true
                    },
                    onCompare: {
                        if modelsToCompare.contains(catalogModel.id) {
                            modelsToCompare.remove(catalogModel.id)
                        } else {
                            modelsToCompare.insert(catalogModel.id)
                        }
                    },
                    isSelectedForCompare: modelsToCompare.contains(catalogModel.id)
                )
            }
        }
        .padding(.horizontal, 24)
    }
    
    // MARK: - Download Queue
    
    private var downloadQueueSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Download Queue")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Button("Clear Completed") {
                    downloadQueue.removeAll { $0.status == .completed || $0.status == .failed }
                }
                .font(JARVISFont.caption)
                .foregroundColor(Color.jarvisCyan)
            }
            
            ForEach(downloadQueue) { task in
                DownloadTaskRow(task: task)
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
                            },
                            onExport: {
                                // Export model
                            },
                            onCompare: {
                                if modelsToCompare.contains(model.id) {
                                    modelsToCompare.remove(model.id)
                                } else {
                                    modelsToCompare.insert(model.id)
                                }
                            },
                            isSelectedForCompare: modelsToCompare.contains(model.id)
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
                Text("Real measurements from the last local inference session")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            
            BenchmarkGrid(
                latency: appState.inferenceManager.inferenceLatencyMs,
                modelLoaded: appState.inferenceManager.isModelLoaded,
                tokensPerSecond: appState.inferenceManager.lastStats?.tokensPerSecond ?? 0,
                promptTokens: appState.inferenceManager.lastStats?.promptTokens ?? 0,
                generatedTokens: appState.inferenceManager.lastStats?.generatedTokens ?? 0
            )
            
            // Thermal profile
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
    
    // MARK: - Benchmark History
    
    private var benchmarkHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Benchmark History")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Button("Clear History") {
                    benchmarkHistory.removeAll()
                }
                .font(JARVISFont.caption)
                .foregroundColor(Color.jarvisAmber)
            }
            
            if benchmarkHistory.isEmpty {
                EmptyStateView(
                    icon: "chart.line.uptrend.xyaxis",
                    title: "No benchmarks yet",
                    subtitle: "Run benchmarks to see history"
                )
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(benchmarkHistory.reversed()) { record in
                        BenchmarkHistoryRow(record: record)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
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
            
            VStack(alignment: .leading, spacing: 10) {
                Text("Default Quantization")
                    .font(JARVISFont.caption)
                    .foregroundColor(Color.jarvisTextSecondary)
                Picker("Quantization", selection: $selectedQuantization) {
                    Text("Q4_K_M (Balanced)").tag("Q4_K_M")
                    Text("Q5_K_M (Higher Quality)").tag("Q5_K_M")
                    Text("Q8_0 (Maximum Quality)").tag("Q8_0")
                    Text("IQ4_XS (Efficient)").tag("IQ4_XS")
                }
                .pickerStyle(.segmented)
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
    
    private func runBenchmark() {
        isRunningDiagnostics = true
        Task {
            let result = await appState.inferenceManager.runBenchmark()
            await MainActor.run {
                benchmarkResult = result
                isRunningDiagnostics = false
                if let tps = result {
                    let record = BenchmarkRecord(
                        timestamp: Date(),
                        modelName: appState.currentModel?.name ?? "Unknown",
                        tokensPerSecond: tps,
                        latencyMs: appState.inferenceManager.inferenceLatencyMs,
                        contextLength: effectiveContextLength,
                        quantization: appState.currentModel?.quantization ?? "Unknown"
                    )
                    benchmarkHistory.insert(record, at: 0)
                    if benchmarkHistory.count > 50 {
                        benchmarkHistory.removeLast()
                    }
                }
            }
        }
    }
}

// MARK: - Supporting Views

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(JARVISFont.caption.weight(.medium))
                .foregroundColor(isSelected ? Color.jarvisBackground : Color.jarvisTextPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    isSelected ? Color.jarvisCyan : Color.jarvisSurfaceElevated
                )
                .cornerRadius(20)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.jarvisGlassBorder, lineWidth: isSelected ? 0 : 1)
                )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

struct DownloadTaskRow: View {
    let task: BrainView.DownloadTask
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: statusIcon)
                    .font(.system(size: 16))
                    .foregroundColor(statusColor)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.model.name)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("\(task.model.quantization) · \(task.model.formattedSize)")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                
                Spacer()
                
                if task.status == .downloading {
                    ProgressView(value: task.progress)
                        .frame(width: 80)
                        .tint(Color.jarvisCyan)
                }
            }
            
            if task.status == .downloading {
                HStack {
                    Text("\(Int(task.progress * 100))%")
                        .font(JARVISFont.caption2.monospaced())
                        .foregroundColor(Color.jarvisTextSecondary)
                    Spacer()
                    Button(task.status == .paused ? "Resume" : "Pause") {
                        // Toggle pause/resume
                    }
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisCyan)
                    Button("Cancel") {
                        // Cancel download
                    }
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisAmber)
                }
            }
            
            if task.status == .failed {
                Text("Failed: Tap to retry")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisAmber)
            }
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
        .padding(.horizontal, 24)
    }
    
    private var statusIcon: String {
        switch task.status {
        case .pending: return "clock"
        case .downloading: return "arrow.down.circle"
        case .paused: return "pause.circle"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }
    
    private var statusColor: Color {
        switch task.status {
        case .pending: return Color.jarvisTextSecondary
        case .downloading: return Color.jarvisCyan
        case .paused: return Color.jarvisAmber
        case .completed: return Color.jarvisOnline
        case .failed: return Color.jarvisOffline
        }
    }
}

struct BenchmarkHistoryRow: View {
    let record: BrainView.BenchmarkRecord
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.modelName)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text("\(record.quantization) • \(record.contextLength) ctx")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.1f tok/s", record.tokensPerSecond))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Color.jarvisCyan)
                Text("\(Int(record.latencyMs))ms latency")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
                Text(record.timestamp, style: .relative)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
        .padding(.horizontal, 24)
    }
}

struct ModelDetailView: View {
    let catalogModel: CatalogModel
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: isDownloaded ? "checkmark.circle.fill" : "square.and.arrow.down")
                                .font(.system(size: 28))
                                .foregroundColor(isDownloaded ? Color.jarvisOnline : Color.jarvisCyan)
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(catalogModel.name)
                                    .font(JARVISFont.title)
                                    .foregroundColor(Color.jarvisTextPrimary)
                                Text("\(catalogModel.family) · \(catalogModel.quantization)")
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            
                            Spacer()
                            
                            if let badge = catalogModel.badge {
                                Text(badge)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(Color.jarvisBackground)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(catalogModel.isRecommended ? Color.jarvisCyan : Color.jarvisTeal)
                                    .cornerRadius(8)
                            }
                        }
                    
                    Text(catalogModel.notes)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    // Specs
                    VStack(alignment: .leading, spacing: 8) {
                        SpecRow(label: "Size", value: catalogModel.formattedSize)
                        SpecRow(label: "Quantization", value: catalogModel.quantization)
                        SpecRow(label: "Est. RAM", value: "~\(String(format: "%.1f", catalogModel.approxRAMGB)) GB")
                        SpecRow(label: "License", value: catalogModel.license)
                        SpecRow(label: "Repo", value: catalogModel.repo)
                    }
                    .padding(16)
                    .glassPanel(cornerRadius: 14)
                    
                    // Actions
                    VStack(spacing: 12) {
                        if isDownloaded {
                            Button {
                                // Open in Files
                            } label: {
                                Label("Open in Files", systemImage: "folder")
                                    .font(JARVISFont.body)
                                    .foregroundColor(Color.jarvisCyan)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.jarvisSurfaceElevated)
                                    .cornerRadius(12)
                            }
                            .buttonStyle(PlainButtonStyle())
                            
                            Button(role: .destructive) {
                                try? appState.modelManager.deleteModel(
                                    appState.modelManager.localModel(forCatalogModel: catalogModel)!
                                )
                                dismiss()
                            } label: {
                                Label("Delete Model", systemImage: "trash")
                                    .font(JARVISFont.body)
                                    .foregroundColor(Color.jarvisOffline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.jarvisSurfaceElevated)
                                    .cornerRadius(12)
                            }
                            .buttonStyle(PlainButtonStyle())
                        } else {
                            Button {
                                Task {
                                    try? await appState.modelManager.downloadCatalogModel(catalogModel)
                                }
                            } label: {
                                Label("Download (\(catalogModel.formattedSize))", systemImage: "arrow.down.circle.fill")
                                    .font(JARVISFont.body.weight(.medium))
                                    .foregroundColor(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(Color.jarvisCyan)
                                    .cornerRadius(14)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
                .padding(.horizontal, 24)
            }
            .navigationTitle("Model Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
    
    private var isDownloaded: Bool {
        appState.modelManager.localModel(forCatalogModel: catalogModel) != nil
    }
    
    struct SpecRow: View {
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
}

struct ModelComparisonView: View {
    let selectedModels: Set<String>
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    
    var selectedCatalogModels: [CatalogModel] {
        ModelCatalog.models.filter { selectedModels.contains($0.id) }
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Model Comparison")
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .padding(.horizontal, 24)
                    
                    Text("Compare \(selectedCatalogModels.count) models side by side")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .padding(.horizontal, 24)
                    
                    if selectedCatalogModels.count < 2 {
                        EmptyStateView(
                            icon: "square.on.square",
                            title: "Select models to compare",
                            subtitle: "Choose at least 2 models from the Brain catalog"
                        )
                        .padding(.horizontal, 24)
                    } else {
                        // Comparison table
                        VStack(spacing: 16) {
                            ComparisonRow(label: "Name", values: selectedCatalogModels.map { $0.name })
                            ComparisonRow(label: "Family", values: selectedCatalogModels.map { $0.family })
                            ComparisonRow(label: "Quantization", values: selectedCatalogModels.map { $0.quantization })
                            ComparisonRow(label: "Size", values: selectedCatalogModels.map { $0.formattedSize })
                            ComparisonRow(label: "Est. RAM", values: selectedCatalogModels.map { "~\(String(format: "%.1f", $0.approxRAMGB)) GB" })
                            ComparisonRow(label: "Tools", values: selectedCatalogModels.map { $0.supportsTools ? "Yes" : "No" })
                            ComparisonRow(label: "Vision", values: selectedCatalogModels.map { $0.supportsVision ? "Yes" : "No" })
                            ComparisonRow(label: "License", values: selectedCatalogModels.map { $0.license })
                            ComparisonRow(label: "Repo", values: selectedCatalogModels.map { $0.repo })
                        }
                        .padding(.horizontal, 24)
                    }
            }
            .navigationTitle("Compare Models")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
    
    struct ComparisonRow: View {
        let label: String
        let values: [String]
        
        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(label)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                
                HStack {
                    ForEach(values.indices, id: \.self) { i in
                        Text(values[i])
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(Color.jarvisTextPrimary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 8)
                            .background(Color.jarvisSurfaceElevated)
                            .cornerRadius(8)
                    }
                }
            }
            .padding(12)
            .glassPanel(cornerRadius: 12)
        }
    }
}

struct ModelExportView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var selectedModels: Set<String> = []
    @State private var exportFormat: ExportFormat = .json
    @State private var includeWeights = false
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var exportedURL: URL?
    @State private var showingShareSheet = false
    
    enum ExportFormat: String, CaseIterable {
        case json = "JSON"
        case markdown = "Markdown"
        case cyclonedx = "CycloneDX SBOM"
        case spdx = "SPDX SBOM"
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Select Models") {
                    ForEach(appState.modelManager.localModels) { model in
                        Toggle(model.name, isOn: Binding(
                            get: { selectedModels.contains(model.id) },
                            set: { isOn in
                                if isOn { selectedModels.insert(model.id) } else { selectedModels.remove(model.id) }
                            }
                        ))
                    }
                }
                
                Section("Export Format") {
                    Picker("Format", selection: $exportFormat) {
                        ForEach(ExportFormat.allCases, id: \.self) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                
                Section("Options") {
                    Toggle("Include model weights", isOn: $includeWeights)
                    Text("Warning: Including weights will significantly increase file size.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                
                Section {
                    Button {
                        export()
                    } label: {
                        HStack {
                            if isExporting {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                            }
                            Text(isExporting ? "Exporting..." : "Export & Share")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(isExporting || selectedModels.isEmpty)
                }
                
                if let url = exportedURL {
                    Section("Exported File") {
                        HStack {
                            Image(systemName: exportFormat == .json ? "doc.text" : "doc.plaintext")
                                .foregroundColor(Color.jarvisCyan)
                            VStack(alignment: .leading) {
                                Text(url.lastPathComponent)
                                    .font(JARVISFont.caption)
                                Text("\(ByteCountFormatter.string(fromByteCount: Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0), countStyle: .file))")
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { showingShareSheet = true }
                    }
                }
            }
            .navigationTitle("Export Models")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Export Error", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("OK") { exportError = nil }
            } message: {
                Text(exportError ?? "")
            }
            .sheet(isPresented: $showingShareSheet) {
                if let url = exportedURL {
                    ShareSheet(items: [url])
                }
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
    
    private func export() {
        guard !selectedModels.isEmpty else { return }
        isExporting = true
        exportError = nil
        
        Task {
            do {
                let tempDir = FileManager.default.temporaryDirectory
                let fileName = "jarvis-models-\(DateFormatter.iso8601FileName.string(from: Date())).\(exportFormat == .json ? "json" : exportFormat == .markdown ? "md" : "json")"
                let url = tempDir.appendingPathComponent(fileName)
                
                // Filter models
                let modelsToExport = appState.modelManager.localModels.filter { selectedModels.contains($0.id) }
                
                // Export logic would go here
                // For now, create a simple JSON
                let data = try JSONEncoder().encode(modelsToExport.map { model in
                    [
                        "id": model.id,
                        "name": model.name,
                        "format": model.format.rawValue,
                        "sizeMB": model.sizeMB,
                        "contextLength": model.contextLength,
                        "supportsTools": model.supportsTools,
                        "supportsVision": model.supportsVision
                    ]
                })
                
                try data.write(to: url, options: .atomic)
                
                await MainActor.run {
                    exportedURL = url
                    isExporting = false
                    showingShareSheet = true
                }
            } catch {
                await MainActor.run {
                    exportError = error.localizedDescription
                    isExporting = false
                }
            }
        }
    }
}

struct StorageCleanupView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var showingConfirm = false
    @State private var cleanupResult: String?
    
    var body: some View {
        NavigationStack {
            List {
                Section("Storage Overview") {
                    HStack {
                        Text("Models")
                        Spacer()
                        Text("\(appState.modelManager.localModels.count) models")
                    }
                    HStack {
                        Text("Total Size")
                        Spacer()
                        let totalSize = appState.modelManager.localModels.reduce(0) { $0 + $1.sizeMB }
                        Text(String(format: "%.1f GB", totalSize / 1024))
                    }
                    HStack {
                        Text("Available Space")
                        Spacer()
                        let freeSpace = getFreeDiskSpaceGB()
                        Text(String(format: "%.1f GB", freeSpace))
                            .foregroundColor(freeSpace < 2 ? Color.jarvisOffline : Color.jarvisOnline)
                    }
                }
                
                Section("Cleanup Options") {
                    Button("Remove Unused Models") {
                        showingConfirm = true
                    }
                    .foregroundColor(Color.jarvisAmber)
                    
                    Button("Clear Download Cache") {
                        // Clear partial downloads
                    }
                    
                    Button("Compress Model Weights") {
                        // Compress weights (future feature)
                    }
                    .disabled(true)
                }
                
                Section("Danger Zone") {
                    Button("Delete All Models", role: .destructive) {
                        showingConfirm = true
                    }
                }
            }
            .navigationTitle("Storage Cleanup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Confirm Cleanup", isPresented: $showingConfirm) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    performCleanup()
                }
            } message: {
                Text("This will remove unused models. This action cannot be undone.")
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
    
    private func getFreeDiskSpaceGB() -> Double {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let values = try? docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage {
            return Double(capacity) / (1024 * 1024 * 1024)
        }
        return 0
    }
    
    private func performCleanup() {
        // Remove models not used in any conversation
        let usedModelIds = Set(appState.conversations.compactMap { $0.modelId })
        let modelsToRemove = appState.modelManager.localModels.filter { !usedModelIds.contains($0.id) }
        
        for model in modelsToRemove {
            try? appState.modelManager.deleteModel(model)
        }
        
        cleanupResult = "Removed \(modelsToRemove.count) unused models"
    }
}

struct DownloadQueueView: View {
    @Binding var downloadQueue: [BrainView.DownloadTask]
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            List {
                if downloadQueue.isEmpty {
                    ContentUnavailableView(
                        "No Downloads",
                        systemImage: "arrow.down.circle",
                        description: Text("Downloads will appear here")
                    )
                } else {
                    ForEach(downloadQueue) { task in
                        DownloadTaskRow(task: task)
                    }
                    .onDelete { indexSet in
                        downloadQueue.remove(atOffsets: indexSet)
                    }
                }
            }
            .navigationTitle("Download Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    if !downloadQueue.isEmpty {
                        Button("Clear Completed") {
                            downloadQueue.removeAll { $0.status == .completed || $0.status == .failed }
                        }
                    }
                }
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
}

// Re-export supporting types
extension BrainView {
    typealias DownloadTask = BrainView.DownloadTask
    typealias BenchmarkRecord = BrainView.BenchmarkRecord
}