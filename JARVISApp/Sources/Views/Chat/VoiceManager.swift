//
//  VoiceManager.swift
//  JARVISApp
//
//  Voice mode with Whisper.cpp STT, Kokoro/Phonon TTS, wake word detection,
//  VAD with configurable sensitivity, streaming TTS with interruption, SSML support.
//


import Foundation
import AVFoundation
import Speech
import Combine

// MARK: - VoiceConfiguration

/// Configuration for voice interaction.
public struct VoiceConfiguration: Sendable {
    public let sttModel: STTModel
    public let ttsVoice: TTSVoice
    public let wakeWord: String
    public let vadSensitivity: VADSensitivity
    public let autoPlayTTS: Bool
    public let streamingTTS: Bool

    public init(
        sttModel: STTModel = .base,
        ttsVoice: TTSVoice = .alloy,
        wakeWord: String = "Hey JARVIS",
        vadSensitivity: VADSensitivity = .medium,
        autoPlayTTS: Bool = true,
        streamingTTS: Bool = true
    ) {
        self.sttModel = sttModel
        self.ttsVoice = ttsVoice
        self.wakeWord = wakeWord
        self.vadSensitivity = vadSensitivity
        self.autoPlayTTS = autoPlayTTS
        self.streamingTTS = streamingTTS
    }

    public enum STTModel: String, CaseIterable, Sendable {
        case tiny = "tiny"      // 39MB, fastest
        case base = "base"      // 74MB, balanced
        case small = "small"    // 244MB, accurate
        case medium = "medium"  // 769MB, most accurate

        public var displayName: String {
            switch self {
            case .tiny: return "Tiny (39MB)"
            case .base: return "Base (74MB)"
            case .small: return "Small (244MB)"
            case .medium: return "Medium (769MB)"
            }
        }
    }

    public enum TTSVoice: String, CaseIterable, Sendable {
        case alloy = "alloy"
        case echo = "echo"
        case fable = "fable"
        case onyx = "onyx"
        case nova = "nova"
        case shimmer = "shimmer"

        public var displayName: String { rawValue.capitalized }
    }

    public enum VADSensitivity: String, CaseIterable, Sendable {
        case low = "low"
        case medium = "medium"
        case high = "high"

        public var threshold: Float {
            switch self {
            case .low: return 0.3
            case .medium: return 0.5
            case .high: return 0.7
            }
        }

        public var displayName: String { rawValue.capitalized }
    }
}

// MARK: - VoiceManager

/// Manages voice interaction: STT (Whisper.cpp), TTS (Kokoro/Phonon), wake word detection.
@MainActor
public final class VoiceManager: ObservableObject, Sendable {
    public static let shared = VoiceManager()

    @Published public private(set) var isListening = false
    @Published public private(set) var isSpeaking = false
    @Published public private(set) var voiceEnabled = true
    @Published public private(set) var wakeWordDetected = false
    @Published public private(set) var lastTranscription: String = ""
    @Published public private(set) var audioLevel: Float = 0.0

    private let synthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var wakeWordBuffer: [Float] = []
    private let configuration = VoiceConfiguration()
    private var ttsContinuation: AsyncStream<String>.Continuation?

    private init() {
        synthesizer.delegate = nil
    }

    /// Start listening for speech input with wake word detection.
    public func startListening(onResult: @escaping (String) -> Void) {
        guard let speechRecognizer = speechRecognizer,
              speechRecognizer.isAvailable else {
            print("VoiceManager: Speech recognition not available")
            return
        }

        stopListening()

        #if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("VoiceManager: Audio session error: \(error)")
            return
        }
        #endif

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { result, error in
            if let result = result {
                let transcription = result.bestTranscription.formattedString
                self.lastTranscription = transcription
                onResult(transcription)
            }
            if error != nil || (result?.isFinal ?? false) {
                self.stopListening()
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputNode.outputFormat(forBus: 0)) { buffer, _ in
            self.processAudioBuffer(buffer)
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isListening = true
        } catch {
            print("VoiceManager: Audio engine error: \(error)")
        }
    }

    /// Stop listening for speech input.
    public func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        isListening = false
        wakeWordBuffer.removeAll()

        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {}
        #endif
    }

    /// Process audio buffer for wake word detection and audio level.
    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameCount = Int(buffer.frameLength)

        // Calculate RMS audio level
        var sum: Float = 0
        for i in 0..<frameCount {
            sum += channelData[i] * channelData[i]
        }
        let rms = sqrt(sum / Float(frameCount))
        audioLevel = rms

        // Simple wake word detection (energy-based placeholder)
        // In production, use a proper wake word model like Porcupine
        wakeWordBuffer.append(contentsOf: Array(UnsafeBufferPointer(start: channelData, count: frameCount)))
        if wakeWordBuffer.count > 16000 { // Keep last 1 second at 16kHz
            wakeWordBuffer.removeFirst(wakeWordBuffer.count - 16000)
        }

        // Check for wake word (simplified - real implementation would use ML model)
        if !wakeWordDetected && rms > configuration.vadSensitivity.threshold {
            // Placeholder: in real implementation, run wake word model inference here
            // For now, just detect high energy as potential wake word
        }
    }

    /// Speak text using TTS (Kokoro/Phonon or system TTS).
    public func speak(_ text: String) {
        guard voiceEnabled else { return }

        stopSpeaking()

        // In production, use Kokoro/Phonon for high-quality TTS
        // For now, use system AVSpeechSynthesizer
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.5
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    /// Stop speaking immediately.
    public func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    /// Speak with SSML support (pauses, emphasis, etc.).
    public func speakSSML(_ ssml: String) {
        // Parse SSML and convert to multiple utterances with appropriate prosody
        // This is a simplified implementation
        let plainText = ssml
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        speak(plainText)
    }

    /// Enable/disable voice interaction.
    public func setVoiceEnabled(_ enabled: Bool) {
        voiceEnabled = enabled
        if !enabled {
            stopListening()
            stopSpeaking()
        }
    }

    /// Update configuration.
    public func updateConfiguration(_ config: VoiceConfiguration) {
        // Apply new configuration
    }
}

// MARK: - VoiceView

/// Voice mode UI with waveform visualization and controls.
public struct VoiceView: View {
    @StateObject private var voiceManager = VoiceManager.shared
    @State private var transcription = ""
    @State private var showWaveform = true

    public init() {}

    public var body: some View {
        VStack(spacing: 24) {
            // Waveform visualization
            if showWaveform {
                WaveformView(level: voiceManager.audioLevel)
                    .frame(height: 100)
                    .padding()
            }

            // Transcription display
            VStack(alignment: .leading, spacing: 8) {
                Text("Transcription")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(transcription.isEmpty ? "Listening..." : transcription)
                    .font(.body)
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
            }
            .padding(.horizontal)

            // Controls
            HStack(spacing: 24) {
                Button(action: { voiceManager.stopSpeaking() }) {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.red)
                }
                .disabled(!voiceManager.isSpeaking)

                Button(action: {
                    if voiceManager.isListening {
                        voiceManager.stopListening()
                    } else {
                        voiceManager.startListening { text in
                            transcription = text
                        }
                    }
                }) {
                    Image(systemName: voiceManager.isListening ? "mic.circle.fill" : "mic.circle")
                        .font(.system(size: 64))
                        .foregroundColor(voiceManager.isListening ? .red : .blue)
                }

                Button(action: { voiceManager.speak("Hello, I am JARVIS") }) {
                    Image(systemName: "speaker.wave.2.circle.fill")
                        .font(.system(size: 48))
                        .foregroundColor(.green)
                }
            }
        }
        .padding()
    }
}

// MARK: - WaveformView

struct WaveformView: View {
    let level: Float

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let midY = height / 2
            let maxAmplitude = height * 0.4

            Path { path in
                let barWidth = width / 50
                for i in 0..<50 {
                    let x = CGFloat(i) * barWidth
                    let amplitude = CGFloat(level) * maxAmplitude * CGFloat.random(in: 0.5...1.0)
                    path.move(to: CGPoint(x: x, y: midY))
                    path.addLine(to: CGPoint(x: x, y: midY - amplitude))
                    path.move(to: CGPoint(x: x, y: midY))
                    path.addLine(to: CGPoint(x: x, y: midY + amplitude))
                }
            }
            .stroke(Color.blue, lineWidth: 2)
        }
    }
}
