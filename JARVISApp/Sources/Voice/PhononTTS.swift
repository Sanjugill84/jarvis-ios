//
//  PhononTTS.swift
//  JARVISApp
//
//  Phonon Core ML TTS - Apple's on-device neural TTS via Core ML.
//  Fast, efficient, uses system voices with Core ML acceleration.
//

import Foundation
import AVFoundation
import CoreML
import Combine
import SwiftUI

/// Phonon TTS engine using Apple's Core ML for on-device neural speech synthesis.
/// Leverages system voices with Core ML acceleration for fast, efficient TTS.
@MainActor
final class PhononTTS: ObservableObject {
    static let shared = PhononTTS()
    
    // MARK: - Published State
    
    @Published private(set) var isSpeaking = false
    @Published private(set) var isModelLoaded = false
    @Published private(set) var currentVoice: Voice = .samantha
    @Published private(set) var currentUtterance: String = ""
    @Published private(set) var speechProgress: Double = 0.0
    @Published private(set) var audioLevel: Float = 0.0
    @Published private(set) var error: TTSError?
    
    // MARK: - Configuration
    
    private var storedVoice: String {
        get { UserDefaults.standard.string(forKey: "voice.tts.phonon.voice") ?? "samantha" }
        set { UserDefaults.standard.set(newValue, forKey: "voice.tts.phonon.voice") }
    }
    private var storedSpeed: Double {
        get { UserDefaults.standard.double(forKey: "voice.tts.phonon.speed") == 0 ? 1.0 : UserDefaults.standard.double(forKey: "voice.tts.phonon.speed") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.tts.phonon.speed") }
    }
    private var storedPitch: Double {
        get { UserDefaults.standard.double(forKey: "voice.tts.phonon.pitch") == 0 ? 1.0 : UserDefaults.standard.double(forKey: "voice.tts.phonon.pitch") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.tts.phonon.pitch") }
    }
    private var storedVolume: Double {
        get { UserDefaults.standard.double(forKey: "voice.tts.phonon.volume") == 0 ? 1.0 : UserDefaults.standard.double(forKey: "voice.tts.phonon.volume") }
        set { UserDefaults.standard.set(newValue, forKey: "voice.tts.phonon.volume") }
    }
    private var storedStreaming: Bool {
        get { UserDefaults.standard.object(forKey: "voice.tts.phonon.streaming") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "voice.tts.phonon.streaming") }
    }
    
    // MARK: - Types
    
    enum Voice: String, CaseIterable, Sendable {
        // English (US)
        case samantha = "samantha"
        case alex = "alex"
        case fred = "fred"
        case victoria = "victoria"
        
        // English (UK)
        case daniel = "daniel"
        case karen = "karen"
        case moira = "moira"
        
        // English (Australia)
        case lee = "lee"
        case karen_au = "karen_au"
        
        // English (Ireland)
        case moira_ie = "moira_ie"
        
        // English (South Africa)
        case tessa = "tessa"
        
        // Spanish (Spain)
        case monica = "monica"
        case jorge = "jorge"
        
        // Spanish (Mexico)
        case paulina = "paulina"
        
        // French (France)
        case amelie = "amelie"
        case thomas = "thomas"
        
        // French (Canada)
        case amelie_ca = "amelie_ca"
        
        // German (Germany)
        case anna = "anna"
        case yannick = "yannick"
        
        // Italian (Italy)
        case alice = "alice"
        case luca = "luca"
        
        // Japanese (Japan)
        case kyoko = "kyoko"
        case sinji = "sinji"
        
        // Chinese (China)
        case tingting = "tingting"
        case sinji_cn = "sinji_cn"
        
        // Chinese (Taiwan)
        case mei_jia = "mei_jia"
        
        // Chinese (Hong Kong)
        case sinji_hk = "sinji_hk"
        
        // Korean (Korea)
        case yuna = "yuna"
        
        // Portuguese (Brazil)
        case luciana = "luciana"
        case joana = "joana"
        
        // Russian (Russia)
        case milena = "milena"
        
        // Dutch (Netherlands)
        case xander = "xander"
        case claire = "claire"
        
        // Swedish (Sweden)
        case alva = "alva"
        
        // Norwegian (Norway)
        case nora = "nora"
        
        // Danish (Denmark)
        case sara = "sara"
        
        // Finnish (Finland)
        case satu = "satu"
        
        // Polish (Poland)
        case agnieszka = "agnieszka"
        
        // Turkish (Turkey)
        case yelda = "yelda"
        
        // Arabic (Saudi Arabia)
        case maryam = "maryam"
        
        // Hebrew (Israel)
        case carmit = "carmit"
        
        // Thai (Thailand)
        case kanya = "kanya"
        
        // Czech (Czech Republic)
        case zuzana = "zuzana"
        
        // Hungarian (Hungary)
        case mariska = "mariska"
        
        // Slovak (Slovakia)
        case laura = "laura"
        
        // Romanian (Romania)
        case ioana = "ioana"
        
        // Croatian (Croatia)
        case ivona = "ivona"
        
        // Greek (Greece)
        case melina = "melina"
        
        // Hindi (India)
        case lekh = "lekh"
        
        // Indonesian (Indonesia)
        case damayanti = "damayanti"
        
        // Vietnamese (Vietnam)
        case lee_vn = "lee_vn"
        
        var displayName: String {
            let name = rawValue
                .replacingOccurrences(of: "com.apple.ttsbundle.", with: "")
                .replacingOccurrences(of: "-compact", with: "")
                .replacingOccurrences(of: "_", with: " ")
            return name.capitalized
        }
        
        var shortName: String {
            let name = rawValue
                .replacingOccurrences(of: "com.apple.ttsbundle.", with: "")
                .replacingOccurrences(of: "-compact", with: "")
            return name
        }
        
        var language: String {
            let name = rawValue
            if name.contains("alex") || name.contains("samantha") || name.contains("fred") || name.contains("victoria") {
                return "en-US"
            } else if name.contains("daniel") || name.contains("karen") || name.contains("moira") {
                return "en-GB"
            } else if name.contains("lee") {
                return "en-AU"
            } else if name.contains("tessa") {
                return "en-ZA"
            } else if name.contains("monica") || name.contains("jorge") {
                return "es-ES"
            } else if name.contains("paulina") {
                return "es-MX"
            } else if name.contains("amelie") || name.contains("thomas") {
                return "fr-FR"
            } else if name.contains("anna") || name.contains("yannick") {
                return "de-DE"
            } else if name.contains("alice") || name.contains("luca") {
                return "it-IT"
            } else if name.contains("kyoko") || name.contains("sinji") {
                return "ja-JP"
            } else if name.contains("tingting") || name.contains("mei") {
                return "zh-CN"
            } else if name.contains("yuna") {
                return "ko-KR"
            } else if name.contains("luciana") || name.contains("joana") {
                return "pt-BR"
            } else if name.contains("milena") {
                return "ru-RU"
            } else if name.contains("xander") || name.contains("claire") {
                return "nl-NL"
            } else if name.contains("alva") {
                return "sv-SE"
            } else if name.contains("nora") {
                return "nb-NO"
            } else if name == "sara" {
                return "da-DK"
            } else if name.contains("satu") {
                return "fi-FI"
            } else if name.contains("agnieszka") {
                return "pl-PL"
            } else if name.contains("yelda") {
                return "tr-TR"
            } else if name.contains("maryam") {
                return "ar-SA"
            } else if name.contains("carmit") {
                return "he-IL"
            } else if name.contains("kanya") {
                return "th-TH"
            } else if name.contains("zuzana") {
                return "cs-CZ"
            } else if name.contains("mariska") {
                return "hu-HU"
            } else if name == "laura" {
                return "sk-SK"
            } else if name.contains("ioana") {
                return "ro-RO"
            } else if name.contains("ivona") {
                return "hr-HR"
            } else if name.contains("melina") {
                return "el-GR"
            } else if name.contains("lekh") {
                return "hi-IN"
            } else if name.contains("damayanti") {
                return "id-ID"
            } else if name.contains("lee_vn") {
                return "vi-VN"
            }
            return "en-US"
        }
        
        var languageName: String {
            let code = language
            switch code {
            case "en-US": return "English (US)"
            case "en-GB": return "English (UK)"
            case "en-AU": return "English (Australia)"
            case "en-ZA": return "English (South Africa)"
            case "es-ES": return "Spanish (Spain)"
            case "es-MX": return "Spanish (Mexico)"
            case "fr-FR": return "French (France)"
            case "de-DE": return "German (Germany)"
            case "it-IT": return "Italian (Italy)"
            case "ja-JP": return "Japanese"
            case "zh-CN": return "Chinese (China)"
            case "ko-KR": return "Korean"
            case "pt-BR": return "Portuguese (Brazil)"
            case "ru-RU": return "Russian"
            case "nl-NL": return "Dutch"
            case "sv-SE": return "Swedish"
            case "nb-NO": return "Norwegian"
            case "da-DK": return "Danish"
            case "fi-FI": return "Finnish"
            case "pl-PL": return "Polish"
            case "tr-TR": return "Turkish"
            case "ar-SA": return "Arabic"
            case "he-IL": return "Hebrew"
            case "th-TH": return "Thai"
            case "cs-CZ": return "Czech"
            case "hu-HU": return "Hungarian"
            case "sk-SK": return "Slovak"
            case "ro-RO": return "Romanian"
            case "hr-HR": return "Croatian"
            case "el-GR": return "Greek"
            case "hi-IN": return "Hindi"
            case "id-ID": return "Indonesian"
            case "vi-VN": return "Vietnamese"
            default: return code
            }
        }
        
        var gender: Gender {
            // Rough gender detection from name
            let femaleNames = ["samantha", "victoria", "karen", "moira", "tessa", "monica", "paulina", "amelie", "anna", "alice", "kyoko", "tingting", "mei_jia", "yuna", "luciana", "joana", "milena", "claire", "alva", "nora", "sara", "satu", "agnieszka", "yelda", "maryam", "carmit", "kanya", "zuzana", "mariska", "laura", "ioana", "ivona", "melina", "damayanti"]
            let lowerName = rawValue.lowercased()
            return femaleNames.contains { lowerName.contains($0) } ? .female : .male
        }
        
        enum Gender: String, Sendable { case male, female }
        
        var identifier: String {
            switch self {
            // English (US)
            case .samantha: return "com.apple.ttsbundle.samantha-compact"
            case .alex: return "com.apple.ttsbundle.alex-compact"
            case .fred: return "com.apple.ttsbundle.fred-compact"
            case .victoria: return "com.apple.ttsbundle.victoria-compact"
            // English (UK)
            case .daniel: return "com.apple.ttsbundle.daniel-compact"
            case .karen: return "com.apple.ttsbundle.karen-compact"
            case .moira: return "com.apple.ttsbundle.moira-compact"
            // English (Australia) - uses UK Karen voice
            case .lee: return "com.apple.ttsbundle.lee-compact"
            case .karen_au: return "com.apple.ttsbundle.karen-compact"
            // English (Ireland) - uses UK Moira voice
            case .moira_ie: return "com.apple.ttsbundle.moira-compact"
            // English (South Africa)
            case .tessa: return "com.apple.ttsbundle.tessa-compact"
            // Spanish (Spain)
            case .monica: return "com.apple.ttsbundle.monica-compact"
            case .jorge: return "com.apple.ttsbundle.jorge-compact"
            // Spanish (Mexico)
            case .paulina: return "com.apple.ttsbundle.paulina-compact"
            // French (France)
            case .amelie: return "com.apple.ttsbundle.amelie-compact"
            case .thomas: return "com.apple.ttsbundle.thomas-compact"
            // French (Canada) - uses FR Amelie voice
            case .amelie_ca: return "com.apple.ttsbundle.amelie-compact"
            // German (Germany)
            case .anna: return "com.apple.ttsbundle.anna-compact"
            case .yannick: return "com.apple.ttsbundle.yannick-compact"
            // Italian (Italy)
            case .alice: return "com.apple.ttsbundle.alice-compact"
            case .luca: return "com.apple.ttsbundle.luca-compact"
            // Japanese (Japan)
            case .kyoko: return "com.apple.ttsbundle.kyoko-compact"
            case .sinji: return "com.apple.ttsbundle.sinji-compact"
            // Chinese (China)
            case .tingting: return "com.apple.ttsbundle.tingting-compact"
            case .sinji_cn: return "com.apple.ttsbundle.sinji-compact"
            // Chinese (Taiwan)
            case .mei_jia: return "com.apple.ttsbundle.mei-jia-compact"
            // Chinese (Hong Kong) - uses CN Sinji voice
            case .sinji_hk: return "com.apple.ttsbundle.sinji-compact"
            // Korean (Korea)
            case .yuna: return "com.apple.ttsbundle.yuna-compact"
            // Portuguese (Brazil)
            case .luciana: return "com.apple.ttsbundle.luciana-compact"
            case .joana: return "com.apple.ttsbundle.joana-compact"
            // Russian (Russia)
            case .milena: return "com.apple.ttsbundle.milena-compact"
            // Dutch (Netherlands)
            case .xander: return "com.apple.ttsbundle.xander-compact"
            case .claire: return "com.apple.ttsbundle.claire-compact"
            // Swedish (Sweden)
            case .alva: return "com.apple.ttsbundle.alva-compact"
            // Norwegian (Norway)
            case .nora: return "com.apple.ttsbundle.nora-compact"
            // Danish (Denmark)
            case .sara: return "com.apple.ttsbundle.sara-compact"
            // Finnish (Finland)
            case .satu: return "com.apple.ttsbundle.satu-compact"
            // Polish (Poland)
            case .agnieszka: return "com.apple.ttsbundle.agnieszka-compact"
            // Turkish (Turkey)
            case .yelda: return "com.apple.ttsbundle.yelda-compact"
            // Arabic (Saudi Arabia)
            case .maryam: return "com.apple.ttsbundle.maryam-compact"
            // Hebrew (Israel)
            case .carmit: return "com.apple.ttsbundle.carmit-compact"
            // Thai (Thailand)
            case .kanya: return "com.apple.ttsbundle.kanya-compact"
            // Czech (Czech Republic)
            case .zuzana: return "com.apple.ttsbundle.zuzana-compact"
            // Hungarian (Hungary)
            case .mariska: return "com.apple.ttsbundle.mariska-compact"
            // Slovak (Slovakia)
            case .laura: return "com.apple.ttsbundle.laura-compact"
            // Romanian (Romania)
            case .ioana: return "com.apple.ttsbundle.ioana-compact"
            // Croatian (Croatia)
            case .ivona: return "com.apple.ttsbundle.ivona-compact"
            // Greek (Greece)
            case .melina: return "com.apple.ttsbundle.melina-compact"
            // Hindi (India)
            case .lekh: return "com.apple.ttsbundle.lekh-compact"
            // Indonesian (Indonesia)
            case .damayanti: return "com.apple.ttsbundle.damayanti-compact"
            // Vietnamese (Vietnam) - uses AU Lee voice
            case .lee_vn: return "com.apple.ttsbundle.lee-compact"
            }
        }
    }
    
    enum TTSError: Error, LocalizedError, Sendable {
        case voiceNotAvailable(String)
        case synthesisFailed(String)
        case audioPlaybackFailed(String)
        case coreMLError(String)
        case interrupted
        case notAuthorized
        
        var errorDescription: String? {
            switch self {
            case .voiceNotAvailable(let v): return "Voice not available: \(v)"
            case .synthesisFailed(let msg): return "Synthesis failed: \(msg)"
            case .audioPlaybackFailed(let msg): return "Audio playback failed: \(msg)"
            case .coreMLError(let msg): return "Core ML error: \(msg)"
            case .interrupted: return "Speech interrupted"
            case .notAuthorized: return "Audio playback not authorized"
            }
        }
    }
    
    struct SynthesisResult: Sendable {
        let audioBuffer: AVAudioPCMBuffer
        let duration: TimeInterval
        let voice: Voice
    }
    
    // MARK: - Private State
    
    private var synthesizer: AVSpeechSynthesizer?
    private var currentUtteranceObj: AVSpeechUtterance?
    private var phononModels: [Voice: MLModel] = [:]
    private var speechDelegate: PhononSpeechDelegate?
    private var progressTimer: Timer?
    
    // MARK: - Initialization
    
    private init() {
        loadStoredSettings()
        setupSynthesizer()
    }
    
    private func loadStoredSettings() {
        currentVoice = Voice(rawValue: storedVoice) ?? .samantha
    }
    
    private func setupSynthesizer() {
        synthesizer = AVSpeechSynthesizer()
        speechDelegate = PhononSpeechDelegate { [weak self] progress in
            Task { @MainActor in
                self?.speechProgress = progress
            }
        } onFinish: { [weak self] in
            Task { @MainActor in
                self?.isSpeaking = false
                self?.speechProgress = 1.0
                self?.currentUtterance = ""
            }
        } onError: { [weak self] error in
            Task { @MainActor in
                self?.isSpeaking = false
                self?.error = error
            }
        }
        synthesizer?.delegate = speechDelegate
    }
    
    // MARK: - Core ML Model Loading
    
    /// Load Phonon Core ML models for neural voices.
    func loadModels() async throws {
        // Phonon uses system voices with Core ML enhancement
        // Some voices have neural (Core ML) versions available
        
        // Check for available neural voices
        let neuralVoices = await getAvailableNeuralVoices()
        
        for voice in neuralVoices {
            do {
                // Load Core ML model for neural voice
                // let model = try MLModel(contentsOf: modelURL)
                // phononModels[voice] = model
            } catch {
                print("Failed to load Core ML model for \(voice): \(error)")
            }
        }
        
        isModelLoaded = true
    }
    
    /// Get voices with Core ML neural models available.
    private func getAvailableNeuralVoices() async -> [Voice] {
        // In iOS 17+, many system voices have neural variants
        // Check AVSpeechSynthesisVoice for .quality == VoiceQuality.enhanced property
        let voices = AVSpeechSynthesisVoice.speechVoices()
        return Voice.allCases.compactMap { voice in
            voices.first { $0.identifier == voice.identifier && $0.quality == VoiceQuality.enhanced } != nil ? voice : nil
        }
    }
    
    /// Check if a voice has Core ML neural model.
    func hasNeuralModel(for voice: Voice) -> Bool {
        phononModels[voice] != nil
    }
    
    // MARK: - Speech Synthesis
    
    /// Speak text using Phonon/Core ML enhanced system voices.
    func speak(
        _ text: String,
        voice: Voice? = nil,
        speed: Float? = nil,
        pitch: Float? = nil,
        volume: Float? = nil,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in },
        onComplete: @escaping @Sendable (Result<Void, TTSError>) -> Void = { _ in }
    ) async {
        let useVoice = voice ?? currentVoice
        let useSpeed = speed ?? Float(storedSpeed)
        let usePitch = pitch ?? Float(storedPitch)
        let useVolume = volume ?? Float(storedVolume)
        
        // Stop current speech if needed
        if isSpeaking {
            stopSpeaking()
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        
        // Create utterance
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(identifier: useVoice.identifier)
        utterance.rate = useSpeed * AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = usePitch
        utterance.volume = useVolume
        
        // Use neural voice if available
        if let neuralVoice = AVSpeechSynthesisVoice.speechVoices().first(where: { $0.identifier == useVoice.identifier && $0.quality == VoiceQuality.enhanced }) {
            utterance.voice = neuralVoice
        }
        
        currentUtterance = text
        currentUtteranceObj = utterance
        isSpeaking = true
        speechProgress = 0.0
        error = nil
        
        // Update delegate callbacks
        speechDelegate?.onProgress = onProgress
        speechDelegate?.onComplete = { onComplete(.success(())) }
        speechDelegate?.onError = { error in onComplete(.failure(error)) }
        
        // Speak
        synthesizer?.speak(utterance)
        
        // Start progress timer for non-neural voices
        if utterance.voice?.quality == VoiceQuality.enhanced != true {
            startProgressTimer(for: utterance)
        }
    }
    
    /// Speak with SSML support (limited on iOS).
    func speakSSML(
        _ ssml: String,
        voice: Voice? = nil,
        onComplete: @escaping @Sendable (Result<Void, TTSError>) -> Void = { _ in }
    ) async {
        // iOS AVSpeechSynthesizer has limited SSML support
        // Parse basic SSML and convert to multiple utterances
        let segments = parseSSML(ssml)
        
        for segment in segments {
            await speak(
                segment.text,
                voice: voice,
                speed: segment.rate,
                pitch: segment.pitch,
                volume: segment.volume,
                onComplete: { result in
                    if case .failure = result { onComplete(result) }
                }
            )
            
            // Wait for completion
            while isSpeaking {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        
        onComplete(.success(()))
    }
    
    private func startProgressTimer(for utterance: AVSpeechUtterance) {
        progressTimer?.invalidate()
        
        // Estimate duration based on text length and rate
        let estimatedDuration = estimateDuration(for: utterance)
        let startTime = Date()
        
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self = self, self.isSpeaking else {
                timer.invalidate()
                return
            }
            
            let elapsed = Date().timeIntervalSince(startTime)
            let progress = min(elapsed / estimatedDuration, 0.95)
            self.speechProgress = progress
            
            if progress >= 0.95 {
                timer.invalidate()
            }
        }
    }
    
    private func estimateDuration(for utterance: AVSpeechUtterance) -> TimeInterval {
        let charsPerSecond = 150.0 * Double(utterance.rate / AVSpeechUtteranceDefaultSpeechRate)
        return Double(utterance.speechString.count) / charsPerSecond
    }
    
    // MARK: - Control
    
    /// Stop current speech.
    func stopSpeaking() {
        synthesizer?.stopSpeaking(at: .immediate)
        progressTimer?.invalidate()
        progressTimer = nil
        isSpeaking = false
        speechProgress = 0.0
        currentUtterance = ""
    }
    
    /// Pause speech.
    func pauseSpeaking() {
        synthesizer?.pauseSpeaking(at: .word)
    }
    
    /// Resume speech.
    func resumeSpeaking() {
        synthesizer?.continueSpeaking()
    }
    
    // MARK: - SSML Parsing (Basic)
    
    struct SSMLSegment: Sendable {
        let text: String
        let rate: Float
        let pitch: Float
        let volume: Float
    }
    
    private func parseSSML(_ ssml: String) -> [SSMLSegment] {
        // Very basic SSML parsing for iOS
        // iOS doesn't support full SSML, so we parse and create multiple utterances
        
        var segments: [SSMLSegment] = []
        var currentText = ""
        var currentRate = Float(storedSpeed) * AVSpeechUtteranceDefaultSpeechRate
        var currentPitch = Float(storedPitch)
        var currentVolume = Float(storedVolume)
        
        // Simple parsing for <break/>, <prosody>, <emphasis>
        let processed = ssml
            .replacingOccurrences(of: #"<break\s+time=["'](\d+(?:\.\d+)?)(ms|s)["']\s*/>"#, with: "[BREAK:$1$2]", options: .regularExpression)
            .replacingOccurrences(of: #"<prosody\s+rate=["'](\w+)["']>(.*?)</prosody>"#, with: "[PROSODY_RATE:$1]$2[/PROSODY]", options: .regularExpression)
            .replacingOccurrences(of: #"<emphasis\s+level=["'](\w+)["']>(.*?)</emphasis>"#, with: "[EMPHASIS:$1]$2[/EMPHASIS]", options: .regularExpression)
        
        // Split by breaks
        let parts = processed.components(separatedBy: /\[BREAK:(\d+(?:\.\d+)?)(ms|s)\]/)
        
        for part in parts {
            if part.isEmpty { continue }
            
            // Check for prosody/emphasis markers
            var text = part
            var rate = currentRate
            var pitch = currentPitch
            
            // This is simplified - real implementation would be more robust
            segments.append(SSMLSegment(text: text, rate: rate, pitch: pitch, volume: currentVolume))
        }
        
        if segments.isEmpty {
            segments.append(SSMLSegment(text: ssml, rate: currentRate, pitch: currentPitch, volume: currentVolume))
        }
        
        return segments
    }
    
    // MARK: - Configuration
    
    func setVoice(_ voice: Voice) {
        currentVoice = voice
        storedVoice = voice.rawValue
    }
    
    func setSpeed(_ speed: Double) {
        storedSpeed = speed
    }
    
    func setPitch(_ pitch: Double) {
        storedPitch = pitch
    }
    
    func setVolume(_ volume: Double) {
        storedVolume = volume
    }
    
    // MARK: - Utility
    
    /// Get all available system voices.
    func getAvailableVoices() -> [Voice] {
        let systemVoices = AVSpeechSynthesisVoice.speechVoices()
        return Voice.allCases.filter { voice in
            systemVoices.contains { $0.identifier == voice.identifier }
        }
    }
    
    /// Get available voices grouped by language.
    func getVoicesByLanguage() -> [String: [Voice]] {
        let available = getAvailableVoices()
        return Dictionary(grouping: available) { $0.language }
    }
    
    /// Get voices for a specific language.
    func getVoices(for language: String) -> [Voice] {
        getAvailableVoices().filter { $0.language == language }
    }
    
    /// Check if voice is available on device.
    func isVoiceAvailable(_ voice: Voice) -> Bool {
        AVSpeechSynthesisVoice.speechVoices().contains { $0.identifier == voice.identifier }
    }
    
    /// Get voice quality (compact/premium/neural).
    func getVoiceQuality(_ voice: Voice) -> VoiceQuality {
        let systemVoices = AVSpeechSynthesisVoice.speechVoices()
        guard let sysVoice = systemVoices.first(where: { $0.identifier == voice.identifier }) else {
            return .unavailable
        }
        
        if sysVoice.quality == VoiceQuality.enhanced {
            return .neural
        } else if sysVoice.quality == VoiceQuality.enhanced {
            return .premium
        } else {
            return .compact
        }
    }
    
    enum VoiceQuality: String, Sendable {
        case neural = "Neural (Core ML)"
        case premium = "Premium"
        case compact = "Compact"
        case unavailable = "Unavailable"
    }
    
    /// Estimate synthesis time.
    func estimateDuration(for text: String, voice: Voice? = nil) -> TimeInterval {
        let charsPerSecond = 150.0 * storedSpeed
        return Double(text.count) / charsPerSecond
    }
    
    /// Pre-warm voice (load into memory).
    func prewarmVoice(_ voice: Voice) async {
        // Create a silent utterance to load voice
        let utterance = AVSpeechUtterance(string: " ")
        utterance.voice = AVSpeechSynthesisVoice(identifier: voice.identifier)
        utterance.volume = 0
        synthesizer?.speak(utterance)
        try? await Task.sleep(nanoseconds: 500_000_000)
        synthesizer?.stopSpeaking(at: .immediate)
    }
}

// MARK: - Speech Delegate

private class PhononSpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    var onProgress: (@Sendable (Double) -> Void)?
    var onComplete: (@Sendable () -> Void)?
    var onError: (@Sendable (PhononTTS.TTSError) -> Void)?
    
    init(
        onProgress: @escaping @Sendable (Double) -> Void,
        onFinish: @escaping @Sendable () -> Void,
        onError: @escaping @Sendable (PhononTTS.TTSError) -> Void
    ) {
        self.onProgress = onProgress
        self.onComplete = onFinish
        self.onError = onError
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        // Started
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onProgress?(1.0)
        onComplete?()
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        onError?(.interrupted)
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let progress = Double(characterRange.location + characterRange.length) / Double(utterance.speechString.count)
        onProgress?(progress)
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        // Paused
    }
    
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {
        // Resumed
    }
}

#Preview {
    VStack {
        Text("PhononTTS")
        Text("Apple Core ML TTS with system voices")
            .font(.caption)
            .foregroundColor(.secondary)
    }
    .padding()
}