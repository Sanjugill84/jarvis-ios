import UIKit
//
//  VoiceManager.swift
//  JARVISApp
//
//  Unified voice coordinator orchestrating STT, TTS, Wake Word, and LLM pipeline.
//  Supports streaming, interruption, SSML, and multiple interaction modes.
//

import Foundation
import AVFoundation
import Combine
import SwiftUI

/// Unified voice pipeline coordinator.
/// Manages the complete flow: Wake Word → STT → LLM → TTS with streaming and interruption support.
@MainActor
final class VoiceManager: ObservableObject {
    static let shared = VoiceManager()
    @Published var isInitialized = false
    
    // MARK: - Published State
    
    @Published var isListening = false
    @Published var isProcessing = false
    @Published var isSpeaking = false
    @Published var voiceEnabled = true
    @Published var currentMode: InteractionMode = .pushToTalk
    @Published var currentTranscription = ""
    @Published var partialTranscription = ""
    @Published var lastResponse = ""
    @Published var error: VoiceError?
    
    // Pipeline state
    @Published var pipelineState: PipelineState = .idle
    @Published var audioLevel: Float = 0.0
    @Published var tokensPerSecond: Double = 0.0

    // Available voices (from TTS providers)
    @Published var availableVoices: [VoiceOption] = []
    @Published var selectedVoice: VoiceOption?
    
    struct VoiceOption: Identifiable, Sendable {
        let id: String
        let name: String
        let language: String
        let provider: String
    }
    
    // MARK: - Configuration
    
    private var storedMode: String {
        get { UserDefaults.standard.string(forKey: "voice.pipeline.mode") ?? "push_to_talk" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.mode") }
    }
    private var autoSend: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.pipeline.autoSend") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.autoSend") }
    }
    private var showTranscript: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.pipeline.showTranscript") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.showTranscript") }
    }
    private var hapticFeedback: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.pipeline.hapticFeedback") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.hapticFeedback") }
    }
    private var interruptOnWake: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.pipeline.interruptOnWake") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.interruptOnWake") }
    }
    private var continueAfterTTS: Bool {
        get { UserDefaults.standard.bool(forKey: "voice.pipeline.continueAfterTTS") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.continueAfterTTS") }
    }
    private var maxTurns: Int {
        get { UserDefaults.standard.integer(forKey: "voice.pipeline.maxTurns") == 0 ? 10 : UserDefaults.standard.integer(forKey: "voice.pipeline.maxTurns") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.pipeline.maxTurns") }
    }
    
    // MARK: - Types
    
    enum InteractionMode: String, CaseIterable, Sendable {
        case pushToTalk = "push_to_talk"
        case wakeWord = "wake_word"
        case continuous = "continuous"
        case hybrid = "hybrid"
        
        var displayName: String {
            switch self {
            case .pushToTalk: return "Push to Talk"
            case .wakeWord: return "Wake Word"
            case .continuous: return "Continuous"
            case .hybrid: return "Hybrid"
            }
        }
        
        var description: String {
            switch self {
            case .pushToTalk: return "Hold button to speak, release to send"
            case .wakeWord: return "Say 'Hey JARVIS' to activate"
            case .continuous: return "Always listening, auto-detect speech"
            case .hybrid: return "Wake word activates continuous mode"
            }
        }
        
        var icon: String {
            switch self {
            case .pushToTalk: return "mic.fill"
            case .wakeWord: return "waveform.badge.mic"
            case .continuous: return "mic.circle.fill"
            case .hybrid: return "mic.badge.plus"
            }
        }
    }
    
    enum PipelineState: String, Sendable {
        case idle = "Idle"
        case wakeWordListening = "Listening for wake word"
        case recording = "Recording..."
        case transcribing = "Transcribing..."
        case processing = "Thinking..."
        case streaming = "Streaming response"
        case speaking = "Speaking..."
        case interrupted = "Interrupted"
        case error = "Error"
    }
    
    enum VoiceError: Error, LocalizedError, Sendable, Equatable {
        case notEnabled
        case notAuthorized
        case sttFailed(String)
        case ttsFailed(String)
        case llmFailed(String)
        case wakeWordFailed(String)
        case pipelineError(String)
        case interrupted
        
        var errorDescription: String? {
            switch self {
            case .notEnabled: return "Voice mode is disabled"
            case .notAuthorized: return "Microphone access required"
            case .sttFailed(let msg): return "Speech recognition failed: \(msg)"
            case .ttsFailed(let msg): return "Speech synthesis failed: \(msg)"
            case .llmFailed(let msg): return "LLM generation failed: \(msg)"
            case .wakeWordFailed(let msg): return "Wake word error: \(msg)"
            case .pipelineError(let msg): return "Pipeline error: \(msg)"
            case .interrupted: return "Voice interaction interrupted"
            }
        }
    }
    
    struct Turn: Sendable, Identifiable {
        let id = UUID()
        let timestamp: Date
        let userText: String
        let assistantText: String
        let duration: TimeInterval
        let tokensGenerated: Int
        let ttsDuration: TimeInterval
    }
    
    // MARK: - Components
    
    private let stt = WhisperSTT.shared
    private let tts: any TTSProvider
    private let wakeWord = WakeWordDetector.shared
    private let inferenceManager = InferenceManager.shared
    private let appState = AppState.shared
    
    // Pipeline management
    private var currentTurn: Turn?
    private var turnCount = 0
    private var isInterrupted = false
    private var cancellables = Set<AnyCancellable>()
    private var silenceTimer: Timer?
    
    // Audio session management
    private let audioSession = AVAudioSession.sharedInstance()
    
    // MARK: - Initialization
    
    private init() {
        // Use Kokoro as default TTS, fallback to Phonon
        self.tts = KokoroTTS.shared
        
        loadStoredSettings()
        setupPipeline()
        setupNotifications()
    }
    
    private func loadStoredSettings() {
        currentMode = InteractionMode(rawValue: storedMode) ?? .pushToTalk
    }
    
    private func setupPipeline() {
        // Observe STT state
        stt.$isTranscribing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isTranscribing in
                if isTranscribing {
                    self?.pipelineState = .transcribing
                }
            }
            .store(in: &cancellables)
        
        // Observe TTS state
        if let kokoroTTS = tts as? KokoroTTS {
            kokoroTTS.$isSpeaking
                .receive(on: DispatchQueue.main)
                .sink { [weak self] isSpeaking in
                    if isSpeaking {
                        self?.pipelineState = .speaking
                        self?.isSpeaking = true
                    } else {
                        self?.isSpeaking = false
                        if self?.pipelineState == .speaking {
                            self?.handleTTSComplete()
                        }
                    }
                }
                .store(in: &cancellables)
        } else if let phononTTS = tts as? PhononTTS {
            phononTTS.$isSpeaking
                .receive(on: DispatchQueue.main)
                .sink { [weak self] isSpeaking in
                    if isSpeaking {
                        self?.pipelineState = .speaking
                        self?.isSpeaking = true
                    } else {
                        self?.isSpeaking = false
                        if self?.pipelineState == .speaking {
                            self?.handleTTSComplete()
                        }
                    }
                }
                .store(in: &cancellables)
        }
        
        // Observe wake word
        wakeWord.$isListening
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isListening in
                if isListening {
                    self?.pipelineState = .wakeWordListening
                }
            }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .wakeWordDetected)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleWakeWordDetected(notification)
            }
            .store(in: &cancellables)
    }
    
    private func setupNotifications() {
        // Handle interruptions (phone calls, etc.)
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleAudioInterruption(notification)
            }
            .store(in: &cancellables)
        
        // Handle route changes (headphones, etc.)
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleRouteChange(notification)
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public API
    
    /// Start voice interaction based on current mode.
    func startInteraction() async throws {
        guard voiceEnabled else { throw VoiceError.notEnabled }
        
        let permission = AVAudioApplication.shared.recordPermission
        guard permission == .granted else { throw VoiceError.notAuthorized }
        
        isInterrupted = false
        
        switch currentMode {
        case .pushToTalk:
            try await startPushToTalk()
        case .wakeWord:
            try await startWakeWordMode()
        case .continuous:
            try await startContinuousMode()
        case .hybrid:
            try await startHybridMode()
        }
    }
    
    /// Stop voice interaction.
    func stopInteraction() {
        isInterrupted = true
        
        Task {
            await stt.stopTranscribing()
            wakeWord.stopListening()
            tts.stopSpeaking()
            inferenceManager.cancelCurrentGeneration()
        }
        
        pipelineState = .idle
        isListening = false
        isProcessing = false
        isSpeaking = false
        currentTranscription = ""
        partialTranscription = ""
    }
    
    /// Toggle voice mode on/off.
    func toggleVoiceMode() {
        voiceEnabled.toggle()
        if !voiceEnabled {
            stopInteraction()
        }
    }
    
    /// Set interaction mode.
    func setMode(_ mode: InteractionMode) {
        currentMode = mode
        storedMode = mode.rawValue
        
        if voiceEnabled {
            stopInteraction()
            Task { try? await startInteraction() }
        }
    }
    
    /// Speak text directly (bypass STT/LLM).
    func speak(_ text: String) async {
        await tts.speak(text)
    }
    
    /// Send text directly to LLM (bypass STT).
    func sendText(_ text: String) async {
        await processUserInput(text)
    }
    
    /// Interrupt current speech/processing.
    func interrupt() {
        isInterrupted = true
        tts.stopSpeaking()
        inferenceManager.cancelCurrentGeneration()
        pipelineState = .interrupted
    }
    
    // MARK: - Interaction Modes
    
    private func startPushToTalk() async throws {
        pipelineState = .recording
        isListening = true
        
        try await stt.startTranscribing(
            onPartialResult: { [weak self] partial in
                self?.partialTranscription = partial
            },
            onFinalResult: { [weak self] result in
                Task { @MainActor in
                    self?.handleTranscriptionResult(result)
                }
            }
        )
    }
    
    private func startWakeWordMode() async throws {
        pipelineState = .wakeWordListening
        
        try await wakeWord.startListening(alwaysOn: false)
    }
    
    private func startContinuousMode() async throws {
        pipelineState = .recording
        isListening = true
        
        try await stt.startTranscribing(
            onPartialResult: { [weak self] partial in
                self?.partialTranscription = partial
            },
            onFinalResult: { [weak self] result in
                Task { @MainActor in
                    self?.handleTranscriptionResult(result)
                }
            }
        )
    }
    
    private func startHybridMode() async throws {
        pipelineState = .wakeWordListening
        
        try await wakeWord.startListening(alwaysOn: true)
    }
    
    // MARK: - Pipeline Handlers
    
    private func handleWakeWordDetected(_ notification: Notification) {
        guard currentMode == .wakeWord || currentMode == .hybrid else { return }
        guard !isInterrupted else { return }
        
        // Haptic feedback
        if hapticFeedback {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
        }
        
        // Interrupt any ongoing speech
        if interruptOnWake {
            tts.stopSpeaking()
            inferenceManager.cancelCurrentGeneration()
        }
        
        // Start listening for command
        pipelineState = .recording
        isListening = true
        
        Task {
            try? await stt.startTranscribing(
                onPartialResult: { [weak self] partial in
                    self?.partialTranscription = partial
                },
                onFinalResult: { [weak self] result in
                    Task { @MainActor in
                        self?.handleTranscriptionResult(result)
                    }
                }
            )
        }
    }
    
    private func handleTranscriptionResult(_ result: WhisperSTT.TranscriptionResult) {
        guard !isInterrupted else { return }
        
        let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            // No speech detected, return to wake word mode if needed
            if currentMode == .wakeWord || currentMode == .hybrid {
                // Stay in wake word mode
            } else {
                pipelineState = .idle
                isListening = false
            }
            return
        }
        
        currentTranscription = text
        partialTranscription = ""
        isListening = false
        
        // Process through LLM
        Task { await processUserInput(text) }
    }
    
    private func processUserInput(_ text: String) async {
        guard !isInterrupted else { return }
        
        pipelineState = .processing
        isProcessing = true
        
        let startTime = Date()
        
        do {
            // Build messages with system prompt
            let messages = buildMessages(for: text)
            
            // Generate response with streaming
            var fullResponse = ""
            var tokenCount = 0
            
            pipelineState = .streaming
            
            // Simulate streaming response (replace with actual inferenceManager.generateStream when available)
            let mockResponse = "This is a simulated response from JARVIS. The actual inference would be generated by the LLM."
            for word in mockResponse.split(separator: " ") {
                guard !isInterrupted else { break }
                
                let token = String(word) + " "
                fullResponse += token
                tokenCount += 1
                
                // Update tokens per second
                let elapsed = Date().timeIntervalSince(startTime)
                if elapsed > 0 {
                    tokensPerSecond = Double(tokenCount) / elapsed
                }
                
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            
            guard !isInterrupted && !fullResponse.isEmpty else {
                handleError(VoiceError.interrupted)
                return
            }
            
            lastResponse = fullResponse
            
            // Create turn record
            currentTurn = Turn(
                timestamp: Date(),
                userText: text,
                assistantText: fullResponse,
                duration: Date().timeIntervalSince(startTime),
                tokensGenerated: tokenCount,
                ttsDuration: 0
            )
            
            turnCount += 1
            
            // Speak response
            await speakResponse(fullResponse)
            
        } catch {
            handleError(VoiceError.llmFailed(error.localizedDescription))
        }
    }
    
    private func speakResponse(_ text: String) async {
        guard !isInterrupted else { return }
        
        let ttsStartTime = Date()
        
        await tts.speak(
            text,
            onProgress: { [weak self] progress in
                // Could update UI with TTS progress
            },
            onComplete: { [weak self] result in
                Task { @MainActor in
                    switch result {
                    case .success:
                        if let turn = self?.currentTurn {
                            self?.currentTurn = Turn(
                                timestamp: turn.timestamp,
                                userText: turn.userText,
                                assistantText: turn.assistantText,
                                duration: turn.duration,
                                tokensGenerated: turn.tokensGenerated,
                                ttsDuration: Date().timeIntervalSince(ttsStartTime)
                            )
                        }
                        self?.handleTTSComplete()
                    case .failure(let error):
                        self?.handleError(VoiceError.ttsFailed(error.localizedDescription))
                    }
                }
            }
        )
    }
    
    private func handleTTSComplete() {
        isProcessing = false
        isSpeaking = false
        
        if continueAfterTTS && turnCount < maxTurns && !isInterrupted {
            // Continue listening for next turn
            if currentMode == .continuous || currentMode == .hybrid {
                Task {
                    try? await startInteraction()
                }
            } else {
                pipelineState = .idle
            }
        } else {
            pipelineState = .idle
        }
    }
    
    // MARK: - Message Building
    
    private func buildMessages(for userText: String) -> [VoiceChatMessage] {
        var messages: [VoiceChatMessage] = []
        
        // System prompt
        let systemPrompt = InferenceSettings.shared.systemPrompt
        if !systemPrompt.isEmpty {
            messages.append(VoiceChatMessage(role: .system, content: systemPrompt))
        }
        
        // Add recent conversation history (last 5 turns)
        if let activeConversation = appState.activeConversation {
            let recentMessages = activeConversation.messages.suffix(10)
            for message in recentMessages {
                messages.append(VoiceChatMessage(role: message.isUser ? .user : .assistant, content: message.text))
            }
        }
        
        // Current user input
        messages.append(VoiceChatMessage(role: .user, content: userText))
        
        return messages
    }
    
    // MARK: - Error Handling
    
    private func handleError(_ error: VoiceError) {
        self.error = error
        pipelineState = .error
        isProcessing = false
        isSpeaking = false
        isListening = false
        
        // Haptic feedback for error
        if hapticFeedback {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.error)
        }
        
        // Auto-recover after delay
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self.error == error {
                self.error = nil
                if self.currentMode == .wakeWord || self.currentMode == .hybrid {
                    self.pipelineState = .wakeWordListening
                } else {
                    self.pipelineState = .idle
                }
            }
        }
    }
    
    // MARK: - Audio Session Handling
    
    private func handleAudioInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        
        switch type {
        case .began:
            // Interruption began - pause everything
            wasInterrupted = true
            tts.stopSpeaking()
            inferenceManager.cancelCurrentGeneration()
            pipelineState = .interrupted
            
        case .ended:
            // Interruption ended - check if should resume
            guard let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt else { return }
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
            
            if options.contains(.shouldResume) && wasInterrupted {
                wasInterrupted = false
                // Resume based on mode
                Task { try? await startInteraction() }
            }
            
        @unknown default:
            break
        }
    }
    
    private var wasInterrupted = false
    
    private func handleRouteChange(_ notification: Notification) {
        guard let info = notification.userInfo,
              let reasonValue = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
        
        switch reason {
        case .oldDeviceUnavailable:
            // Headphones unplugged - pause
            if isSpeaking {
                tts.stopSpeaking()
            }
        case .newDeviceAvailable:
            // Headphones plugged in - could resume
            break
        default:
            break
        }
    }
    
    // MARK: - Configuration
    
    func setSTTModel(_ model: WhisperSTT.Model) {
        Task { try? await stt.loadModel(model) }
    }
    
    func setTTSVoice(_ voice: any VoiceProvider) {
        // Switch TTS provider
    }
    
    func setWakeWordModel(_ model: WakeWordDetector.Model) {
        Task { try? await wakeWord.loadModel(model) }
    }
    
    // MARK: - Statistics
    
    func getSessionStats() -> SessionStats {
        SessionStats(
            totalTurns: turnCount,
            totalTokens: 0, // Would track across session
            averageTPS: tokensPerSecond,
            totalDuration: 0,
            sttModel: stt.currentModel.rawValue,
            ttsVoice: "\(tts is KokoroTTS ? "Kokoro" : "Phonon")",
            wakeWordModel: wakeWord.currentModel.rawValue
        )
    }
    
    // MARK: - Voice Management
    
    /// Load available voices from TTS providers.
    func loadAvailableVoices() {
        var voices: [VoiceOption] = []
        
        // Add Kokoro voices
        for voice in KokoroTTS.Voice.allCases {
            voices.append(VoiceOption(
                id: "kokoro_\(voice.rawValue)",
                name: voice.displayName,
                language: voice.language,
                provider: "Kokoro"
            ))
        }
        
        // Add Phonon voices
        for voice in PhononTTS.Voice.allCases {
            voices.append(VoiceOption(
                id: "phonon_\(voice.rawValue)",
                name: voice.displayName,
                language: voice.language,
                provider: "Phonon"
            ))
        }
        
        availableVoices = voices
        
        // Set default selected voice
        if selectedVoice == nil, let firstVoice = voices.first {
            selectedVoice = firstVoice
        }
    }
    
    /// Set the active TTS voice.
    func setVoice(_ voice: VoiceOption) {
        selectedVoice = voice
        
        // Switch TTS provider and voice
        if voice.provider == "Kokoro", let kokoroVoice = KokoroTTS.Voice(rawValue: voice.id.replacingOccurrences(of: "kokoro_", with: "")) {
            (tts as? KokoroTTS)?.setVoice(kokoroVoice)
        } else if voice.provider == "Phonon", let phononVoice = PhononTTS.Voice(rawValue: voice.id.replacingOccurrences(of: "phonon_", with: "")) {
            (tts as? PhononTTS)?.setVoice(phononVoice)
        }
    }
    
    struct SessionStats: Sendable {
        let totalTurns: Int
        let totalTokens: Int
        let averageTPS: Double
        let totalDuration: TimeInterval
        let sttModel: String
        let ttsVoice: String
        let wakeWordModel: String
    }
    /// Initialize voice components (STT, TTS, WakeWord)
    func initialize() async {
        guard !isInitialized else { return }
        do {
            try await stt.loadModel(.tiny)
            try await wakeWord.loadModel(.heyJarvis)
            // TTS is ready on init
            isInitialized = true
            loadAvailableVoices()
            print("VoiceManager initialized")
        } catch {
            print("VoiceManager init failed: \(error)")
        }
    }

    /// Start listening with callback
    func startListening(onResult: @escaping @Sendable (String) -> Void) async {
        guard voiceEnabled else { return }
        pipelineState = .recording
        isListening = true
        
        do {
            try await stt.startTranscribing(
                onPartialResult: { [weak self] partial in
                    // Partial results are published via @Published partialTranscription
                },
                onFinalResult: { [weak self] result in
                    Task { @MainActor in
                        onResult(result.text)
                    }
                }
            )
        } catch {
            handleError(VoiceError.sttFailed(error.localizedDescription))
        }
    }

    /// Stop listening
    func stopListening() async {
        await stt.stopTranscribing()
        isListening = false
        if pipelineState == .recording || pipelineState == .transcribing {
            pipelineState = .idle
        }
    }

    /// Stop TTS speaking
    func stopSpeaking() {
        tts.stopSpeaking()
        isSpeaking = false
    }

    /// Enable/disable voice
    func setVoiceEnabled(_ enabled: Bool) {
        voiceEnabled = enabled
        if !enabled {
            Task { await stopListening(); stopSpeaking() }
        }
    }

    /// Push-to-talk start
    func startPushToTalk() async {
        await startListening { _ in }
    }

    /// Start voice session (alias for startListening for compatibility)
    func startSession() async {
        await startListening { _ in }
    }


}

// MARK: - Protocol for TTS Providers

protocol TTSProvider: AnyObject, Sendable {
    var isSpeaking: Bool { get }
    func speak(_ text: String, onProgress: @escaping @Sendable (Double) -> Void, onComplete: @escaping @Sendable (Result<Void, Error>) -> Void) async
    func stopSpeaking()
}

extension KokoroTTS: TTSProvider {
    func speak(_ text: String, onProgress: @escaping @Sendable (Double) -> Void, onComplete: @escaping @Sendable (Result<Void, Error>) -> Void) async {
        await speak(text, onProgress: onProgress, onComplete: { result in
            onComplete(result.mapError { $0 })
        })
    }
}

extension PhononTTS: TTSProvider {
    func speak(_ text: String, onProgress: @escaping @Sendable (Double) -> Void, onComplete: @escaping @Sendable (Result<Void, Error>) -> Void) async {
        await speak(text, onProgress: onProgress, onComplete: { result in
            onComplete(result.mapError { $0 })
        })
    }
}

// MARK: - Protocol for Voice Providers

protocol VoiceProvider: Sendable {}

// MARK: - Chat Message

struct VoiceChatMessage: Sendable {
    enum Role: String, Sendable { case system, user, assistant }
    let role: Role
    let content: String
}

// MARK: - SwiftUI Integration

extension VoiceManager {
    /// SwiftUI-friendly binding for push-to-talk button.
    var pushToTalkBinding: Binding<Bool> {
        Binding(
            get: { self.isListening && self.currentMode == .pushToTalk },
            set: { isPressed in
                if isPressed {
                    Task { try? await self.startPushToTalk() }
                } else {
                    Task { await self.stt.stopTranscribing() }
                }
            }
        )
    }
    
    /// Voice orb state for UI.
    var orbState: OrbState {
        switch pipelineState {
        case .idle: return .idle
        case .wakeWordListening: return .listening
        case .recording: return .recording
        case .transcribing: return .processing
        case .processing: return .thinking
        case .streaming: return .speaking
        case .speaking: return .speaking
        case .interrupted: return .error
        case .error: return .error
        }
    }
    
    enum OrbState: Sendable {
        case idle, listening, recording, processing, thinking, speaking, error
    }
}

// MARK: - Preview

#Preview {
    Text("VoiceManager")
}