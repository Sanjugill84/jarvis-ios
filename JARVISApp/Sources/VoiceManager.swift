import Foundation
@preconcurrency import AVFoundation
import Speech

/// Voice interaction: text-to-speech and speech-to-text using AVFoundation.
@MainActor
final class VoiceManager: NSObject, ObservableObject, @preconcurrency AVSpeechSynthesizerDelegate {
    static let shared = VoiceManager()

    @Published var isSpeaking = false
    @Published var isListening = false
    @Published var voiceEnabled = true
    @Published var onDeviceSpeechOnly = true
    @Published var lastError: String?

    private let synthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    private override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Speak text using the device's TTS engine.
    func speak(_ text: String) {
        guard voiceEnabled else { return }

        stopSpeaking()

        let utterance = AVSpeechUtterance(string: text)
        let hasDevanagari = text.unicodeScalars.contains {
            (0x0900...0x097F).contains(Int($0.value))
        }
        // Match the spoken script: Hindi for Devanagari, Indian English otherwise.
        let language = hasDevanagari ? "hi-IN" : "en-IN"
        let preferredLanguage = Locale.preferredLanguages.first ?? "en-US"
        utterance.voice = AVSpeechSynthesisVoice(language: language)
            ?? AVSpeechSynthesisVoice(language: preferredLanguage)
            ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.5
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0

        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    // AVFoundation owns the callback execution context. Hop to MainActor before
    // mutating published UI state rather than assuming the callback queue.
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor [weak self] in
            self?.isSpeaking = false
        }
    }

    /// Start listening for speech input.
    func startListening(onResult: @escaping @MainActor @Sendable (String) -> Void) {
        guard let speechRecognizer = speechRecognizer,
              speechRecognizer.isAvailable else {
            lastError = "Speech recognition is not currently available."
            print("VoiceManager: Speech recognition not available")
            return
        }

        if onDeviceSpeechOnly && !speechRecognizer.supportsOnDeviceRecognition {
            lastError = "On-device speech recognition is unavailable for the selected system locale. Network recognition remains disabled."
            return
        }
        lastError = nil

        stopListening()

#if os(iOS)
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            lastError = "Audio session error: \(error.localizedDescription)"
            print("VoiceManager: Audio session error: \(error)")
            return
        }
#endif

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true
        recognitionRequest.requiresOnDeviceRecognition = onDeviceSpeechOnly
        recognitionRequest.contextualStrings = [
            "JARVIS", "Sanju", "Tailscale", "MCP", "Qwen", "Ollama",
            "OpenCode", "Kali Linux", "Amazon EC2", "FastMCP",
            "GGUF", "llama.cpp", "SideStore", "Feather", "iLoader"
        ]

        let inputNode = audioEngine.inputNode
        recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { result, error in
            if let result = result {
                let transcript = result.bestTranscription.formattedString
                Task { @MainActor in
                    onResult(transcript)
                }
            }
            if error != nil || (result?.isFinal ?? false) {
                Task { @MainActor [weak self] in
                    self?.stopListening()
                }
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputNode.outputFormat(forBus: 0)) { buffer, _ in
            recognitionRequest.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isListening = true
        } catch {
            lastError = "Audio engine error: \(error.localizedDescription)"
            print("VoiceManager: Audio engine error: \(error)")
        }
    }

    func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        isListening = false

#if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setActive(false)
        } catch {}
#endif
    }
}
