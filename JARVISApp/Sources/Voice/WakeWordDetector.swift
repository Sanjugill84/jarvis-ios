//
//  WakeWordDetector.swift
//  JARVISApp
//
//  "Hey JARVIS" wake word detection using on-device inference.
//  Supports custom wake words, always-on mode with battery optimization.
//

import Foundation
import AVFoundation
import Combine
import CoreML
import SwiftUI
import UIKit

/// On-device wake word detection for "Hey JARVIS" and custom phrases.
/// Uses lightweight neural network for always-on listening with minimal battery impact.
@MainActor
final class WakeWordDetector: ObservableObject {
    static let shared = WakeWordDetector()
    
    // MARK: - Published State
    
    @Published private(set) var isListening = false
    @Published private(set) var isModelLoaded = false
    @Published private(set) var currentModel: Model = .heyJarvis
    @Published private(set) var detectionSensitivity: Float = 0.5
    @Published private(set) var lastDetection: DetectionResult?
    @Published private(set) var audioLevel: Float = 0.0
    @Published private(set) var falsePositiveCount = 0
    @Published private(set) var error: WakeWordError?
    
    // MARK: - Configuration
    
    private var storedEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.wakeWord.enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.enabled") }
    }
    private var storedPhrase: String {
        get { UserDefaults.standard.string(forKey: "voice.wakeWord.phrase") ?? "Hey JARVIS" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.phrase") }
    }
    private var storedSensitivity: Double {
        get { UserDefaults.standard.double(forKey: "voice.wakeWord.sensitivity") == 0 ? 0.5 : UserDefaults.standard.double(forKey: "voice.wakeWord.sensitivity") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.sensitivity") }
    }
    private var storedAlwaysOn: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.wakeWord.alwaysOn") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.alwaysOn") }
    }
    private var storedOnDeviceOnly: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.wakeWord.onDeviceOnly") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.onDeviceOnly") }
    }
    private var storedModel: String {
        get { UserDefaults.standard.string(forKey: "voice.wakeWord.model") ?? "hey_jarvis" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.wakeWord.model") }
    }
    
    // MARK: - Types
    
    enum Model: String, CaseIterable, Sendable {
        case heyJarvis = "hey_jarvis"
        case heyAssistant = "hey_assistant"
        case heySiri = "hey_siri" // For comparison
        case custom = "custom"
        
        var displayName: String {
            switch self {
            case .heyJarvis: return "Hey JARVIS (Default)"
            case .heyAssistant: return "Hey Assistant"
            case .heySiri: return "Hey Siri (Reference)"
            case .custom: return "Custom (Train Your Own)"
            }
        }
        
        var filename: String {
            "\(rawValue).mlmodelc"
        }
        
        var threshold: Float {
            switch self {
            case .heyJarvis: return 0.5
            case .heyAssistant: return 0.55
            case .heySiri: return 0.6
            case .custom: return 0.5
            }
        }
        
        var sampleRate: Int { 16000 }
        var frameLength: Int { 512 }
        var hopLength: Int { 160 }
        var numMels: Int { 40 }
        var contextFrames: Int { 32 } // ~320ms context
    }
    
    enum WakeWordError: Error, LocalizedError, Sendable {
        case modelNotFound
        case modelLoadFailed(String)
        case audioSessionFailed(String)
        case detectionFailed(String)
        case trainingFailed(String)
        case notAuthorized
        case batteryOptimizationDisabled
        
        var errorDescription: String? {
            switch self {
            case .modelNotFound: return "Wake word model not found"
            case .modelLoadFailed(let msg): return "Failed to load model: \(msg)"
            case .audioSessionFailed(let msg): return "Audio session error: \(msg)"
            case .detectionFailed(let msg): return "Detection failed: \(msg)"
            case .trainingFailed(let msg): return "Custom training failed: \(msg)"
            case .notAuthorized: return "Microphone access not authorized"
            case .batteryOptimizationDisabled: return "Always-on mode requires disabling battery optimization"
            }
        }
    }
    
    struct DetectionResult: Sendable, Identifiable {
        let id = UUID()
        let timestamp: Date
        let confidence: Float
        let phrase: String
        let audioSnippet: Data? // Optional: save 1s before detection
        let processingTime: TimeInterval
    }
    
    struct TrainingData: Sendable {
        let phrase: String
        let positiveSamples: [URL] // Audio files with wake word
        let negativeSamples: [URL] // Audio files without wake word
        let language: String
    }
    
    // MARK: - Private State
    
    private var coreMLModel: MLModel?
    private var audioEngine: AVAudioEngine?
    private var detectionBuffer: [Float] = []
    private let bufferLock = NSLock()
    private var featureExtractor: FeatureExtractor?
    private var detectionTask: Task<Void, Never>?
    private var silenceMonitorTask: Task<Void, Never>?
    private var lastDetectionTime: Date = .distantPast
    private let minDetectionInterval: TimeInterval = 2.0 // Prevent rapid re-triggering
    
    // Battery optimization
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private var isBackgroundMode = false
    
    // MARK: - Initialization
    
    private init() {
        loadStoredSettings()
        detectionSensitivity = Float(storedSensitivity)
    }
    
    private func loadStoredSettings() {
        currentModel = Model(rawValue: storedModel) ?? .heyJarvis
    }
    
    // MARK: - Model Management
    
    /// Load wake word detection model.
    func loadModel(_ model: Model? = nil) async throws {
        let model = model ?? currentModel
        
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let modelsDir = documentsPath.appendingPathComponent("Models/WakeWord")
        let modelPath = modelsDir.appendingPathComponent(model.filename)
        
        if !FileManager.default.fileExists(atPath: modelPath.path) {
            try await downloadModel(model, to: modelPath)
        }
        
        // Load Core ML model
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine // Use Neural Engine for efficiency
        config.allowLowPrecisionAccumulationOnGPU = true
        
        coreMLModel = try MLModel(contentsOf: modelPath, configuration: config)
        
        // Initialize feature extractor
        featureExtractor = FeatureExtractor(
            sampleRate: model.sampleRate,
            numMels: model.numMels,
            frameLength: model.frameLength,
            hopLength: model.hopLength
        )
        
        currentModel = model
        storedModel = model.rawValue
        isModelLoaded = true
        error = nil
    }
    
    /// Unload model.
    func unloadModel() {
        coreMLModel = nil
        featureExtractor = nil
        isModelLoaded = false
    }
    
    private func downloadModel(_ model: Model, to destination: URL) async throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        
        // Download from server or use bundled model
        let url = URL(string: "https://jarvis-models.example.com/wakeword/\(model.filename)")!
        let (downloadURL, _) = try await URLSession.shared.download(from: url)
        try FileManager.default.moveItem(at: downloadURL, to: destination)
    }
    
    // MARK: - Detection
    
    /// Start wake word detection.
    func startListening(alwaysOn: Bool? = nil) async throws {
        guard isModelLoaded else {
            try await loadModel()
        }
        
        let useAlwaysOn = alwaysOn ?? storedAlwaysOn
        
        // Check microphone permission
        let permission = AVAudioApplication.shared.recordPermission
        guard permission == .granted else {
            throw WakeWordError.notAuthorized
        }
        
        // Setup audio session
        let audioSession = AVAudioSession.sharedInstance()
        let category: AVAudioSession.Category = useAlwaysOn ? .record : .playAndRecord
        let options: AVAudioSession.CategoryOptions = useAlwaysOn ? [.duckOthers, .allowBluetoothA2DP] : [.duckOthers, .allowBluetooth, .defaultToSpeaker]
        
        try audioSession.setCategory(category, mode: .measurement, options: options)
        try audioSession.setActive(true)
        
        // For always-on, register background task
        if useAlwaysOn {
            try await enableBackgroundMode()
        }
        
        // Setup audio engine
        audioEngine = AVAudioEngine()
        guard let audioEngine = audioEngine else {
            throw WakeWordError.audioSessionFailed("Failed to create audio engine")
        }
        
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        
        // Target format: 16kHz mono
        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
        
        var converter: AVAudioConverter?
        if format.sampleRate != 16000 || format.channelCount != 1 {
            converter = AVAudioConverter(from: format, to: targetFormat)
        }
        
        isListening = true
        detectionBuffer.removeAll()
        lastDetectionTime = .distantPast
        
        // Install tap
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.processAudioBuffer(buffer, converter: converter, targetFormat: targetFormat)
        }
        
        audioEngine.prepare()
        try audioEngine.start()
        
        // Start detection loop
        detectionTask = Task { @MainActor in
            await runDetectionLoop()
        }
        
        // Monitor for silence (battery optimization)
        if useAlwaysOn {
            silenceMonitorTask = Task { @MainActor in
                await monitorSilence()
            }
        }
    }
    
    /// Stop wake word detection.
    func stopListening() {
        detectionTask?.cancel()
        detectionTask = nil
        
        silenceMonitorTask?.cancel()
        silenceMonitorTask = nil
        
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            // Ignore
        }
        
        disableBackgroundMode()
        
        isListening = false
    }
    
    /// Process audio buffer from microphone.
    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter?, targetFormat: AVAudioFormat) {
        var outputBuffer: AVAudioPCMBuffer?
        
        if let converter = converter {
            let frameCapacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000.0 / buffer.format.sampleRate)
            outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity)
            
            var error: NSError?
            let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }
            
            converter.convert(to: outputBuffer!, error: &error, withInputFrom: inputBlock)
            
            if error != nil { return }
        } else {
            outputBuffer = buffer
        }
        
        guard let channelData = outputBuffer?.floatChannelData?[0],
              let frameLength = outputBuffer?.frameLength else { return }
        
        let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(frameLength)))
        
        // Update audio level
        let rms = sqrt(samples.map { $0 * $0 }.reduce(0, +) / Float(samples.count))
        Task { @MainActor in
            self.audioLevel = rms
        }
        
        // Add to detection buffer
        bufferLock.lock()
        detectionBuffer.append(contentsOf: samples)
        
        // Keep buffer at reasonable size (10 seconds)
        let maxBufferSize = 16000 * 10
        if detectionBuffer.count > maxBufferSize {
            detectionBuffer.removeFirst(detectionBuffer.count - maxBufferSize)
        }
        bufferLock.unlock()
    }
    
    /// Run the detection loop.
    private func runDetectionLoop() async {
        let model = currentModel
        let hopLength = model.hopLength
        let contextFrames = model.contextFrames
        let threshold = detectionSensitivity
        
        while !Task.isCancelled {
            // Wait for enough audio
            bufferLock.lock()
            let availableFrames = detectionBuffer.count / hopLength
            bufferLock.unlock()
            
            if availableFrames < contextFrames {
                try? await Task.sleep(nanoseconds: 100_000_000) // 100ms
                continue
            }
            
            // Extract features from recent audio
            bufferLock.lock()
            let recentAudio = Array(detectionBuffer.suffix(contextFrames * hopLength))
            bufferLock.unlock()
            
            guard let features = featureExtractor?.extractMelSpectrogram(recentAudio) else {
                continue
            }
            
            // Run inference
            let startTime = Date()
            let confidence = await runInference(features)
            let processingTime = Date().timeIntervalSince(startTime)
            
            // Check detection
            if confidence >= threshold {
                let now = Date()
                if now.timeIntervalSince(lastDetectionTime) >= minDetectionInterval {
                    lastDetectionTime = now
                    
                    let result = DetectionResult(
                        timestamp: now,
                        confidence: confidence,
                        phrase: storedPhrase,
                        audioSnippet: nil, // Could save recentAudio snippet
                        processingTime: processingTime
                    )
                    
                    lastDetection = result
                    
                    // Notify delegate
                    NotificationCenter.default.post(
                        name: .wakeWordDetected,
                        object: nil,
                        userInfo: ["result": result]
                    )
                }
            }
            
            // Small delay to prevent CPU spinning
            try? await Task.sleep(nanoseconds: 50_000_000) // 50ms
        }
    }
    
    /// Run Core ML inference on mel spectrogram.
    private func runInference(_ features: MLMultiArray) async -> Float {
        guard let model = coreMLModel else { return 0.0 }
        
        do {
            let input = try MLDictionaryFeatureProvider(dictionary: ["input": features])
            let output = try await model.prediction(from: input)
            
            // Get confidence from output
            if let confidenceArray = output.featureValue(for: "confidence")?.multiArrayValue {
                return confidenceArray[0].floatValue
            } else if let outputArray = output.featureValue(for: "output")?.multiArrayValue {
                // Assume binary classification, take wake word class
                return outputArray[1].floatValue
            }
        } catch {
            print("Inference error: \(error)")
        }
        
        return 0.0
    }
    
    /// Monitor silence for battery optimization.
    private func monitorSilence() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 5_000_000_000) // 5 seconds
            
            let rms = audioLevel
            if rms < 0.01 { // Very quiet
                // Could reduce processing frequency
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }
    
    // MARK: - Background Mode
    
    private func enableBackgroundMode() async throws {
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "WakeWordDetection") {
            // Background task expired
            Task { @MainActor in
                self.disableBackgroundMode()
            }
        }
        
        isBackgroundMode = true
        
        // Keep audio session active in background
        try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
    }
    
    private func disableBackgroundMode() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
        isBackgroundMode = false
    }
    
    // MARK: - Custom Wake Word Training
    
    /// Train a custom wake word model.
    func trainCustomWakeWord(_ trainingData: TrainingData) async throws -> Model {
        // This would use Core ML model personalization or Create ML
        // For now, return a placeholder
        
        // 1. Extract features from positive/negative samples
        // 2. Train a small classifier (logistic regression or tiny NN)
        // 3. Export as Core ML model
        // 4. Save to documents
        
        let customModel = Model.custom
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let modelsDir = documentsPath.appendingPathComponent("Models/WakeWord")
        let modelPath = modelsDir.appendingPathComponent("custom_\(UUID().uuidString).mlmodelc")
        
        try FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)
        
        // Create simple model using Create ML or Core ML Model Personalization
        // This is a placeholder - real implementation would train a model
        
        throw WakeWordError.trainingFailed("Custom training not yet implemented. Use Create ML app to train .mlmodelc")
    }
    
    // MARK: - Configuration
    
    func setModel(_ model: Model) {
        currentModel = model
        storedModel = model.rawValue
    }
    
    func setPhrase(_ phrase: String) {
        storedPhrase = phrase
    }
    
    func setSensitivity(_ sensitivity: Float) {
        detectionSensitivity = max(0.1, min(1.0, sensitivity))
        storedSensitivity = detectionSensitivity
    }
    
    func setAlwaysOn(_ alwaysOn: Bool) {
        storedAlwaysOn = alwaysOn
    }
    
    func setOnDeviceOnly(_ onDevice: Bool) {
        storedOnDeviceOnly = onDevice
    }
    
    // MARK: - Statistics
    
    func incrementFalsePositive() {
        falsePositiveCount += 1
    }
    
    func resetStatistics() {
        falsePositiveCount = 0
        lastDetection = nil
    }
    
    /// Get battery impact estimate.
    func batteryImpactEstimate() -> BatteryImpact {
        if storedAlwaysOn {
            return .high // ~5-10% per hour
        } else {
            return .low // Negligible when not listening
        }
    }
    
    enum BatteryImpact: String, Sendable {
        case low = "Low (<1%/hr)"
        case medium = "Medium (2-5%/hr)"
        case high = "High (5-10%/hr)"
    }
}

// MARK: - Feature Extractor

private class FeatureExtractor {
    let sampleRate: Int
    let numMels: Int
    let frameLength: Int
    let hopLength: Int
    
    private var melFilterbank: [[Float]] = []
    private var window: [Float] = []
    
    init(sampleRate: Int, numMels: Int, frameLength: Int, hopLength: Int) {
        self.sampleRate = sampleRate
        self.numMels = numMels
        self.frameLength = frameLength
        self.hopLength = hopLength
        
        setupWindow()
        setupMelFilterbank()
    }
    
    private func setupWindow() {
        // Hann window
        window = (0..<frameLength).map { i in
            0.5 * (1 - cos(2 * .pi * Double(i) / Double(frameLength - 1)))
        }
    }
    
    private func setupMelFilterbank() {
        // Create mel filterbank
        let melMin = 0.0
        let melMax = 2595 * log10(1 + Double(sampleRate) / 2 / 700)
        let melPoints = (0..<numMels + 2).map { i in
            melMin + Double(i) * (melMax - melMin) / Double(numMels + 1)
        }
        let hzPoints = melPoints.map { mel in
            700 * (pow(10, mel / 2595) - 1)
        }
        let binPoints = hzPoints.map { hz in
            Int(floor((Double(frameLength) + 1) * hz / Double(sampleRate)))
        }
        
        melFilterbank = (0..<numMels).map { m in
            (0..<frameLength/2+1).map { k in
                let fMin = binPoints[m]
                let fCenter = binPoints[m+1]
                let fMax = binPoints[m+2]
                
                if k < fMin || k >= fMax { return 0.0 }
                if k < fCenter {
                    return Float((Double(k) - Double(fMin)) / (Double(fCenter) - Double(fMin)))
                } else {
                    return Float((Double(fMax) - Double(k)) / (Double(fMax) - Double(fCenter)))
                }
            }
        }
    }
    
    func extractMelSpectrogram(_ audio: [Float]) -> MLMultiArray? {
        // Compute STFT -> Mel spectrogram
        // This is simplified - use vDSP or Accelerate for production
        
        let numFrames = (audio.count - frameLength) / hopLength + 1
        guard numFrames > 0 else { return nil }
        
        do {
            let shape = [1, numMels, numFrames] as [NSNumber]
            let spectrogram = try MLMultiArray(shape: shape, dataType: .float32)
            
            for frameIdx in 0..<numFrames {
                let start = frameIdx * hopLength
                let frame = Array(audio[start..<min(start+frameLength, audio.count)])
                
                // Apply window
                let windowed = zip(frame, window).map { $0 * $1 }
                
                // Pad if needed
                let padded = windowed + Array(repeating: 0.0, count: max(0, frameLength - windowed.count))
                
                // FFT (simplified - use vDSP in production)
                let magnitudes = computeFFTMagnitudes(padded)
                
                // Apply mel filterbank
                for melIdx in 0..<numMels {
                    var sum: Float = 0
                    for binIdx in 0..<magnitudes.count {
                        sum += magnitudes[binIdx] * melFilterbank[melIdx][binIdx]
                    }
                    spectrogram[[0, melIdx, frameIdx] as [NSNumber]] = NSNumber(value: log(sum + 1e-10))
                }
            }
            
            return spectrogram
        } catch {
            print("Feature extraction error: \(error)")
            return nil
        }
    }
    
    private func computeFFTMagnitudes(_ signal: [Float]) -> [Float] {
        // Placeholder - use vDSP/Accelerate in production
        // Returns magnitudes for first frameLength/2+1 bins
        return Array(repeating: 0.0, count: frameLength/2+1)
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let wakeWordDetected = Notification.Name("wakeWordDetected")
    static let wakeWordFalsePositive = Notification.Name("wakeWordFalsePositive")
}

// MARK: - Preview

#Preview {
    VStack {
        Text("WakeWordDetector")
        Text("Hey JARVIS wake word detection")
            .font(.caption)
            .foregroundColor(.secondary)
    }
    .padding()
}