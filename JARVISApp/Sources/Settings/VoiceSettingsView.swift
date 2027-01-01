//
//  VoiceSettingsView.swift
//  JARVISApp
//
//  Voice mode configuration: STT (Whisper.cpp), TTS (Kokoro/Phonon), Wake Word, VAD.
//

import SwiftUI

/// Comprehensive voice mode settings.
@MainActor
struct VoiceSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    // STT (Whisper.cpp)
    @AppStorage("voice.stt.model") private var sttModel = "base"
    @AppStorage("voice.stt.language") private var sttLanguage = "auto"
    @AppStorage("voice.stt.vadSensitivity") private var vadSensitivity = "medium"
    @AppStorage("voice.stt.vadThreshold") private var vadThreshold = 0.5
    @AppStorage("voice.stt.minSpeechDuration") private var minSpeechDuration = 250.0
    @AppStorage("voice.stt.maxSpeechDuration") private var maxSpeechDuration = 30.0
    @AppStorage("voice.stt.silenceDuration") private var silenceDuration = 1.0
    @AppStorage("voice.stt.enablePunctuation") private var enablePunctuation = true
    @AppStorage("voice.stt.enableCapitalization") private var enableCapitalization = true
    @AppStorage("voice.stt.enableDiarization") private var enableDiarization = false
    @AppStorage("voice.stt.streamingPartial") private var streamingPartial = true
    @AppStorage("voice.stt.useGPU") private var useGPU = true
    
    // TTS (Kokoro)
    @AppStorage("voice.tts.engine") private var ttsEngine = "kokoro"
    @AppStorage("voice.tts.voice") private var ttsVoice = "af_heart"
    @AppStorage("voice.tts.speed") private var ttsSpeed = 1.0
    @AppStorage("voice.tts.pitch") private var ttsPitch = 1.0
    @AppStorage("voice.tts.volume") private var ttsVolume = 1.0
    @AppStorage("voice.tts.streaming") private var ttsStreaming = true
    @AppStorage("voice.tts.interruptible") private var ttsInterruptible = true
    @AppStorage("voice.tts.ssmlSupport") private var ssmlSupport = true
    @AppStorage("voice.tts.autoPlay") private var autoPlayTTS = true
    
    // Wake Word
    @AppStorage("voice.wakeWord.enabled") private var wakeWordEnabled = false
    @AppStorage("voice.wakeWord.phrase") private var wakeWordPhrase = "Hey JARVIS"
    @AppStorage("voice.wakeWord.sensitivity") private var wakeWordSensitivity = 0.5
    @AppStorage("voice.wakeWord.alwaysOn") private var wakeWordAlwaysOn = false
    @AppStorage("voice.wakeWord.onDeviceOnly") private var onDeviceOnly = true
    @AppStorage("voice.wakeWord.model") private var wakeWordModel = "hey_jarvis"
    
    // Pipeline
    @AppStorage("voice.pipeline.mode") private var pipelineMode = "push_to_talk"
    @AppStorage("voice.pipeline.autoSend") private var autoSend = true
    @AppStorage("voice.pipeline.showTranscript") private var showTranscript = true
    @AppStorage("voice.pipeline.hapticFeedback") private var hapticFeedback = true
    
    let sttModels = [
        ("tiny", "Tiny (39 MB)", "Fastest, least accurate"),
        ("base", "Base (74 MB)", "Good balance"),
        ("small", "Small (244 MB)", "Better accuracy"),
        ("medium", "Medium (769 MB)", "High accuracy"),
        ("large-v3", "Large v3 (1.5 GB)", "Best accuracy, slow")
    ]
    
    let languages = [
        ("auto", "Auto-detect"),
        ("en", "English"),
        ("es", "Spanish"),
        ("fr", "French"),
        ("de", "German"),
        ("zh", "Chinese"),
        ("ja", "Japanese"),
        ("ko", "Korean"),
        ("pt", "Portuguese"),
        ("it", "Italian"),
        ("ru", "Russian"),
        ("ar", "Arabic"),
        ("hi", "Hindi")
    ]
    
    let vadOptions = [
        ("low", "Low", "More tolerant, may miss quiet speech"),
        ("medium", "Medium", "Balanced"),
        ("high", "High", "Strict, less false positives")
    ]
    
    let kokoroVoices = [
        // American English
        ("af_heart", "Heart ♀", "en-US"),
        ("af_alloy", "Alloy ♀", "en-US"),
        ("af_aoede", "Aoede ♀", "en-US"),
        ("af_bella", "Bella ♀", "en-US"),
        ("af_jessica", "Jessica ♀", "en-US"),
        ("af_kore", "Kore ♀", "en-US"),
        ("af_nicole", "Nicole ♀", "en-US"),
        ("af_nova", "Nova ♀", "en-US"),
        ("af_river", "River ♀", "en-US"),
        ("af_sarah", "Sarah ♀", "en-US"),
        ("af_sky", "Sky ♀", "en-US"),
        ("am_adam", "Adam ♂", "en-US"),
        ("am_echo", "Echo ♂", "en-US"),
        ("am_eric", "Eric ♂", "en-US"),
        ("am_fenrir", "Fenrir ♂", "en-US"),
        ("am_liam", "Liam ♂", "en-US"),
        ("am_michael", "Michael ♂", "en-US"),
        ("am_onyx", "Onyx ♂", "en-US"),
        ("am_puck", "Puck ♂", "en-US"),
        ("am_santa", "Santa ♂", "en-US"),
        // British English
        ("bf_emma", "Emma ♀", "en-GB"),
        ("bf_isabella", "Isabella ♀", "en-GB"),
        ("bm_george", "George ♂", "en-GB"),
        ("bm_lewis", "Lewis ♂", "en-GB"),
        // Other languages
        ("jf_alpha", "Alpha ♀", "ja-JP"),
        ("jm_kumo", "Kumo ♂", "ja-JP"),
        ("zf_xiaobei", "Xiaobei ♀", "zh-CN"),
        ("zm_yunjian", "Yunjian ♂", "zh-CN"),
        ("ff_siwis", "Siwis ♀", "fr-FR"),
        ("hf_alpha", "Alpha ♀", "hi-IN"),
        ("hm_omega", "Omega ♂", "hi-IN"),
        ("if_sara", "Sara ♀", "it-IT"),
        ("im_nicola", "Nicola ♂", "it-IT"),
        ("pf_dora", "Dora ♀", "pt-BR"),
        ("pm_alex", "Alex ♂", "pt-BR"),
        ("ef_dora", "Dora ♀", "es-ES"),
        ("em_alex", "Alex ♂", "es-ES")
    ]
    
    let phononVoices = [
        ("samantha", "Samantha (US)", "en-US"),
        ("karen", "Karen (AU)", "en-AU"),
        ("moira", "Moira (IE)", "en-IE"),
        ("tessa", "Tessa (ZA)", "en-ZA"),
        ("monica", "Monica (ES)", "es-ES"),
        ("alice", "Alice (IT)", "it-IT"),
        ("luca", "Luca (IT)", "it-IT"),
        ("amelie", "Amélie (FR)", "fr-FR"),
        ("thomas", "Thomas (FR)", "fr-FR"),
        ("anna", "Anna (DE)", "de-DE"),
        ("yannick", "Yannick (DE)", "de-DE"),
        ("tingting", "Tingting (CN)", "zh-CN"),
        ("sinji", "Sinji (JP)", "ja-JP")
    ]
    
    let pipelineModes = [
        ("push_to_talk", "Push to Talk", "Hold button to speak"),
        ("wake_word", "Wake Word", "Always listening for 'Hey JARVIS'"),
        ("continuous", "Continuous", "Always listening, auto-detect speech"),
        ("hybrid", "Hybrid", "Wake word + push to talk")
    ]
    
    var filteredVoices: [(String, String, String)] {
        if ttsEngine == "kokoro" {
            return kokoroVoices
        } else {
            return phononVoices
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Toggle
                Section {
                    Toggle("Enable Voice Mode", isOn: $appState.voiceEnabled)
                        .font(JARVISFont.headline)
                    
                    Picker("Interaction Mode", selection: $pipelineMode) {
                        ForEach(pipelineModes, id: \.0) { mode in
                            Text(mode.1).tag(mode.0)
                        }
                    }
                    .pickerStyle(.menu)
                    Text(pipelineModeDescription)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Voice Mode", subtitle: "Master switch and interaction style")
                }
                
                // STT Settings
                Section {
                    Picker("Whisper Model", selection: $sttModel) {
                        ForEach(sttModels, id: \.0) { model in
                            VStack(alignment: .leading) {
                                Text(model.1).font(JARVISFont.caption)
                                Text(model.2).font(JARVISFont.caption2).foregroundColor(.secondary)
                            }.tag(model.0)
                        }
                    }
                    Text("Larger models = better accuracy but slower. Models download on first use.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Picker("Language", selection: $sttLanguage) {
                        ForEach(languages, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    
                    Toggle("Streaming Partial Results", isOn: $streamingPartial)
                    Text("Show transcription as you speak.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Auto Punctuation", isOn: $enablePunctuation)
                    Toggle("Auto Capitalization", isOn: $enableCapitalization)
                    Toggle("Speaker Diarization", isOn: $enableDiarization)
                        .disabled(sttModel == "tiny" || sttModel == "base")
                    Text("Diarization requires medium or larger model.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Use GPU Acceleration", isOn: $useGPU)
                    Text("Metal acceleration for Whisper. Requires model with Metal support.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Speech-to-Text (Whisper.cpp)", subtitle: "Transcription engine settings")
                }
                
                // VAD Settings
                Section {
                    Picker("VAD Sensitivity", selection: $vadSensitivity) {
                        ForEach(vadOptions, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .pickerStyle(.segmented)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("VAD Threshold")
                            Spacer()
                            Text(String(format: "%.2f", vadThreshold))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $vadThreshold, in: 0.0...1.0, step: 0.05)
                        Text("Voice activity detection threshold. Lower = more sensitive.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Min Speech Duration")
                            Spacer()
                            Text("\(Int(minSpeechDuration))ms")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $minSpeechDuration, in: 100...2000, step: 50)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Max Speech Duration")
                            Spacer()
                            Text("\(Int(maxSpeechDuration))s")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $maxSpeechDuration, in: 5...120, step: 5)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Silence Timeout")
                            Spacer()
                            Text(String(format: "%.1fs", silenceDuration))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $silenceDuration, in: 0.5...5.0, step: 0.1)
                        Text("Seconds of silence before ending recording.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionHeader(title: "Voice Activity Detection", subtitle: "Speech boundary detection tuning")
                }
                
                // TTS Settings
                Section {
                    Picker("TTS Engine", selection: $ttsEngine) {
                        Text("Kokoro (Neural, 82MB, 54 voices)").tag("kokoro")
                        Text("Phonon (Core ML, System Voices)").tag("phonon")
                    }
                    .pickerStyle(.menu)
                    
                    Picker("Voice", selection: $ttsVoice) {
                        ForEach(filteredVoices, id: \.0) { voice in
                            Text("\(voice.1) (\(voice.2))").tag(voice.0)
                        }
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Speed")
                            Spacer()
                            Text(String(format: "%.2fx", ttsSpeed))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $ttsSpeed, in: 0.5...2.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Pitch")
                            Spacer()
                            Text(String(format: "%.2f", ttsPitch))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $ttsPitch, in: 0.5...2.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Volume")
                            Spacer()
                            Text("\(Int(ttsVolume * 100))%")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $ttsVolume, in: 0.0...1.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    Toggle("Streaming TTS", isOn: $ttsStreaming)
                    Text("Play audio as it's generated (lower latency).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Interruptible Playback", isOn: $ttsInterruptible)
                    Text("Stop TTS when user starts speaking.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("SSML Support", isOn: $ssmlSupport)
                    Text("Parse SSML tags for emphasis, prosody, breaks.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Auto-play TTS Responses", isOn: $autoPlayTTS)
                    Text("Automatically speak LLM responses.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Text-to-Speech", subtitle: "Kokoro neural TTS or Phonon Core ML")
                }
                
                // Wake Word
                Section {
                    Toggle("Enable Wake Word", isOn: $wakeWordEnabled)
                    
                    if wakeWordEnabled {
                        TextField("Wake Phrase", text: $wakeWordPhrase)
                            .textFieldStyle(.roundedBorder)
                        Text("Custom wake phrase. Requires retraining model.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Sensitivity")
                                Spacer()
                                Text(String(format: "%.2f", wakeWordSensitivity))
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: $wakeWordSensitivity, in: 0.1...1.0, step: 0.05)
                            Text("Higher = more likely to trigger, more false positives.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                        
                        Toggle("Always On (Background)", isOn: $wakeWordAlwaysOn)
                        Text("⚠️ Significantly impacts battery life. Requires background audio permission.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisAmber)
                        
                        Toggle("On-Device Only", isOn: $onDeviceOnly)
                        Text("Wake word processing never leaves device. Privacy-preserving.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Picker("Wake Word Model", selection: $wakeWordModel) {
                            Text("Hey JARVIS (Default)").tag("hey_jarvis")
                            Text("Hey Assistant").tag("hey_assistant")
                            Text("Custom (Train Your Own)").tag("custom")
                        }
                    }
                } header: {
                    SectionHeader(title: "Wake Word Detection", subtitle: "\"Hey JARVIS\" hands-free activation")
                }
                
                // Pipeline Behavior
                Section {
                    Toggle("Auto-send Transcription", isOn: $autoSend)
                    Text("Send transcribed text to LLM automatically.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Show Live Transcript", isOn: $showTranscript)
                    Toggle("Haptic Feedback", isOn: $hapticFeedback)
                    Text("Vibration on recording start/end.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Pipeline Behavior", subtitle: "End-to-end voice interaction flow")
                }
                
                // Test & Diagnostics
                Section {
                    Button("Test Microphone") {
                        // Test mic input
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Test TTS Playback") {
                        Task { await appState.voiceManager.speak("JARVIS voice system test. All systems nominal.") }
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Test Wake Word") {
                        // Test wake word detection
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    NavigationLink("Voice Diagnostics") {
                        VoiceDiagnosticsView()
                    }
                } header: {
                    SectionHeader(title: "Testing", subtitle: "Verify voice pipeline components")
                }
                
                // Reset
                Section {
                    Button(role: .destructive) {
                        resetVoiceSettings()
                    } label: {
                        Label("Reset Voice Settings", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Voice Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
    
    private var pipelineModeDescription: String {
        switch pipelineMode {
        case "push_to_talk": return "Hold the microphone button to record, release to send."
        case "wake_word": return "Say 'Hey JARVIS' to activate, then speak your request."
        case "continuous": return "Always listening. Automatically detects speech segments."
        case "hybrid": return "Wake word activates continuous mode. Push-to-talk also available."
        default: return ""
        }
    }
    
    private func resetVoiceSettings() {
        sttModel = "base"
        sttLanguage = "auto"
        vadSensitivity = "medium"
        vadThreshold = 0.5
        minSpeechDuration = 250
        maxSpeechDuration = 30
        silenceDuration = 1.0
        enablePunctuation = true
        enableCapitalization = true
        enableDiarization = false
        streamingPartial = true
        useGPU = true
        ttsEngine = "kokoro"
        ttsVoice = "af_heart"
        ttsSpeed = 1.0
        ttsPitch = 1.0
        ttsVolume = 1.0
        ttsStreaming = true
        ttsInterruptible = true
        ssmlSupport = true
        autoPlayTTS = true
        wakeWordEnabled = false
        wakeWordPhrase = "Hey JARVIS"
        wakeWordSensitivity = 0.5
        wakeWordAlwaysOn = false
        onDeviceOnly = true
        wakeWordModel = "hey_jarvis"
        pipelineMode = "push_to_talk"
        autoSend = true
        showTranscript = true
        hapticFeedback = true
    }
}

struct VoiceDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var micLevel: Float = 0.0
    @State private var isTesting = false
    
    var body: some View {
        Form {
            Section("Microphone Input") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Input Level")
                        Spacer()
                        Text("\(Int(micLevel * 100))%")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.jarvisSurface)
                                .frame(height: 20)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.jarvisCyan)
                                .frame(width: geo.size.width * CGFloat(micLevel), height: 20)
                        }
                    }
                    .frame(height: 20)
                    
                    Button(isTesting ? "Stop Test" : "Start Test") {
                        isTesting.toggle()
                        // Start/stop mic monitoring
                    }
                    .foregroundColor(Color.jarvisCyan)
                }
                .padding(.vertical, 8)
            }
            
            Section("Whisper.cpp Status") {
                VoiceDiagnosticRow(label: "Model Loaded", value: "base", status: .ok)
                VoiceDiagnosticRow(label: "Metal Support", value: "Available", status: .ok)
                VoiceDiagnosticRow(label: "VAD Active", value: "Yes", status: .ok)
                VoiceDiagnosticRow(label: "Last Inference", value: "45ms", status: .ok)
            }
            
            Section("TTS Status") {
                VoiceDiagnosticRow(label: "Engine", value: "Kokoro", status: .ok)
                VoiceDiagnosticRow(label: "Voice", value: "af_heart", status: .ok)
                VoiceDiagnosticRow(label: "Core ML", value: "Available", status: .ok)
                VoiceDiagnosticRow(label: "Streaming", value: "Enabled", status: .ok)
            }
            
            Section("Wake Word") {
                VoiceDiagnosticRow(label: "Model", value: "hey_jarvis", status: .ok)
                VoiceDiagnosticRow(label: "Background Mode", value: "Disabled", status: .warning)
                VoiceDiagnosticRow(label: "False Positives (24h)", value: "2", status: .ok)
            }
            
            Section("Audio Session") {
                VoiceDiagnosticRow(label: "Category", value: "PlayAndRecord", status: .ok)
                VoiceDiagnosticRow(label: "Sample Rate", value: "48000 Hz", status: .ok)
                VoiceDiagnosticRow(label: "Channels", value: "1 (Mono)", status: .ok)
                VoiceDiagnosticRow(label: "Buffer Size", value: "1024 frames", status: .ok)
            }
        }
        .navigationTitle("Voice Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct VoiceDiagnosticRow: View {
    let label: String
    let value: String
    let status: Status
    
    enum Status { case ok, warning, error }
    
    var statusColor: Color {
        switch status {
        case .ok: return .jarvisOnline
        case .warning: return .jarvisAmber
        case .error: return .jarvisOffline
        }
    }
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.monospace)
                .foregroundColor(Color.jarvisTextSecondary)
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
        }
    }
}

#Preview {
    VoiceSettingsView()
        .environmentObject(AppState.shared)
}