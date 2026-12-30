import Foundation
@preconcurrency import AVFoundation
import Speech

/// Voice interaction: text-to-speech and speech-to-text using AVFoundation.
@MainActor
final class VoiceManager: ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = VoiceManager()

    @Published var isSpeaking = false
    @Published var isListening = false
    @Published var voiceEnabled = true

    private let synthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    private init() {
        synthesizer.delegate = self
    }

    /// Speak text using the device's TTS engine.
    func speak(_ text: String) {
        guard voiceEnabled else { return }

        stopSpeaking()

        let utterance = AVSpeechUtterance(string: text)
        let preferredLanguage = Locale.preferredLanguages.first ?? "en-US"
        utterance.voice = AVSpeechSynthesisVoice(language: preferredLanguage)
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

    /// Start listening for speech input.
    func startListening(onResult: @escaping (String) -> Void) {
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
        // Prefer local recognition whenever this locale/device combination supports it.
        recognitionRequest.requiresOnDeviceRecognition = speechRecognizer.supportsOnDeviceRecognition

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
    // Keep the UI's speaking state truthful after completion or cancellation.
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        isSpeaking = false
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        isSpeaking = false
    }

}
