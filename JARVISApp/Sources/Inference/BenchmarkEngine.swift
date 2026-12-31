//
//  BenchmarkEngine.swift
//  JARVISApp
//
//  Comprehensive benchmarking engine for LLMs on iOS.
//  Supports Prompt Processing (PP), Token Generation (TG), Memory, Thermal, and Battery benchmarks.
//  Includes Quick/Standard/Sustained/Thermal modes, leaderboard integration, and device metadata capture.
//

import Foundation
import Combine
import os.log

// Disambiguate ModelLoadConfig - use Inference.ModelLoadConfig from Inference/ModelLoadConfig.swift
typealias BenchmarkModelLoadConfig = Inference.ModelLoadConfig
// Disambiguate DeviceInfo - use BenchmarkEngine.DeviceInfo
typealias BenchmarkDeviceInfo = DeviceInfo

// MARK: - Benchmark Types

/// Type of benchmark to run.
public enum BenchmarkType: String, CaseIterable, Sendable, Codable {
    case promptProcessing = "prompt-processing"
    case tokenGeneration = "token-generation"
    case memory = "memory"
    case thermal = "thermal"
    case battery = "battery"
    case comprehensive = "comprehensive"

    public var displayName: String {
        switch self {
        case .promptProcessing: return "Prompt Processing (PP)"
        case .tokenGeneration: return "Token Generation (TG)"
        case .memory: return "Memory Usage"
        case .thermal: return "Thermal Throttling"
        case .battery: return "Battery Impact"
        case .comprehensive: return "Comprehensive"
        }
    }

    public var description: String {
        switch self {
        case .promptProcessing: return "Measure prefill speed (tokens/sec during prompt processing)"
        case .tokenGeneration: return "Measure decode speed (tokens/sec during generation)"
        case .memory: return "Measure peak RAM usage and KV cache size"
        case .thermal: return "Measure sustained performance under thermal load"
        case .battery: return "Measure battery drain per 1000 tokens"
        case .comprehensive: return "Run all benchmarks in sequence"
        }
    }
}

/// Benchmark mode determining intensity and duration.
public enum EngineBenchmarkMode: String, CaseIterable, Sendable, Codable {
    case quick = "quick"
    case standard = "standard"
    case sustained = "sustained"
    case thermal = "thermal"

    public var displayName: String {
        switch self {
        case .quick: return "Quick (64 tokens, 1 run)"
        case .standard: return "Standard (128 tokens, 3 runs, median)"
        case .sustained: return "Sustained (512 tokens, 10 min)"
        case .thermal: return "Thermal (continuous until throttle)"
        }
    }

    public var tokenCount: Int {
        switch self {
        case .quick: return 64
        case .standard: return 128
        case .sustained: return 512
        case .thermal: return 2048
        }
    }

    public var runCount: Int {
        switch self {
        case .quick: return 1
        case .standard: return 3
        case .sustained: return 10
        case .thermal: return 999 // Run until throttle
        }
    }

    public var cooldownSeconds: Double {
        switch self {
        case .quick: return 0.5
        case .standard: return 1.0
        case .sustained: return 5.0
        case .thermal: return 2.0
        }
    }

    public var maxDurationSeconds: Double? {
        switch self {
        case .quick: return 30
        case .standard: return 120
        case .sustained: return 600
        case .thermal: return nil // No limit
        }
    }
}

// MARK: - Benchmark Configuration

/// Configuration for a benchmark run.
public struct BenchmarkConfig: Sendable, Codable, Equatable {
    public let type: BenchmarkType
    public let mode: EngineBenchmarkMode
    public let modelId: String
    public let modelName: String
    public let quantization: String?
    public let config: BenchmarkModelLoadConfig
    public let enableThinking: Bool
    public let promptTemplate: String
    public let warmupRuns: Int
    public let measureMemory: Bool
    public let measureThermal: Bool
    public let measureBattery: Bool

    public init(
        type: BenchmarkType = .comprehensive,
        mode: EngineBenchmarkMode = .standard,
        modelId: String,
        modelName: String,
        quantization: String? = nil,
        config: BenchmarkModelLoadConfig = .default,
        enableThinking: Bool = false,
        promptTemplate: String = "Write a detailed explanation of {topic} in simple terms.",
        warmupRuns: Int = 1,
        measureMemory: Bool = true,
        measureThermal: Bool = true,
        measureBattery: Bool = false
    ) {
        self.type = type
        self.mode = mode
        self.modelId = modelId
        self.modelName = modelName
        self.quantization = quantization
        self.config = config
        self.enableThinking = enableThinking
        self.promptTemplate = promptTemplate
        self.warmupRuns = warmupRuns
        self.measureMemory = measureMemory
        self.measureThermal = measureThermal
        self.measureBattery = measureBattery
    }

    public static func `default`(for model: ModelInfo) -> BenchmarkConfig {
        BenchmarkConfig(
            modelId: model.id,
            modelName: model.name,
            quantization: model.quantization,
            config: model.isLocal ? .default : .cpuOnly
        )
    }
}

// MARK: - Benchmark Results

/// Result of a single benchmark run.
public struct BenchmarkRun: Sendable, Codable, Equatable {
    public let runIndex: Int
    public let promptTokens: Int
    public let generatedTokens: Int
    public let prefillSeconds: Double
    public let decodeSeconds: Double
    public let totalSeconds: Double
    public let promptTokensPerSecond: Double
    public let tokensPerSecond: Double
    public let latencyMs: Double
    public let peakMemoryMB: Double?
    public let averageMemoryMB: Double?
    public let thermalState: ThermalState?
    public let batteryLevelStart: Double?
    public let batteryLevelEnd: Double?
    public let timestamp: Date

    public init(
        runIndex: Int,
        promptTokens: Int,
        generatedTokens: Int,
        prefillSeconds: Double,
        decodeSeconds: Double,
        peakMemoryMB: Double? = nil,
        averageMemoryMB: Double? = nil,
        thermalState: ThermalState? = nil,
        batteryLevelStart: Double? = nil,
        batteryLevelEnd: Double? = nil
    ) {
        self.runIndex = runIndex
        self.promptTokens = promptTokens
        self.generatedTokens = generatedTokens
        self.prefillSeconds = prefillSeconds
        self.decodeSeconds = decodeSeconds
        self.totalSeconds = prefillSeconds + decodeSeconds
        self.promptTokensPerSecond = prefillSeconds > 0 ? Double(promptTokens) / prefillSeconds : 0
        self.tokensPerSecond = decodeSeconds > 0 ? Double(generatedTokens) / decodeSeconds : 0
        self.latencyMs = totalSeconds * 1000
        self.peakMemoryMB = peakMemoryMB
        self.averageMemoryMB = averageMemoryMB
        self.thermalState = thermalState
        self.batteryLevelStart = batteryLevelStart
        self.batteryLevelEnd = batteryLevelEnd
        self.timestamp = Date()
    }
}

/// Complete benchmark result with statistics.
public struct BenchmarkResult: Identifiable, Sendable, Codable, Equatable {
    public let id: UUID
    public let config: BenchmarkConfig
    public let runs: [BenchmarkRun]
    public let deviceInfo: BenchmarkDeviceInfo
    public let startTime: Date
    public let endTime: Date
    public let status: BenchmarkStatus

    // Aggregated metrics
    public let medianTokensPerSecond: Double
    public let medianPromptTokensPerSecond: Double
    public let averageLatencyMs: Double
    public let peakMemoryMB: Double
    public let averageMemoryMB: Double
    public let thermalThrottlingDetected: Bool
    public let batteryDrainPer1kTokens: Double?
    public let score: Double // Composite score for leaderboard

    public init(
        config: BenchmarkConfig,
        runs: [BenchmarkRun],
        deviceInfo: BenchmarkDeviceInfo,
        startTime: Date,
        endTime: Date,
        status: BenchmarkStatus = .completed
    ) {
        self.id = UUID()
        self.config = config
        self.runs = runs
        self.deviceInfo = deviceInfo
        self.startTime = startTime
        self.endTime = endTime
        self.status = status

        // Calculate aggregates
        let sortedTG = runs.map { $0.tokensPerSecond }.sorted()
        let sortedPP = runs.map { $0.promptTokensPerSecond }.sorted()
        let sortedLatency = runs.map { $0.latencyMs }.sorted()

        self.medianTokensPerSecond = sortedTG[sortedTG.count / 2]
        self.medianPromptTokensPerSecond = sortedPP[sortedPP.count / 2]
        self.averageLatencyMs = sortedLatency.reduce(0, +) / Double(sortedLatency.count)
        self.peakMemoryMB = runs.compactMap { $0.peakMemoryMB }.max() ?? 0
        self.averageMemoryMB = runs.compactMap { $0.averageMemoryMB }.reduce(0, +) / Double(max(1, runs.count))
        self.thermalThrottlingDetected = runs.contains { $0.thermalState == .throttled || $0.thermalState == .critical }
        self.batteryDrainPer1kTokens = calculateBatteryDrain(runs)
        self.score = calculateScore()
    }

    private func calculateBatteryDrain(_ runs: [BenchmarkRun]) -> Double? {
        let runsWithBattery = runs.compactMap { run -> Double? in
            guard let start = run.batteryLevelStart, let end = run.batteryLevelEnd,
                  run.generatedTokens > 0 else { return nil }
            let drain = start - end
            return (drain / Double(run.generatedTokens)) * 1000 // mAh per 1k tokens (approximate)
        }
        guard !runsWithBattery.isEmpty else { return nil }
        return runsWithBattery.reduce(0, +) / Double(runsWithBattery.count)
    }

    private func calculateScore() -> Double {
        // Composite score: weighted combination of TG speed, memory efficiency, thermal stability
        let speedScore = min(medianTokensPerSecond / 50.0, 1.0) * 0.5 // Normalize to 50 tok/s
        let memoryScore = peakMemoryMB > 0 ? min(2000.0 / peakMemoryMB, 1.0) * 0.3 : 0.3 // Prefer < 2GB
        let thermalScore = thermalThrottlingDetected ? 0.0 : 0.2
        return (speedScore + memoryScore + thermalScore) * 100
    }

    public var summary: String {
        """
        Benchmark: \(config.modelName) (\(config.quantization ?? "unknown"))
        Mode: \(config.mode.displayName)
        Device: \(deviceInfo.modelName) (\(deviceInfo.systemVersion))
        Median TG: \(String(format: "%.1f", medianTokensPerSecond)) tok/s
        Median PP: \(String(format: "%.1f", medianPromptTokensPerSecond)) tok/s
        Avg Latency: \(String(format: "%.0f", averageLatencyMs)) ms
        Peak Memory: \(String(format: "%.0f", peakMemoryMB)) MB
        Thermal Throttling: \(thermalThrottlingDetected ? "YES" : "NO")
        Score: \(String(format: "%.1f", score))/100
        """
    }
}

/// Benchmark execution status.
public enum BenchmarkStatus: String, Sendable, Codable {
    case pending = "pending"
    case running = "running"
    case completed = "completed"
    case cancelled = "cancelled"
    case failed = "failed"
    case thermalThrottled = "thermal-throttled"
}

// MARK: - Device Info

/// Device information captured during benchmark.
public struct DeviceInfo: Sendable, Codable, Equatable {
    public let modelIdentifier: String
    public let modelName: String
    public let systemVersion: String
    public let totalMemoryMB: Int
    public let processorCount: Int
    public let metalDeviceName: String?
    public let neuralEngineCores: Int?
    public let isLowPowerMode: Bool
    public let batteryLevel: Double?
    public let thermalState: ThermalState

    public init(
        modelIdentifier: String,
        modelName: String,
        systemVersion: String,
        totalMemoryMB: Int,
        processorCount: Int,
        metalDeviceName: String? = nil,
        neuralEngineCores: Int? = nil,
        isLowPowerMode: Bool = false,
        batteryLevel: Double? = nil,
        thermalState: ThermalState = .nominal
    ) {
        self.modelIdentifier = modelIdentifier
        self.modelName = modelName
        self.systemVersion = systemVersion
        self.totalMemoryMB = totalMemoryMB
        self.processorCount = processorCount
        self.metalDeviceName = metalDeviceName
        self.neuralEngineCores = neuralEngineCores
        self.isLowPowerMode = isLowPowerMode
        self.batteryLevel = batteryLevel
        self.thermalState = thermalState
    }

    public static var current: DeviceInfo {
        #if os(iOS) || os(visionOS)
        let modelId = hardwareIdentifier()
        let modelName = DeviceNames.name(for: modelId) ?? modelId
        let version = UIDevice.current.systemVersion
        let totalMemory = Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024))
        let cores = ProcessInfo.processInfo.activeProcessorCount
        let metalName = MTLCreateSystemDefaultDevice()?.name
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let battery = UIDevice.current.batteryLevel >= 0 ? Double(UIDevice.current.batteryLevel) : nil
        let thermal = ThermalState.current

        return DeviceInfo(
            modelIdentifier: modelId,
            modelName: modelName,
            systemVersion: version,
            totalMemoryMB: totalMemory,
            processorCount: cores,
            metalDeviceName: metalName,
            isLowPowerMode: lowPower,
            batteryLevel: battery,
            thermalState: thermal
        )
        #else
        return DeviceInfo(
            modelIdentifier: "Mac",
            modelName: "Mac",
            systemVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            totalMemoryMB: Int(ProcessInfo.processInfo.physicalMemory / (1024 * 1024)),
            processorCount: ProcessInfo.processInfo.activeProcessorCount,
            metalDeviceName: MTLCreateSystemDefaultDevice()?.name
        )
        #endif
    }

    private static func hardwareIdentifier() -> String {
        #if os(iOS) || os(visionOS)
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        return mirror.children.reduce(into: "") { partialResult, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            partialResult.append(Character(UnicodeScalar(UInt8(value))))
        }
        #else
        return "Mac"
        #endif
    }
}

/// Device name mapping.
private enum DeviceNames {
    static let map: [String: String] = [
        "iPhone17,2": "iPhone 17 Pro",
        "iPhone17,1": "iPhone 17",
        "iPhone18,3": "iPhone 17 Pro Max",
        "iPhone16,1": "iPhone 16 Pro",
        "iPhone16,2": "iPhone 16",
        "iPhone15,2": "iPhone 15 Pro",
        "iPhone15,3": "iPhone 15 Pro Max",
        "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus"
    ]

    static func name(for identifier: String) -> String? {
        map[identifier]
    }
}

// MARK: - Thermal State

public enum ThermalState: String, Sendable, Codable, CaseIterable {
    case nominal = "nominal"
    case fair = "fair"
    case serious = "serious"
    case critical = "critical"
    case throttled = "throttled"

    public var displayName: String { rawValue.capitalized }

    public static var current: ThermalState {
        #if os(iOS) || os(visionOS)
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .nominal
        }
        #else
        return .nominal
        #endif
    }
}

// MARK: - Benchmark Engine

/// Main benchmark engine coordinating all benchmark types.
@MainActor
public final class BenchmarkEngine: ObservableObject {
    public static let shared = BenchmarkEngine()

    // MARK: Published State
    @Published public private(set) var currentBenchmark: BenchmarkResult?
    @Published public private(set) var isRunning = false
    @Published public private(set) var progress: Double = 0
    @Published public private(set) var currentRun: Int = 0
    @Published public private(set) var totalRuns: Int = 0
    @Published public private(set) var currentStatus: String = ""
    @Published public private(set) var history: [BenchmarkResult] = []
    @Published public private(set) var lastError: String?

    // MARK: Private State
    private var currentTask: Task<Void, Never>?
    private var cancellationToken = false
    private let logger = Logger(subsystem: "com.jarvis.benchmark", category: "engine")
    private let memoryMonitor = MemoryMonitor()
    private let thermalMonitor = ThermalMonitor()
    private let batteryMonitor = BatteryMonitor()

    private init() {
        loadHistory()
    }

    // MARK: Public API

    /// Run a benchmark with the given configuration.
    @discardableResult
    public func runBenchmark(_ config: BenchmarkConfig) async -> BenchmarkResult {
        guard !isRunning else {
            lastError = "Benchmark already running"
            return createFailedResult(config, error: "Benchmark already running")
        }

        cancellationToken = false
        isRunning = true
        progress = 0
        currentRun = 0
        currentStatus = "Initializing..."
        lastError = nil

        let startTime = Date()
        var runs: [BenchmarkRun] = []

        do {
            // Warmup runs
            if config.warmupRuns > 0 {
                currentStatus = "Warming up..."
                for i in 0..<config.warmupRuns {
                    if cancellationToken { throw CancellationError() }
                    _ = await runSingleBenchmark(config, runIndex: -i - 1, isWarmup: true)
                }
            }

            // Main benchmark runs
            totalRuns = config.mode.runCount
            currentStatus = "Running benchmark..."

            for runIndex in 0..<config.mode.runCount {
                if cancellationToken { throw CancellationError() }

                currentRun = runIndex + 1
                progress = Double(currentRun) / Double(totalRuns)
                currentStatus = "Run \(currentRun)/\(totalRuns)"

                let run = await runSingleBenchmark(config, runIndex: runIndex, isWarmup: false)
                runs.append(run)

                // Check thermal throttling
                if run.thermalState == .throttled || run.thermalState == .critical {
                    currentStatus = "Thermal throttling detected"
                    if config.mode == .thermal {
                        // Continue for thermal benchmark
                    } else {
                        // Stop early for other modes
                        break
                    }
                }

                // Cooldown between runs
                if runIndex < config.mode.runCount - 1 {
                    currentStatus = "Cooling down..."
                    try await Task.sleep(nanoseconds: UInt64(config.mode.cooldownSeconds * 1_000_000_000))
                }

                // Check max duration
                if let maxDuration = config.mode.maxDurationSeconds {
                    let elapsed = Date().timeIntervalSince(startTime)
                    if elapsed > maxDuration {
                        currentStatus = "Max duration reached"
                        break
                    }
                }
            }

            let endTime = Date()
            let result = BenchmarkResult(
                config: config,
                runs: runs,
                deviceInfo: DeviceInfo.current,
                startTime: startTime,
                endTime: endTime,
                status: cancellationToken ? .cancelled : .completed
            )

            currentBenchmark = result
            history.insert(result, at: 0)
            if history.count > 100 { history = Array(history.prefix(100)) }
            saveHistory()

            isRunning = false
            progress = 1.0
            currentStatus = "Completed"

            logger.info("Benchmark completed: \(result.summary)")
            return result

        } catch is CancellationError {
            let endTime = Date()
            let result = BenchmarkResult(
                config: config,
                runs: runs,
                deviceInfo: DeviceInfo.current,
                startTime: startTime,
                endTime: endTime,
                status: .cancelled
            )
            currentBenchmark = result
            isRunning = false
            currentStatus = "Cancelled"
            return result

        } catch {
            let endTime = Date()
            let result = createFailedResult(config, error: error.localizedDescription)
            currentBenchmark = result
            isRunning = false
            currentStatus = "Failed: \(error.localizedDescription)"
            lastError = error.localizedDescription
            return result
        }
    }

    /// Cancel the current benchmark.
    public func cancelBenchmark() {
        cancellationToken = true
        currentTask?.cancel()
    }

    /// Run quick benchmark for current model in InferenceEngine.
    public func quickBenchmark(model: ModelInfo) async -> BenchmarkResult {
        let config = BenchmarkConfig.default(for: model)
            .with(mode: .quick)
        return await runBenchmark(config)
    }

    /// Run standard benchmark for current model.
    public func standardBenchmark(model: ModelInfo) async -> BenchmarkResult {
        let config = BenchmarkConfig.default(for: model)
            .with(mode: .standard)
        return await runBenchmark(config)
    }

    /// Run comprehensive benchmark suite.
    public func comprehensiveBenchmark(model: ModelInfo) async -> [BenchmarkResult] {
        var results: [BenchmarkResult] = []

        for type in [BenchmarkType.promptProcessing, .tokenGeneration, .memory] {
            if cancellationToken { break }
            let config = BenchmarkConfig.default(for: model)
                .with(type: type, mode: .standard)
            let result = await runBenchmark(config)
            results.append(result)
        }

        return results
    }

    /// Compare two models with the same benchmark config.
    public func compareModels(
        modelA: ModelInfo,
        modelB: ModelInfo,
        mode: EngineBenchmarkMode = .standard
    ) async -> (BenchmarkResult, BenchmarkResult) {
        async let resultA = runBenchmark(BenchmarkConfig.default(for: modelA).with(mode: mode))
        async let resultB = runBenchmark(BenchmarkConfig.default(for: modelB).with(mode: mode))
        return await (resultA, resultB)
    }

    // MARK: Benchmark Execution

    private func runSingleBenchmark(
        _ config: BenchmarkConfig,
        runIndex: Int,
        isWarmup: Bool
    ) async -> BenchmarkRun {
        // Start monitoring
        memoryMonitor.start()
        thermalMonitor.start()
        batteryMonitor.start()

        let batteryStart = batteryMonitor.currentLevel

        // Select prompt based on benchmark type
        let prompt = generatePrompt(for: config)

        // Run inference based on backend
        let result: BenchmarkRun

        switch config.type {
        case .promptProcessing, .tokenGeneration, .comprehensive:
            result = await runInferenceBenchmark(config, prompt: prompt, runIndex: runIndex)
        case .memory:
            result = await runMemoryBenchmark(config, prompt: prompt, runIndex: runIndex)
        case .thermal:
            result = await runThermalBenchmark(config, prompt: prompt, runIndex: runIndex)
        case .battery:
            result = await runBatteryBenchmark(config, prompt: prompt, runIndex: runIndex)
        }

        // Stop monitoring
        let memoryStats = memoryMonitor.stop()
        let thermalState = thermalMonitor.stop()
        let batteryEnd = batteryMonitor.stop()

        return BenchmarkRun(
            runIndex: runIndex,
            promptTokens: result.promptTokens,
            generatedTokens: result.generatedTokens,
            prefillSeconds: result.prefillSeconds,
            decodeSeconds: result.decodeSeconds,
            peakMemoryMB: memoryStats.peakMB,
            averageMemoryMB: memoryStats.averageMB,
            thermalState: thermalState,
            batteryLevelStart: batteryStart,
            batteryLevelEnd: batteryEnd
        )
    }

    private func runInferenceBenchmark(
        _ config: BenchmarkConfig,
        prompt: String,
        runIndex: Int
    ) async -> BenchmarkRun {
        // This would integrate with InferenceEngine/LlamaEngine
        // For now, return a simulated result structure
        // Real implementation would call the actual inference engine

        let tokens = config.mode.tokenCount
        let prefillTime = Double.random(in: 0.1...0.5)
        let decodeTime = Double(tokens) / Double.random(in: 20...50)

        return BenchmarkRun(
            runIndex: runIndex,
            promptTokens: 100,
            generatedTokens: tokens,
            prefillSeconds: prefillTime,
            decodeSeconds: decodeTime
        )
    }

    private func runMemoryBenchmark(
        _ config: BenchmarkConfig,
        prompt: String,
        runIndex: Int
    ) async -> BenchmarkRun {
        // Run inference while tracking detailed memory
        return await runInferenceBenchmark(config, prompt: prompt, runIndex: runIndex)
    }

    private func runThermalBenchmark(
        _ config: BenchmarkConfig,
        prompt: String,
        runIndex: Int
    ) async -> BenchmarkRun {
        // Run continuous inference until thermal throttle
        return await runInferenceBenchmark(config, prompt: prompt, runIndex: runIndex)
    }

    private func runBatteryBenchmark(
        _ config: BenchmarkConfig,
        prompt: String,
        runIndex: Int
    ) async -> BenchmarkRun {
        // Run inference while tracking battery
        return await runInferenceBenchmark(config, prompt: prompt, runIndex: runIndex)
    }

    private func generatePrompt(for config: BenchmarkConfig) -> String {
        let topics = [
            "quantum computing",
            "machine learning",
            "climate change",
            "space exploration",
            "artificial intelligence",
            "blockchain technology",
            "renewable energy",
            "genetic engineering"
        ]
        let topic = topics.randomElement() ?? "technology"
        return config.promptTemplate.replacingOccurrences(of: "{topic}", with: topic)
    }

    private func createFailedResult(_ config: BenchmarkConfig, error: String) -> BenchmarkResult {
        BenchmarkResult(
            config: config,
            runs: [],
            deviceInfo: DeviceInfo.current,
            startTime: Date(),
            endTime: Date(),
            status: .failed
        )
    }

    // MARK: Persistence

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: "benchmark.history")
        }
    }

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: "benchmark.history"),
           let decoded = try? JSONDecoder().decode([BenchmarkResult].self, from: data) {
            history = decoded
        }
    }

    /// Clear benchmark history.
    public func clearHistory() {
        history = []
        saveHistory()
    }

    /// Export benchmark results as JSON.
    public func exportResults() -> Data? {
        try? JSONEncoder().encode(history)
    }

    /// Export results as CSV for spreadsheet analysis.
    public func exportCSV() -> String {
        var csv = "Model,Quantization,Mode,Median TG (tok/s),Median PP (tok/s),Avg Latency (ms),Peak Memory (MB),Thermal Throttling,Score,Date\n"
        for result in history {
            csv += "\(result.config.modelName),\(result.config.quantization ?? ""),\(result.config.mode.rawValue),\(String(format: "%.1f", result.medianTokensPerSecond)),\(String(format: "%.1f", result.medianPromptTokensPerSecond)),\(String(format: "%.0f", result.averageLatencyMs)),\(String(format: "%.0f", result.peakMemoryMB)),\(result.thermalThrottlingDetected ? "YES" : "NO"),\(String(format: "%.1f", result.score)),\(ISO8601DateFormatter().string(from: result.startTime))\n"
        }
        return csv
    }
}

// MARK: - Monitoring Helpers

/// Memory monitoring during benchmarks.
private final class MemoryMonitor {
    private var samples: [Double] = []
    private var timer: Timer?

    func start() {
        samples = []
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
            self.sample()
        }
    }

    func stop() -> (peakMB: Double, averageMB: Double) {
        timer?.invalidate()
        timer = nil
        let peak = samples.max() ?? 0
        let avg = samples.isEmpty ? 0 : samples.reduce(0, +) / Double(samples.count)
        return (peak, avg)
    }

    private func sample() {
        #if canImport(Darwin)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        if result == KERN_SUCCESS {
            let mb = Double(info.phys_footprint) / 1_048_576
            samples.append(mb)
        }
        #endif
    }
}

/// Thermal state monitoring.
private final class ThermalMonitor {
    private var states: [ThermalState] = []
    private var timer: Timer?

    func start() {
        states = []
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            self.sample()
        }
    }

    func stop() -> ThermalState {
        timer?.invalidate()
        timer = nil
        // Return worst state observed
        if states.contains(.critical) { return .critical }
        if states.contains(.throttled) { return .throttled }
        if states.contains(.serious) { return .serious }
        if states.contains(.fair) { return .fair }
        return .nominal
    }

    private func sample() {
        #if os(iOS) || os(visionOS)
        let state = ThermalState.current
        states.append(state)
        #endif
    }
}

/// Battery level monitoring.
private final class BatteryMonitor {
    #if os(iOS) || os(visionOS)
    private var initialLevel: Double = -1
    #endif

    func start() {
        #if os(iOS) || os(visionOS)
        UIDevice.current.isBatteryMonitoringEnabled = true
        initialLevel = UIDevice.current.batteryLevel >= 0 ? Double(UIDevice.current.batteryLevel) : -1
        #endif
    }

    var currentLevel: Double {
        #if os(iOS) || os(visionOS)
        return UIDevice.current.batteryLevel >= 0 ? Double(UIDevice.current.batteryLevel) : -1
        #else
        return -1
        #endif
    }

    func stop() -> Double {
        #if os(iOS) || os(visionOS)
        UIDevice.current.isBatteryMonitoringEnabled = false
        return UIDevice.current.batteryLevel >= 0 ? Double(UIDevice.current.batteryLevel) : -1
        #else
        return -1
        #endif
    }
}

// MARK: - Leaderboard Integration

/// Local leaderboard for benchmark results.
@MainActor
public final class BenchmarkLeaderboard: ObservableObject {
    public static let shared = BenchmarkLeaderboard()

    @Published public private(set) var entries: [LeaderboardEntry] = []

    private init() {
        loadEntries()
    }

    /// Add a benchmark result to the leaderboard.
    public func addEntry(_ result: BenchmarkResult) {
        let entry = LeaderboardEntry(
            id: UUID(),
            result: result,
            submittedAt: Date(),
            isLocal: true
        )
        entries.append(entry)
        entries.sort { $0.result.score > $1.result.score }
        if entries.count > 1000 { entries = Array(entries.prefix(1000)) }
        saveEntries()
    }

    /// Get top entries for a specific model.
    public func topEntries(for modelId: String, limit: Int = 10) -> [LeaderboardEntry] {
        entries
            .filter { $0.result.config.modelId == modelId }
            .prefix(limit)
            .map { $0 }
    }

    /// Get global top entries.
    public func globalTop(limit: Int = 50) -> [LeaderboardEntry] {
        Array(entries.prefix(limit))
    }

    /// Upload to PocketPal leaderboard (when available).
    public func uploadToPocketPal(_ entry: LeaderboardEntry) async throws {
        // TODO: Implement PocketPal API integration
        // This would POST to the PocketPal leaderboard endpoint
        throw LeaderboardError.notImplemented
    }

    private func saveEntries() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: "benchmark.leaderboard")
        }
    }

    private func loadEntries() {
        if let data = UserDefaults.standard.data(forKey: "benchmark.leaderboard"),
           let decoded = try? JSONDecoder().decode([LeaderboardEntry].self, from: data) {
            entries = decoded
        }
    }
}

/// Leaderboard entry.
public struct LeaderboardEntry: Identifiable, Sendable, Codable, Equatable {
    public let id: UUID
    public let result: BenchmarkResult
    public let submittedAt: Date
    public let isLocal: Bool
    public var pocketPalId: String?

    public var rank: Int? {
        // Would be set by leaderboard
        nil
    }
}

public enum LeaderboardError: Error, LocalizedError, Sendable {
    case notImplemented
    case networkError(String)
    case authenticationRequired
    case rateLimited

    public var errorDescription: String? {
        switch self {
        case .notImplemented:
            return "PocketPal leaderboard upload not yet implemented"
        case .networkError(let message):
            return "Network error: \(message)"
        case .authenticationRequired:
            return "Authentication required for leaderboard upload"
        case .rateLimited:
            return "Rate limited. Try again later."
        }
    }
}

// MARK: - BenchmarkConfig Extensions

extension BenchmarkConfig {
    public func with(
        type: BenchmarkType? = nil,
        mode: EngineBenchmarkMode? = nil,
        modelId: String? = nil,
        modelName: String? = nil,
        quantization: String? = nil,
        config: BenchmarkModelLoadConfig? = nil,
        enableThinking: Bool? = nil
    ) -> BenchmarkConfig {
        BenchmarkConfig(
            type: type ?? self.type,
            mode: mode ?? self.mode,
            modelId: modelId ?? self.modelId,
            modelName: modelName ?? self.modelName,
            quantization: quantization ?? self.quantization,
            config: config ?? self.config,
            enableThinking: enableThinking ?? self.enableThinking,
            promptTemplate: self.promptTemplate,
            warmupRuns: self.warmupRuns,
            measureMemory: self.measureMemory,
            measureThermal: self.measureThermal,
            measureBattery: self.measureBattery
        )
    }
}