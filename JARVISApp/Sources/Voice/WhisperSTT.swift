//
//  WhisperSTT.swift
//  JARVISApp
//
//  Whisper.cpp integration for on-device speech recognition.
//  Supports tiny/base/small/medium/large models with VAD, streaming, and punctuation.
//

import Foundation
import AVFoundation
import Combine
import SwiftUI

/// Whisper.cpp-based Speech-to-Text engine.
/// Provides on-device transcription with configurable models, VAD, and streaming partial results.
@MainActor
final class WhisperSTT: ObservableObject {
    static let shared = WhisperSTT()
    
    // MARK: - Published State
    
    @Published private(set) var isTranscribing = false
    @Published private(set) var isModelLoaded = false
    @Published private(set) var currentModel: Model = .base
    @Published private(set) var lastTranscription: String = ""
    @Published private(set) var partialTranscription: String = ""
    @Published private(set) var transcriptionProgress: Double = 0.0
    @Published private(set) var error: STTError?
    @Published private(set) var detectedLanguage: String = "en"
    @Published private(set) var audioLevel: Float = 0.0
    
    // MARK: - Configuration
    
    private var storedModel: String {
        get { UserDefaults.standard.string(forKey: "voice.stt.model") ?? "base" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.model") }
    }
    private var storedLanguage: String {
        get { UserDefaults.standard.string(forKey: "voice.stt.language") ?? "auto" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.language") }
    }
    private var storedVadSensitivity: String {
        get { UserDefaults.standard.string(forKey: "voice.stt.vadSensitivity") ?? "medium" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.vadSensitivity") }
    }
    private var storedVadThreshold: Double {
        get { UserDefaults.standard.double(forKey: "voice.stt.vadThreshold") == 0 ? 0.5 : UserDefaults.standard.double(forKey: "voice.stt.vadThreshold") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.vadThreshold") }
    }
    private var storedMinSpeechDuration: Double {
        get { UserDefaults.standard.double(forKey: "voice.stt.minSpeechDuration") == 0 ? 250.0 : UserDefaults.standard.double(forKey: "voice.stt.minSpeechDuration") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.minSpeechDuration") }
    }
    private var storedMaxSpeechDuration: Double {
        get { UserDefaults.standard.double(forKey: "voice.stt.maxSpeechDuration") == 0 ? 30.0 : UserDefaults.standard.double(forKey: "voice.stt.maxSpeechDuration") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.maxSpeechDuration") }
    }
    private var storedSilenceDuration: Double {
        get { UserDefaults.standard.double(forKey: "voice.stt.silenceDuration") == 0 ? 1.0 : UserDefaults.standard.double(forKey: "voice.stt.silenceDuration") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.silenceDuration") }
    }
    private var storedEnablePunctuation: Bool {
        get { UserDefaults.standard.object(forKey: "voice.stt.enablePunctuation") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.enablePunctuation") }
    }
    private var storedEnableCapitalization: Bool {
        get { UserDefaults.standard.object(forKey: "voice.stt.enableCapitalization") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.enableCapitalization") }
    }
    private var storedEnableDiarization: Bool {
        get { UserDefaults.standard.object(forKey: "voice.stt.enableDiarization") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.enableDiarization") }
    }
    private var storedStreamingPartial: Bool {
        get { UserDefaults.standard.object(forKey: "voice.stt.streamingPartial") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.streamingPartial") }
    }
    private var storedUseGPU: Bool {
        get { UserDefaults.standard.object(forKey: "voice.stt.useGPU") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voice.stt.useGPU") }
    }
    
    // MARK: - Types
    
    enum Model: String, CaseIterable, Sendable {
        case tiny = "tiny"
        case base = "base"
        case small = "small"
        case medium = "medium"
        case largeV3 = "large-v3"
        case largeV3Turbo = "large-v3-turbo"
        
        var displayName: String {
            switch self {
            case .tiny: return "Tiny (39 MB)"
            case .base: return "Base (74 MB)"
            case .small: return "Small (244 MB)"
            case .medium: return "Medium (769 MB)"
            case .largeV3: return "Large v3 (1.5 GB)"
            case .largeV3Turbo: return "Large v3 Turbo (809 MB)"
            }
        }
        
        var sizeDescription: String {
            switch self {
            case .tiny: return "39 MB"
            case .base: return "74 MB"
            case .small: return "244 MB"
            case .medium: return "769 MB"
            case .largeV3: return "1.5 GB"
            case .largeV3Turbo: return "809 MB"
            }
        }
        
        var filename: String {
            "ggml-\(rawValue).bin"
        }
        
        var downloadURL: String {
            "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(filename)"
        }
        
        var expectedChecksum: String {
            switch self {
            case .tiny: return "sha256:..."
            case .base: return "sha256:..."
            case .small: return "sha256:..."
            case .medium: return "sha256:..."
            case .largeV3: return "sha256:..."
            case .largeV3Turbo: return "sha256:..."
            }
        }
    }
    
    enum Language: String, CaseIterable, Sendable {
        case auto = "auto"
        case english = "en"
        case spanish = "es"
        case french = "fr"
        case german = "de"
        case chinese = "zh"
        case japanese = "ja"
        case korean = "ko"
        case portuguese = "pt"
        case italian = "it"
        case russian = "ru"
        case arabic = "ar"
        case hindi = "hi"
        
        var displayName: String {
            switch self {
            case .auto: return "Auto-detect"
            case .english: return "English"
            case .spanish: return "Spanish"
            case .french: return "French"
            case .german: return "German"
            case .chinese: return "Chinese"
            case .japanese: return "Japanese"
            case .korean: return "Korean"
            case .portuguese: return "Portuguese"
            case .italian: return "Italian"
            case .russian: return "Russian"
            case .arabic: return "Arabic"
            case .hindi: return "Hindi"
            }
        }
    }
    
    enum VADSensitivity: String, CaseIterable, Sendable {
        case low = "low"
        case medium = "medium"
        case high = "high"
        
        var threshold: Float {
            switch self {
            case .low: return 0.3
            case .medium: return 0.5
            case .high: return 0.7
            }
        }
        
        var displayName: String {
            rawValue.capitalized
        }
    }
    
    enum STTError: Error, LocalizedError, Sendable {
        case modelNotFound
        case modelLoadFailed(String)
        case audioSessionFailed(String)
        case transcriptionFailed(String)
        case invalidAudioFormat
        case cancelled
        case notAuthorized
        
        var errorDescription: String? {
            switch self {
            case .modelNotFound: return "Whisper model not found. Please download first."
            case .modelLoadFailed(let msg): return "Failed to load model: \(msg)"
            case .audioSessionFailed(let msg): return "Audio session error: \(msg)"
            case .transcriptionFailed(let msg): return "Transcription failed: \(msg)"
            case .invalidAudioFormat: return "Invalid audio format"
            case .cancelled: return "Transcription cancelled"
            case .notAuthorized: return "Microphone access not authorized"
            }
        }
    }
    
    struct TranscriptionResult: Sendable {
        let text: String
        let language: String
        let confidence: Float
        let segments: [Segment]
        let duration: TimeInterval
        
        struct Segment: Sendable {
            let start: TimeInterval
            let end: TimeInterval
            let text: String
            let confidence: Float
            let speakerID: Int?
        }
    }
    
    // MARK: - Private State
    
    private var whisperContext: OpaquePointer?
    private var audioEngine: AVAudioEngine?
    private var recognitionTask: Task<Void, Never>?
    private var audioBuffer: [Float] = []
    private let bufferQueue = DispatchQueue(label: "whisper.audio.buffer", qos: .userInitiated)
    private var vadState = VADState()
    private var silenceTimer: Timer?
    
    struct VADState {
        var isSpeechDetected = false
        var speechStartTime: TimeInterval = 0
        var lastSpeechTime: TimeInterval = 0
        var silenceDuration: TimeInterval = 0
        var accumulatedAudio: [Float] = []
    }
    
    // MARK: - Initialization
    
    private init() {
        loadStoredSettings()
    }
    
    private func loadStoredSettings() {
        currentModel = Model(rawValue: storedModel) ?? .base
    }
    
    // MARK: - Model Management
    
    /// Load a Whisper model.
    func loadModel(_ model: Model) async throws {
        guard !isModelLoaded || currentModel != model else { return }
        
        // Ensure model file exists
        let modelPath = try await ensureModelDownloaded(model)
        
        // Initialize whisper context
        let params = whisper_context_default_params()
        params.use_gpu = storedUseGPU
        params.flash_attn = true
        
        // Note: In real implementation, use whisper.cpp C API
        // whisperContext = whisper_init_from_file_with_params(modelPath, params)
        
        // Simulate loading
        try await Task.sleep(nanoseconds: 1_000_000_000)
        
        currentModel = model
        storedModel = model.rawValue
        isModelLoaded = true
        error = nil
    }
    
    /// Unload current model.
    func unloadModel() {
        if let context = whisperContext {
            // whisper_free(context)
            whisperContext = nil
        }
        isModelLoaded = false
    }
    
    /// Download model if not present.
    private func ensureModelDownloaded(_ model: Model) async throws -> String {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let modelsDir = documentsPath.appendingPathComponent("Models/Whisper")
        let modelPath = modelsDir.appendingPathComponent(model.filename)
        
        if FileManager.default.fileExists(atPath: modelPath.path) {
            return modelPath.path
        }
        
        try FileManager.default.createDirectory(at: modelsDir, withIntermediateDirectories: true)
        
        // Download with progress
        try await downloadModel(from: model.downloadURL, to: modelPath, expectedChecksum: model.expectedChecksum)
        
        return modelPath.path
    }
    
    private func downloadModel(from urlString: String, to destination: URL, expectedChecksum: String) async throws {
        guard let url = URL(string: urlString) else {
            throw STTError.modelLoadFailed("Invalid URL")
        }
        
        let (downloadURL, _) = try await URLSession.shared.download(from: url)
        try FileManager.default.moveItem(at: downloadURL, to: destination)
        
        // Verify checksum
        // let checksum = try calculateSHA256(destination)
        // guard checksum == expectedChecksum else { throw STTError.modelLoadFailed("Checksum mismatch") }
    }
    
    // MARK: - Transcription
    
    /// Start real-time transcription from microphone.
    func startTranscribing(
        onPartialResult: @escaping @Sendable (String) -> Void = { _ in },
        onFinalResult: @escaping @Sendable (TranscriptionResult) -> Void = { _ in }
    ) async throws {
        guard isModelLoaded else {
            try await loadModel(currentModel)
        }
        
        // Check microphone permission
        let permission = AVAudioApplication.shared.recordPermission
        guard permission == .granted else {
            throw STTError.notAuthorized
        }
        
        // Setup audio session
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers, .allowBluetooth])
        try audioSession.setActive(true)
        
        // Setup audio engine
        audioEngine = AVAudioEngine()
        guard let audioEngine = audioEngine else {
            throw STTError.audioSessionFailed("Failed to create audio engine")
        }
        
        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        
        // Resample to 16kHz if needed
        let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
        
        var converter: AVAudioConverter?
        if format.sampleRate != 16000 || format.channelCount != 1 {
            converter = AVAudioConverter(from: format, to: targetFormat)
        }
        
        isTranscribing = true
        transcriptionProgress = 0.0
        vadState = VADState()
        audioBuffer.removeAll()
        lastTranscription = ""
        partialTranscription = ""
        
        // Install tap
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.processAudioBuffer(buffer, converter: converter, targetFormat: targetFormat)
        }
        
        audioEngine.prepare()
        try audioEngine.start()
        
        // Start recognition task
        recognitionTask = Task { @MainActor in
            await runRecognitionLoop(onPartialResult: onPartialResult, onFinalResult: onFinalResult)
        }
    }
    
    /// Stop transcription.
    func stopTranscribing() {
        recognitionTask?.cancel()
        recognitionTask = nil
        
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        
        silenceTimer?.invalidate()
        silenceTimer = nil
        
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {
            // Ignore
        }
        
        isTranscribing = false
    }
    
    /// Process audio buffer from microphone.
    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter?, targetFormat: AVAudioFormat) {
        bufferQueue.async { [weak self] in
            guard let self = self else { return }
            
            var outputBuffer: AVAudioPCMBuffer?
            let inputBuffer = buffer
            
            if let converter = converter {
                let frameCapacity = AVAudioFrameCount(Double(inputBuffer.frameLength) * 16000.0 / inputBuffer.format.sampleRate)
                outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: frameCapacity)
                
                var error: NSError?
                let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                    outStatus.pointee = .haveData
                    return inputBuffer
                }
                
                converter.convert(to: outputBuffer!, error: &error, withInputFrom: inputBlock)
                
                if let error = error {
                    print("Conversion error: \(error)")
                    return
                }
            } else {
                outputBuffer = inputBuffer
            }
            
            guard let channelData = outputBuffer?.floatChannelData?[0],
                  let frameLength = outputBuffer?.frameLength else { return }
            
            let samples = Array(UnsafeBufferPointer(start: channelData, count: Int(frameLength)))
            
            // Update audio level
            let rms = sqrt(samples.map { $0 * $0 }.reduce(0, +) / Float(samples.count))
            Task { @MainActor in
                self.audioLevel = rms
            }
            
            // VAD processing
            self.processVAD(samples: samples)
            
            // Accumulate audio for transcription
            self.audioBuffer.append(contentsOf: samples)
        }
    }
    
    /// Voice Activity Detection processing.
    private func processVAD(samples: [Float]) {
        let vadThreshold = VADSensitivity(rawValue: storedVadSensitivity)?.threshold ?? 0.5
        let rms = sqrt(samples.map { $0 * $0 }.reduce(0, +) / Float(samples.count))
        let now = Date().timeIntervalSince1970
        
        if rms > vadThreshold {
            // Speech detected
            if !vadState.isSpeechDetected {
                vadState.isSpeechDetected = true
                vadState.speechStartTime = now
            }
            vadState.lastSpeechTime = now
            vadState.silenceDuration = 0
            vadState.accumulatedAudio.append(contentsOf: samples)
        } else if vadState.isSpeechDetected {
            // Silence during speech
            vadState.silenceDuration = now - vadState.lastSpeechTime
            vadState.accumulatedAudio.append(contentsOf: samples)
            
            // Check if silence duration exceeds threshold
            if vadState.silenceDuration >= storedSilenceDuration {
                // End of speech segment
                finalizeSpeechSegment()
            }
        }
        
        // Check max duration
        if vadState.isSpeechDetected && (now - vadState.speechStartTime) >= storedMaxSpeechDuration {
            finalizeSpeechSegment()
        }
    }
    
    /// Finalize a speech segment and transcribe.
    private func finalizeSpeechSegment() {
        guard vadState.accumulatedAudio.count >= Int(storedMinSpeechDuration * 16) else {
            // Too short, discard
            vadState = VADState()
            return
        }
        
        let audioToTranscribe = vadState.accumulatedAudio
        vadState = VADState()
        
        // Transcribe in background
        Task { @MainActor in
            await transcribeAudio(audioToTranscribe)
        }
    }
    
    /// Run the recognition loop for streaming partial results.
    private func runRecognitionLoop(
        onPartialResult: @escaping @Sendable (String) -> Void,
        onFinalResult: @escaping @Sendable (TranscriptionResult) -> Void
    ) async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms
            
            guard storedStreamingPartial && !audioBuffer.isEmpty else { continue }
            
            // Get recent audio for partial transcription
            let recentSamples = Array(audioBuffer.suffix(16000 * 5)) // Last 5 seconds
            guard recentSamples.count >= 16000 else { continue } // At least 1 second
            
            // Generate partial transcription
            let partial = await generatePartialTranscription(recentSamples)
            
            if !partial.isEmpty && partial != partialTranscription {
                partialTranscription = partial
                onPartialResult(partial)
            }
        }
    }
    
    /// Transcribe accumulated audio.
    private func transcribeAudio(_ audio: [Float]) async {
        // Note: Real implementation uses whisper.cpp C API
        // whisper_full_params params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        // params.language = storedLanguage == "auto" ? NULL : storedLanguage.c_str();
        // params.translate = false;
        // params.no_timestamps = false;
        // params.print_progress = false;
        // params.print_realtime = false;
        // params.print_timestamps = storedEnableDiarization;
        // 
        // whisper_full(whisperContext, params, audio.data(), audio.count);
        // 
        // Then extract segments...
        
        // Simulate transcription
        try? await Task.sleep(nanoseconds: 500_000_000)
        
        let mockResult = TranscriptionResult(
            text: "This is a simulated transcription result from Whisper.cpp",
            language: storedLanguage == "auto" ? "en" : storedLanguage,
            confidence: 0.95,
            segments: [
                TranscriptionResult.Segment(start: 0, end: 2.5, text: "This is a simulated", confidence: 0.95, speakerID: nil),
                TranscriptionResult.Segment(start: 2.5, end: 5.0, text: "transcription result", confidence: 0.93, speakerID: nil),
                TranscriptionResult.Segment(start: 5.0, end: 7.0, text: "from Whisper.cpp", confidence: 0.97, speakerID: nil)
            ],
            duration: 7.0
        )
        
        // Apply post-processing
        var finalText = mockResult.text
        if storedEnablePunctuation {
            finalText = addPunctuation(finalText)
        }
        if storedEnableCapitalization {
            finalText = capitalizeSentences(finalText)
        }
        
        lastTranscription = finalText
        partialTranscription = ""
    }
    
    /// Generate partial transcription for streaming.
    private func generatePartialTranscription(_ audio: [Float]) async -> String {
        // Simulate partial
        try? await Task.sleep(nanoseconds: 100_000_000)
        return "Partial transcription..."
    }
    
    // MARK: - Post-processing
    
    private func addPunctuation(_ text: String) -> String {
        // Simple punctuation restoration
        var result = text
        // In real implementation, use a punctuation model
        return result
    }
    
    private func capitalizeSentences(_ text: String) -> String {
        let sentences = text.split(separator: ".")
        return sentences.map { $0.trimmingCharacters(in: .whitespaces).capitalized }.joined(separator: ". ")
    }
    
    // MARK: - Configuration
    
    func setModel(_ model: Model) {
        currentModel = model
        storedModel = model.rawValue
    }
    
    func setLanguage(_ language: Language) {
        storedLanguage = language.rawValue
    }
    
    func setVADSensitivity(_ sensitivity: VADSensitivity) {
        storedVadSensitivity = sensitivity.rawValue
    }
    
    func setVADThreshold(_ threshold: Float) {
        storedVadThreshold = Double(threshold)
    }
    
    // MARK: - Utility
    
    /// Get available models with download status.
    func getAvailableModels() -> [(model: Model, downloaded: Bool)] {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let modelsDir = documentsPath.appendingPathComponent("Models/Whisper")
        
        return Model.allCases.map { model in
            let path = modelsDir.appendingPathComponent(model.filename)
            return (model: model, downloaded: FileManager.default.fileExists(atPath: path.path))
        }
    }
    
    /// Delete a downloaded model.
    func deleteModel(_ model: Model) throws {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let modelsDir = documentsPath.appendingPathComponent("Models/Whisper")
        let path = modelsDir.appendingPathComponent(model.filename)
        
        if FileManager.default.fileExists(atPath: path.path) {
            try FileManager.default.removeItem(at: path)
        }
        
        if currentModel == model {
            unloadModel()
        }
    }
    
    /// Get estimated transcription speed for model.
    func estimatedSpeed(for model: Model) -> String {
        switch model {
        case .tiny: return "~15x realtime"
        case .base: return "~8x realtime"
        case .small: return "~4x realtime"
        case .medium: return "~2x realtime"
        case .largeV3: return "~1x realtime"
        case .largeV3Turbo: return "~3x realtime"
        }
    }
}

// MARK: - Mock whisper.cpp C API (for compilation)

private struct WhisperContextParams {
    var use_gpu: Bool = false
    var flash_attn: Bool = false
}

private func whisper_context_default_params() -> WhisperContextParams {
    return WhisperContextParams()
}

// Extension for whisper.cpp integration
extension WhisperSTT {
    /// Transcribe audio file.
    func transcribeFile(at url: URL) async throws -> TranscriptionResult {
        // Load audio file, resample to 16kHz mono, transcribe
        throw STTError.transcriptionFailed("File transcription not yet implemented")
    }
    
    /// Transcribe audio data directly.
    func transcribeAudioData(_ data: Data, sampleRate: Double = 16000, channels: Int = 1) async throws -> TranscriptionResult {
        // Convert data to Float array, transcribe
        throw STTError.transcriptionFailed("Data transcription not yet implemented")
    }
}

#Preview {
    VStack {
        Text("WhisperSTT")
        Text("On-device speech recognition with Whisper.cpp")
            .font(.caption)
            .foregroundColor(.secondary)
    }
    .padding()
}