//
//  BenchmarkStore.swift
//  JARVISApp
//
//  Benchmark history persistence with PP/TG/Memory/Thermal/Battery metrics.
//  Supports model + settings + device metadata, leaderboard sync.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import SwiftData
import os.log

// Disambiguate SyncStatus (BenchmarkStore.SyncStatus vs ConversationStore.SyncStatus vs SecureSyncEngine.SyncStatus)
typealias BenchmarkSyncStatus = SyncStatus

// MARK: - Benchmark Schema

/// SwiftData model for a benchmark run with full metrics.
@Model
public final class BenchmarkRecord: Identifiable, Sendable {
    // Primary identifier
    @Attribute(.unique) public var id: UUID
    
    // Model & configuration
    public var modelId: String
    public var modelName: String
    public var quantization: String
    public var modelSizeMB: Double
    
    // Inference settings used
    public var temperature: Double
    public var topP: Double
    public var topK: Int
    public var contextSize: Int
    public var gpuLayers: Int
    public var flashAttention: Bool
    public var kvCacheType: String
    public var batchSize: Int
    public var cpuThreads: Int
    public var speculativeDecoding: Bool
    public var draftModelId: String?
    
    // Benchmark configuration
    public var benchmarkMode: BenchmarkMode
    public var promptTokens: Int
    public var generationTokens: Int
    public var numRuns: Int
    
    // Results - Prompt Processing (PP)
    public var ppTokensPerSecond: Double
    public var ppLatencyMs: Double
    public var ppPeakMemoryMB: Double
    
    // Results - Token Generation (TG)
    public var tgTokensPerSecond: Double
    public var tgLatencyMs: Double
    public var tgPeakMemoryMB: Double
    
    // Results - Memory
    public var peakRAMUsageMB: Double
    public var kvCacheSizeMB: Double
    public var modelLoadTimeMs: Double
    
    // Results - Thermal
    public var thermalThrottled: Bool
    public var sustainedTGTokensPerSecond: Double?
    public var thermalTestDurationSeconds: Double?
    public var maxTemperatureCelsius: Double?
    
    // Results - Battery
    public var batteryDrainMah: Double?
    public var batteryDrainPer1kTokens: Double?
    
    // Device metadata
    public var deviceModel: String
    public var deviceName: String
    public var iOSVersion: String
    public var totalRAMGB: Double
    public var neuralEngineTOPS: Double
    public var metalVersion: String
    public var chipModel: String
    
    // Timestamps
    public var startedAt: Date
    public var completedAt: Date
    public var durationSeconds: Double
    
    // Sync & leaderboard
    public var syncStatus: BenchmarkSyncStatus
    public var lastSyncedAt: Date?
    public var leaderboardSubmitted: Bool
    public var leaderboardScore: Double?
    public var leaderboardRank: Int?
    
    // User annotations
    public var notes: String?
    public var tags: [String]
    public var isFavorite: Bool
    
    public init(
        id: UUID = UUID(),
        modelId: String,
        modelName: String,
        quantization: String,
        modelSizeMB: Double,
        temperature: Double,
        topP: Double,
        topK: Int,
        contextSize: Int,
        gpuLayers: Int,
        flashAttention: Bool,
        kvCacheType: String,
        batchSize: Int,
        cpuThreads: Int,
        speculativeDecoding: Bool,
        draftModelId: String? = nil,
        benchmarkMode: BenchmarkMode = .standard,
        promptTokens: Int = 128,
        generationTokens: Int = 128,
        numRuns: Int = 3,
        ppTokensPerSecond: Double,
        ppLatencyMs: Double,
        ppPeakMemoryMB: Double,
        tgTokensPerSecond: Double,
        tgLatencyMs: Double,
        tgPeakMemoryMB: Double,
        peakRAMUsageMB: Double,
        kvCacheSizeMB: Double,
        modelLoadTimeMs: Double,
        thermalThrottled: Bool = false,
        sustainedTGTokensPerSecond: Double? = nil,
        thermalTestDurationSeconds: Double? = nil,
        maxTemperatureCelsius: Double? = nil,
        batteryDrainMah: Double? = nil,
        batteryDrainPer1kTokens: Double? = nil,
        deviceModel: String = UIDevice.current.model,
        deviceName: String = UIDevice.current.name,
        iOSVersion: String = UIDevice.current.systemVersion,
        totalRAMGB: Double = 0,
        neuralEngineTOPS: Double = 0,
        metalVersion: String = "",
        chipModel: String = "",
        notes: String? = nil,
        tags: [String] = []
    ) {
        self.id = id
        self.modelId = modelId
        self.modelName = modelName
        self.quantization = quantization
        self.modelSizeMB = modelSizeMB
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.contextSize = contextSize
        self.gpuLayers = gpuLayers
        self.flashAttention = flashAttention
        self.kvCacheType = kvCacheType
        self.batchSize = batchSize
        self.cpuThreads = cpuThreads
        self.speculativeDecoding = speculativeDecoding
        self.draftModelId = draftModelId
        self.benchmarkMode = benchmarkMode
        self.promptTokens = promptTokens
        self.generationTokens = generationTokens
        self.numRuns = numRuns
        self.ppTokensPerSecond = ppTokensPerSecond
        self.ppLatencyMs = ppLatencyMs
        self.ppPeakMemoryMB = ppPeakMemoryMB
        self.tgTokensPerSecond = tgTokensPerSecond
        self.tgLatencyMs = tgLatencyMs
        self.tgPeakMemoryMB = tgPeakMemoryMB
        self.peakRAMUsageMB = peakRAMUsageMB
        self.kvCacheSizeMB = kvCacheSizeMB
        self.modelLoadTimeMs = modelLoadTimeMs
        self.thermalThrottled = thermalThrottled
        self.sustainedTGTokensPerSecond = sustainedTGTokensPerSecond
        self.thermalTestDurationSeconds = thermalTestDurationSeconds
        self.maxTemperatureCelsius = maxTemperatureCelsius
        self.batteryDrainMah = batteryDrainMah
        self.batteryDrainPer1kTokens = batteryDrainPer1kTokens
        self.deviceModel = deviceModel
        self.deviceName = deviceName
        self.iOSVersion = iOSVersion
        self.totalRAMGB = totalRAMGB
        self.neuralEngineTOPS = neuralEngineTOPS
        self.metalVersion = metalVersion
        self.chipModel = chipModel
        self.startedAt = Date()
        self.completedAt = Date()
        self.durationSeconds = 0
        self.syncStatus = .pending
        self.leaderboardSubmitted = false
        self.notes = notes
        self.tags = tags
        self.isFavorite = false
    }
}

/// Benchmark mode enumeration.
public enum BenchmarkMode: String, Codable, CaseIterable, Sendable {
    case quick = "quick"           // 64 tokens, 1 run
    case standard = "standard"     // 128 tokens, 3 runs, median
    case sustained = "sustained"   // 512 tokens, 10 min
    case thermal = "thermal"       // Continuous until throttle
    case battery = "battery"       // Battery drain measurement
    
    public var description: String {
        switch self {
        case .quick: return "Quick (64 tokens, 1 run)"
        case .standard: return "Standard (128 tokens, 3 runs, median)"
        case .sustained: return "Sustained (512 tokens, 10 min)"
        case .thermal: return "Thermal (until throttle)"
        case .battery: return "Battery (drain per 1k tokens)"
        }
    }
    
    public var estimatedDurationSeconds: Int {
        switch self {
        case .quick: return 30
        case .standard: return 120
        case .sustained: return 600
        case .thermal: return 1800
        case .battery: return 300
        }
    }
}

/// Sync status for benchmark records.
public enum SyncStatus: String, Codable, Sendable {
    case synced = "synced"
    case pending = "pending"
    case conflict = "conflict"
    case error = "error"
}

// MARK: - Benchmark Store

/// Thread-safe benchmark store with analytics and leaderboard support.
@MainActor
public final class BenchmarkStore: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = BenchmarkStore()
    
    // MARK: - Properties
    
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let logger = Logger(subsystem: "com.jarvis.app", category: "BenchmarkStore")
    
    @Published public private(set) var benchmarks: [BenchmarkRecord] = []
    @Published public private(set) var isLoading = false
    @Published public private(set) var error: Error?
    
    // MARK: - Initialization
    
    private init() {
        let schema = Schema([BenchmarkRecord.self])
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true,
            groupContainer: .identifier("group.com.jarvis.app"),
            cloudKitDatabase: .private("iCloud.com.jarvis.app")
        )
        
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [config])
            self.modelContext = ModelContext(modelContainer)
            self.modelContext.autosaveEnabled = true
            
            Task { await loadBenchmarks() }
            logger.info("BenchmarkStore initialized successfully")
        } catch {
            self.logger.error("Failed to initialize BenchmarkStore: \(error.localizedDescription)")
            fatalError("Failed to initialize BenchmarkStore: \(error)")
        }
    }
    
    // MARK: - Public API
    
    /// Load all benchmarks.
    public func loadBenchmarks() async {
        isLoading = true
        error = nil
        
        do {
            let descriptor = FetchDescriptor<BenchmarkRecord>(
                sortBy: [SortDescriptor(\.completedAt, order: .reverse)]
            )
            benchmarks = try modelContext.fetch(descriptor)
            logger.debug("Loaded \(self.benchmarks.count) benchmarks")
        } catch {
            self.error = error
            logger.error("Failed to load benchmarks: \(error.localizedDescription)")
        }
        
        isLoading = false
    }
    
    /// Save a new benchmark result.
    @discardableResult
    public func saveBenchmark(_ benchmark: BenchmarkRecord) -> BenchmarkRecord {
        modelContext.insert(benchmark)
        saveContext()
        
        benchmarks.insert(benchmark, at: 0)
        logger.info("Saved benchmark: \(benchmark.id) - \(benchmark.modelName) \(benchmark.quantization)")
        
        return benchmark
    }
    
    /// Update an existing benchmark.
    public func updateBenchmark(_ benchmark: BenchmarkRecord) {
        benchmark.syncStatus = .pending
        saveContext()
        objectWillChange.send()
    }
    
    /// Delete a benchmark.
    public func deleteBenchmark(_ benchmark: BenchmarkRecord) {
        modelContext.delete(benchmark)
        saveContext()
        benchmarks.removeAll { $0.id == benchmark.id }
        logger.info("Deleted benchmark: \(benchmark.id)")
    }
    
    /// Get benchmark by ID.
    public func getBenchmark(id: UUID) -> BenchmarkRecord? {
        return benchmarks.first { $0.id == id }
    }
    
    /// Get benchmarks for a specific model.
    public func getBenchmarks(for modelId: String) -> [BenchmarkRecord] {
        return benchmarks.filter { $0.modelId == modelId }
    }
    
    /// Get benchmarks for a specific quantization.
    public func getBenchmarks(quantization: String) -> [BenchmarkRecord] {
        return benchmarks.filter { $0.quantization == quantization }
    }
    
    /// Get favorite benchmarks.
    public var favoriteBenchmarks: [BenchmarkRecord] {
        return benchmarks.filter { $0.isFavorite }
    }
    
    /// Toggle favorite status.
    public func toggleFavorite(_ benchmark: BenchmarkRecord) {
        benchmark.isFavorite.toggle()
        benchmark.syncStatus = .pending
        saveContext()
    }
    
    /// Add tags to a benchmark.
    public func addTags(_ tags: [String], to benchmark: BenchmarkRecord) {
        var existingTags = Set(benchmark.tags)
        existingTags.formUnion(tags)
        benchmark.tags = Array(existingTags)
        benchmark.syncStatus = .pending
        saveContext()
    }
    
    // MARK: - Analytics
    
    /// Get best TG (token generation) score for a model.
    public func bestTGScore(for modelId: String) -> BenchmarkRecord? {
        return getBenchmarks(for: modelId)
            .max { $0.tgTokensPerSecond < $1.tgTokensPerSecond }
    }
    
    /// Get best PP (prompt processing) score for a model.
    public func bestPPScore(for modelId: String) -> BenchmarkRecord? {
        return getBenchmarks(for: modelId)
            .max { $0.ppTokensPerSecond < $1.ppTokensPerSecond }
    }
    
    /// Get leaderboard data for a model (top 10).
    public func getLeaderboard(for modelId: String, limit: Int = 10) -> [BenchmarkRecord] {
        return getBenchmarks(for: modelId)
            .sorted { $0.tgTokensPerSecond > $1.tgTokensPerSecond }
            .prefix(limit)
            .map { $0 }
    }
    
    /// Get global leaderboard (all models, top TG).
    public func getGlobalLeaderboard(limit: Int = 50) -> [BenchmarkRecord] {
        return benchmarks
            .sorted { $0.tgTokensPerSecond > $1.tgTokensPerSecond }
            .prefix(limit)
            .map { $0 }
    }
    
    /// Get benchmark statistics for a model.
    public struct ModelBenchmarkStats: Sendable {
        public let modelId: String
        public let modelName: String
        public let quantization: String
        public let runCount: Int
        public let avgTG: Double
        public let maxTG: Double
        public let minTG: Double
        public let avgPP: Double
        public let avgMemoryMB: Double
        public let avgBatteryPer1kTokens: Double?
        public let thermalThrottleRate: Double
        public let bestSettings: BestSettings?
        
        public struct BestSettings: Sendable {
            public let gpuLayers: Int
            public let flashAttention: Bool
            public let kvCacheType: String
            public let batchSize: Int
            public let cpuThreads: Int
            public let speculativeDecoding: Bool
        }
    }
    
    public func getModelStats(modelId: String, quantization: String? = nil) -> ModelBenchmarkStats? {
        var filtered = getBenchmarks(for: modelId)
        if let quantization = quantization {
            filtered = filtered.filter { $0.quantization == quantization }
        }
        
        guard !filtered.isEmpty else { return nil }
        
        let tgScores = filtered.map { $0.tgTokensPerSecond }
        let ppScores = filtered.map { $0.ppTokensPerSecond }
        let memoryUsages = filtered.map { $0.peakRAMUsageMB }
        let batteryDrains = filtered.compactMap { $0.batteryDrainPer1kTokens }
        let throttledCount = filtered.filter { $0.thermalThrottled }.count
        
        // Find best settings (highest TG)
        let bestBenchmark = filtered.max { $0.tgTokensPerSecond < $1.tgTokensPerSecond }
        let bestSettings: ModelBenchmarkStats.BestSettings?
        if let best = bestBenchmark {
            bestSettings = ModelBenchmarkStats.BestSettings(
                gpuLayers: best.gpuLayers,
                flashAttention: best.flashAttention,
                kvCacheType: best.kvCacheType,
                batchSize: best.batchSize,
                cpuThreads: best.cpuThreads,
                speculativeDecoding: best.speculativeDecoding
            )
        } else {
            bestSettings = nil
        }
        
        return ModelBenchmarkStats(
            modelId: modelId,
            modelName: filtered.first?.modelName ?? "",
            quantization: quantization ?? filtered.first?.quantization ?? "",
            runCount: filtered.count,
            avgTG: tgScores.reduce(0, +) / Double(tgScores.count),
            maxTG: tgScores.max() ?? 0,
            minTG: tgScores.min() ?? 0,
            avgPP: ppScores.reduce(0, +) / Double(ppScores.count),
            avgMemoryMB: memoryUsages.reduce(0, +) / Double(memoryUsages.count),
            avgBatteryPer1kTokens: batteryDrains.isEmpty ? nil : batteryDrains.reduce(0, +) / Double(batteryDrains.count),
            thermalThrottleRate: Double(throttledCount) / Double(filtered.count),
            bestSettings: bestSettings
        )
    }
    
    /// Compare two benchmarks.
    public struct BenchmarkComparison: Sendable {
        public let baseline: BenchmarkRecord
        public let candidate: BenchmarkRecord
        public let tgImprovementPercent: Double
        public let ppImprovementPercent: Double
        public let memoryChangePercent: Double
        public let batteryChangePercent: Double?
        public let winner: Winner
        
        public enum Winner: String, Sendable {
            case baseline = "baseline"
            case candidate = "candidate"
            case tie = "tie"
        }
    }
    
    public func compare(baseline: BenchmarkRecord, candidate: BenchmarkRecord) -> BenchmarkComparison {
        let tgImprovement = ((candidate.tgTokensPerSecond - baseline.tgTokensPerSecond) / baseline.tgTokensPerSecond) * 100
        let ppImprovement = ((candidate.ppTokensPerSecond - baseline.ppTokensPerSecond) / baseline.ppTokensPerSecond) * 100
        let memoryChange = ((candidate.peakRAMUsageMB - baseline.peakRAMUsageMB) / baseline.peakRAMUsageMB) * 100
        
        let batteryChange: Double?
        if let baseBattery = baseline.batteryDrainPer1kTokens,
           let candBattery = candidate.batteryDrainPer1kTokens {
            batteryChange = ((candBattery - baseBattery) / baseBattery) * 100
        } else {
            batteryChange = nil
        }
        
        let winner: BenchmarkComparison.Winner
        if candidate.tgTokensPerSecond > baseline.tgTokensPerSecond * 1.02 {
            winner = .candidate
        } else if baseline.tgTokensPerSecond > candidate.tgTokensPerSecond * 1.02 {
            winner = .baseline
        } else {
            winner = .tie
        }
        
        return BenchmarkComparison(
            baseline: baseline,
            candidate: candidate,
            tgImprovementPercent: tgImprovement,
            ppImprovementPercent: ppImprovement,
            memoryChangePercent: memoryChange,
            batteryChangePercent: batteryChange,
            winner: winner
        )
    }
    
    // MARK: - Sync & Leaderboard
    
    /// Get benchmarks pending sync.
    public func getPendingSyncBenchmarks() -> [BenchmarkRecord] {
        return benchmarks.filter { $0.syncStatus == .pending || $0.syncStatus == .error }
    }
    
    /// Mark benchmark as synced.
    public func markSynced(_ benchmark: BenchmarkRecord) {
        benchmark.syncStatus = .synced
        benchmark.lastSyncedAt = Date()
        saveContext()
    }
    
    /// Mark benchmark sync error.
    public func markSyncError(_ benchmark: BenchmarkRecord) {
        benchmark.syncStatus = .error
        saveContext()
    }
    
    /// Submit to leaderboard (placeholder for actual API call).
    public func submitToLeaderboard(_ benchmark: BenchmarkRecord) async -> Bool {
        // In a real implementation, this would call the leaderboard API
        // For now, just mark as submitted
        benchmark.leaderboardSubmitted = true
        benchmark.leaderboardScore = benchmark.tgTokensPerSecond
        saveContext()
        return true
    }
    
    // MARK: - Export/Import
    
    /// Export benchmark to JSON.
    public func exportBenchmark(_ benchmark: BenchmarkRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        let export = BenchmarkExport(record: benchmark)
        return try encoder.encode(export)
    }
    
    /// Export all benchmarks.
    public func exportAllBenchmarks() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        let exports = benchmarks.map { BenchmarkExport(record: $0) }
        return try encoder.encode(exports)
    }
    
    /// Import benchmark from JSON.
    public func importBenchmark(from data: Data) throws -> BenchmarkRecord {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        let export = try decoder.decode(BenchmarkExport.self, from: data)
        
        let benchmark = BenchmarkRecord(
            id: export.id,
            modelId: export.modelId,
            modelName: export.modelName,
            quantization: export.quantization,
            modelSizeMB: export.modelSizeMB,
            temperature: export.temperature,
            topP: export.topP,
            topK: export.topK,
            contextSize: export.contextSize,
            gpuLayers: export.gpuLayers,
            flashAttention: export.flashAttention,
            kvCacheType: export.kvCacheType,
            batchSize: export.batchSize,
            cpuThreads: export.cpuThreads,
            speculativeDecoding: export.speculativeDecoding,
            draftModelId: export.draftModelId,
            benchmarkMode: export.benchmarkMode,
            promptTokens: export.promptTokens,
            generationTokens: export.generationTokens,
            numRuns: export.numRuns,
            ppTokensPerSecond: export.ppTokensPerSecond,
            ppLatencyMs: export.ppLatencyMs,
            ppPeakMemoryMB: export.ppPeakMemoryMB,
            tgTokensPerSecond: export.tgTokensPerSecond,
            tgLatencyMs: export.tgLatencyMs,
            tgPeakMemoryMB: export.tgPeakMemoryMB,
            peakRAMUsageMB: export.peakRAMUsageMB,
            kvCacheSizeMB: export.kvCacheSizeMB,
            modelLoadTimeMs: export.modelLoadTimeMs,
            thermalThrottled: export.thermalThrottled,
            sustainedTGTokensPerSecond: export.sustainedTGTokensPerSecond,
            thermalTestDurationSeconds: export.thermalTestDurationSeconds,
            maxTemperatureCelsius: export.maxTemperatureCelsius,
            batteryDrainMah: export.batteryDrainMah,
            batteryDrainPer1kTokens: export.batteryDrainPer1kTokens,
            deviceModel: export.deviceModel,
            deviceName: export.deviceName,
            iOSVersion: export.iOSVersion,
            totalRAMGB: export.totalRAMGB,
            neuralEngineTOPS: export.neuralEngineTOPS,
            metalVersion: export.metalVersion,
            chipModel: export.chipModel,
            notes: export.notes,
            tags: export.tags
        )
        benchmark.startedAt = export.startedAt
        benchmark.completedAt = export.completedAt
        benchmark.durationSeconds = export.durationSeconds
        benchmark.syncStatus = export.syncStatus
        benchmark.leaderboardSubmitted = export.leaderboardSubmitted
        benchmark.leaderboardScore = export.leaderboardScore
        benchmark.leaderboardRank = export.leaderboardRank
        benchmark.isFavorite = export.isFavorite
        
        modelContext.insert(benchmark)
        saveContext()
        
        benchmarks.insert(benchmark, at: 0)
        logger.info("Imported benchmark: \(benchmark.id)")
        return benchmark
    }
    
    // MARK: - Private Helpers
    
    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            self.error = error
            logger.error("Failed to save context: \(error.localizedDescription)")
        }
    }
}

// MARK: - Export Models

/// Exportable benchmark representation.
public struct BenchmarkExport: Codable, Sendable {
    public let id: UUID
    public let modelId: String
    public let modelName: String
    public let quantization: String
    public let modelSizeMB: Double
    public let temperature: Double
    public let topP: Double
    public let topK: Int
    public let contextSize: Int
    public let gpuLayers: Int
    public let flashAttention: Bool
    public let kvCacheType: String
    public let batchSize: Int
    public let cpuThreads: Int
    public let speculativeDecoding: Bool
    public let draftModelId: String?
    public let benchmarkMode: BenchmarkMode
    public let promptTokens: Int
    public let generationTokens: Int
    public let numRuns: Int
    public let ppTokensPerSecond: Double
    public let ppLatencyMs: Double
    public let ppPeakMemoryMB: Double
    public let tgTokensPerSecond: Double
    public let tgLatencyMs: Double
    public let tgPeakMemoryMB: Double
    public let peakRAMUsageMB: Double
    public let kvCacheSizeMB: Double
    public let modelLoadTimeMs: Double
    public let thermalThrottled: Bool
    public let sustainedTGTokensPerSecond: Double?
    public let thermalTestDurationSeconds: Double?
    public let maxTemperatureCelsius: Double?
    public let batteryDrainMah: Double?
    public let batteryDrainPer1kTokens: Double?
    public let deviceModel: String
    public let deviceName: String
    public let iOSVersion: String
    public let totalRAMGB: Double
    public let neuralEngineTOPS: Double
    public let metalVersion: String
    public let chipModel: String
    public let startedAt: Date
    public let completedAt: Date
    public let durationSeconds: Double
    public let syncStatus: BenchmarkSyncStatus
    public let leaderboardSubmitted: Bool
    public let leaderboardScore: Double?
    public let leaderboardRank: Int?
    public let notes: String?
    public let tags: [String]
    public let isFavorite: Bool
    
    public init(record: BenchmarkRecord) {
        self.id = record.id
        self.modelId = record.modelId
        self.modelName = record.modelName
        self.quantization = record.quantization
        self.modelSizeMB = record.modelSizeMB
        self.temperature = record.temperature
        self.topP = record.topP
        self.topK = record.topK
        self.contextSize = record.contextSize
        self.gpuLayers = record.gpuLayers
        self.flashAttention = record.flashAttention
        self.kvCacheType = record.kvCacheType
        self.batchSize = record.batchSize
        self.cpuThreads = record.cpuThreads
        self.speculativeDecoding = record.speculativeDecoding
        self.draftModelId = record.draftModelId
        self.benchmarkMode = record.benchmarkMode
        self.promptTokens = record.promptTokens
        self.generationTokens = record.generationTokens
        self.numRuns = record.numRuns
        self.ppTokensPerSecond = record.ppTokensPerSecond
        self.ppLatencyMs = record.ppLatencyMs
        self.ppPeakMemoryMB = record.ppPeakMemoryMB
        self.tgTokensPerSecond = record.tgTokensPerSecond
        self.tgLatencyMs = record.tgLatencyMs
        self.tgPeakMemoryMB = record.tgPeakMemoryMB
        self.peakRAMUsageMB = record.peakRAMUsageMB
        self.kvCacheSizeMB = record.kvCacheSizeMB
        self.modelLoadTimeMs = record.modelLoadTimeMs
        self.thermalThrottled = record.thermalThrottled
        self.sustainedTGTokensPerSecond = record.sustainedTGTokensPerSecond
        self.thermalTestDurationSeconds = record.thermalTestDurationSeconds
        self.maxTemperatureCelsius = record.maxTemperatureCelsius
        self.batteryDrainMah = record.batteryDrainMah
        self.batteryDrainPer1kTokens = record.batteryDrainPer1kTokens
        self.deviceModel = record.deviceModel
        self.deviceName = record.deviceName
        self.iOSVersion = record.iOSVersion
        self.totalRAMGB = record.totalRAMGB
        self.neuralEngineTOPS = record.neuralEngineTOPS
        self.metalVersion = record.metalVersion
        self.chipModel = record.chipModel
        self.startedAt = record.startedAt
        self.completedAt = record.completedAt
        self.durationSeconds = record.durationSeconds
        self.syncStatus = record.syncStatus
        self.leaderboardSubmitted = record.leaderboardSubmitted
        self.leaderboardScore = record.leaderboardScore
        self.leaderboardRank = record.leaderboardRank
        self.notes = record.notes
        self.tags = record.tags
        self.isFavorite = record.isFavorite
    }
}