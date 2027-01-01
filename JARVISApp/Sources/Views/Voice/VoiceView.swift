import SwiftUI

/// Voice interaction view with real-time waveform, transcription, and TTS controls
struct VoiceView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var voiceManager: VoiceManager

    // Workaround for @EnvironmentObject dynamic member lookup
    private var voiceEnabledBinding: Binding<Bool> {
        Binding(get: { voiceManager.voiceEnabled }, set: { voiceManager.voiceEnabled = $0 })
    }
    private var isInitializedBinding: Binding<Bool> {
        Binding(get: { voiceManager.isInitialized }, set: { _ in })
    }
    private var isListeningBinding: Binding<Bool> {
        Binding(get: { voiceManager.isListening }, set: { _ in })
    }
    private var isSpeakingBinding: Binding<Bool> {
        Binding(get: { voiceManager.isSpeaking }, set: { _ in })
    }
    private var currentTranscriptionBinding: Binding<String> {
        Binding(get: { voiceManager.currentTranscription }, set: { voiceManager.currentTranscription = $0 })
    }
    private var selectedVoiceBinding: Binding<String> {
        Binding(get: { voiceManager.selectedVoice?.id ?? "" }, set: { newId in
            if let voice = voiceManager.availableVoices.first(where: { $0.id == newId }) {
                voiceManager.setVoice(voice)
            }
        })
    }
    @State private var showingVoiceSettings = false
    @State private var waveformAmplitudes: [CGFloat] = Array(repeating: 0.1, count: 50)
    @State private var animationTimer: Timer?
    @State private var showingTranscript = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Header
                    headerSection

                    // Waveform Visualization
                    waveformSection

                    // Transcription Display
                    transcriptionSection

                    // Voice Controls
                    controlsSection

                    // Voice Settings Quick Access
                    quickSettingsSection

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 24)
                .padding(.top, 10)
            }
            .background(Color.jarvisBackground.ignoresSafeArea())
            .navigationTitle("Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingVoiceSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundColor(Color.jarvisCyan)
                    }
                }
            }
            .sheet(isPresented: $showingVoiceSettings) {
                VoiceViewSettingsView()
                    .environmentObject(voiceManager)
            }
            .onAppear {
                startWaveformAnimation()
            }
            .onDisappear {
                stopWaveformAnimation()
            }
            .onChange(of: voiceManager.isListening) { _, isListening in
                if isListening {
                    startWaveformAnimation()
                } else {
                    stopWaveformAnimation()
                }
            }
        }
    }

    // MARK: - Header Section

    private var headerSection: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Voice Interface")
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("WhisperKit STT · Kokoro TTS · On-device")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                Spacer()
                // Status indicator
                HStack(spacing: 8) {
                    StatusBadge(
                        label: isInitializedBinding.wrappedValue ? "Ready" : "Initializing",
                        color: isInitializedBinding.wrappedValue ? .jarvisOnline : .jarvisAmber
                    )
                    if isListeningBinding.wrappedValue {
                        StatusBadge(label: "Listening", color: .jarvisOffline, pulsing: true)
                    } else if isSpeakingBinding.wrappedValue {
                        StatusBadge(label: "Speaking", color: .jarvisTeal)
                    }
                }
            }

            // Engine info
            HStack(spacing: 16) {
                EngineBadge(icon: "waveform", label: "STT", detail: "WhisperKit", color: .jarvisCyan)
                EngineBadge(icon: "speaker.wave.2", label: "TTS", detail: "Kokoro", color: .jarvisTeal)
                EngineBadge(icon: "dial", label: "Audio", detail: "Phonon", color: .jarvisAmber)
            }
        }
        .padding(16)
        .glassPanel(cornerRadius: 18)
    }

    // MARK: - Waveform Section

    private var waveformSection: some View {
        VStack(spacing: 16) {
            // Live waveform
            WaveformView(
                amplitudes: waveformAmplitudes,
                isActive: voiceManager.isListening || voiceManager.isSpeaking,
                color: voiceManager.isListening ? Color.jarvisOffline : Color.jarvisTeal
            )
            .frame(height: 120)
            .padding(.vertical, 8)

            // Voice activity indicator
            HStack(spacing: 12) {
                VoiceActivityIndicator(
                    isListening: voiceManager.isListening,
                    isSpeaking: voiceManager.isSpeaking,
                    level: voiceManager.isListening ? 0.8 : (voiceManager.isSpeaking ? 0.5 : 0)
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(voiceManager.isListening ? "Listening..." : (voiceManager.isSpeaking ? "Speaking..." : "Tap to start"))
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text(voiceManager.isListening ? "Speak now" : (voiceManager.isSpeaking ? "Playing response" : "Ready for voice input"))
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                Spacer()
            }
            .padding(14)
            .glassPanel(cornerRadius: 14)
        }
    }

    // MARK: - Transcription Section

    private var transcriptionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Transcription")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Button {
                    showingTranscript.toggle()
                } label: {
                    Image(systemName: showingTranscript ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
            }

            if showingTranscript || !voiceManager.currentTranscription.isEmpty {
                ScrollView {
                    Text(voiceManager.currentTranscription.isEmpty ? "No transcription yet" : voiceManager.currentTranscription)
                        .font(JARVISFont.body)
                        .foregroundColor(voiceManager.currentTranscription.isEmpty ? Color.jarvisTextTertiary : Color.jarvisTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color.jarvisSurfaceElevated)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                        )
                }
                .frame(maxHeight: 150)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.3), value: showingTranscript)
        .animation(.spring(response: 0.3), value: voiceManager.currentTranscription)
    }

    // MARK: - Controls Section

    private var controlsSection: some View {
        VStack(spacing: 16) {
            // Main voice button
            Button(action: toggleVoice) {
                ZStack {
                    // Outer ring
                    Circle()
                        .stroke(Color.jarvisCyan.opacity(0.3), lineWidth: 3)
                        .frame(width: 100, height: 100)

                    // Middle ring - animated when listening
                    if isListeningBinding.wrappedValue {
                        Circle()
                            .stroke(Color.jarvisOffline, lineWidth: 3)
                            .frame(width: 100, height: 100)
                            .scaleEffect(1.1)
                            .opacity(0.6)
                            .symbolEffect(.pulse, options: .repeating)
                    }

                    // Inner circle
                    Circle()
                        .fill(mainButtonColor)
                        .frame(width: 80, height: 80)
                        .shadow(color: mainButtonColor.opacity(0.4), radius: 20, x: 0, y: 0)

                    // Icon
                    Image(systemName: mainButtonIcon)
                        .font(.system(size: 32, weight: .medium))
                        .foregroundColor(.white)
                        .symbolEffect(.bounce, value: isListeningBinding.wrappedValue)
                }
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(!voiceEnabledBinding.wrappedValue)
            .scaleEffect(isListeningBinding.wrappedValue ? 1.05 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isListeningBinding.wrappedValue)

            // Secondary controls
            HStack(spacing: 20) {
                // Stop speaking
                Button(action: { voiceManager.stopSpeaking() }) {
                    ControlButton(
                        icon: "stop.circle.fill",
                        label: "Stop",
                        color: .jarvisAmber,
                        isActive: isSpeakingBinding.wrappedValue
                    )
                }
                .disabled(!isSpeakingBinding.wrappedValue)

                // Clear transcription
                Button(action: { currentTranscriptionBinding.wrappedValue = "" }) {
                    ControlButton(
                        icon: "trash",
                        label: "Clear",
                        color: .jarvisTextSecondary
                    )
                }
                .disabled(voiceManager.currentTranscription.isEmpty)

                // Send to chat
                Button(action: sendToChat) {
                    ControlButton(
                        icon: "arrow.up.forward",
                        label: "Send",
                        color: .jarvisCyan,
                        isProminent: true
                    )
                }
                .disabled(currentTranscriptionBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    // MARK: - Quick Settings Section

    private var quickSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick Settings")
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)

            VStack(spacing: 10) {
                // Voice toggle
                Toggle(isOn: Binding(
                    get: { voiceManager.voiceEnabled },
                    set: { voiceManager.setVoiceEnabled($0) }
                )) {
                    HStack {
                        Image(systemName: "waveform")
                            .foregroundColor(Color.jarvisCyan)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Voice Enabled")
                                .font(JARVISFont.body)
                                .foregroundColor(Color.jarvisTextPrimary)
                            Text("Enable voice input and output")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                    }
                }
                .tint(Color.jarvisCyan)

                // Voice selection
                if !voiceManager.availableVoices.isEmpty {
                    Picker("Voice", selection: Binding(
                        get: { voiceManager.selectedVoice?.id ?? "" },
                        set: { newId in
                            if let voice = voiceManager.availableVoices.first(where: { $0.id == newId }) {
                                voiceManager.setVoice(voice)
                            }
                        }
                    )) {
                        ForEach(voiceManager.availableVoices) { voice in
                            Text("\(voice.name) (\(voice.language))").tag(voice.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
            .glassPanel(cornerRadius: 14)
        }
    }

    // MARK: - Computed Properties

    private var mainButtonColor: Color {
        if !voiceManager.voiceEnabled {
            return Color.jarvisTextTertiary
        }
        if isListeningBinding.wrappedValue {
            return Color.jarvisOffline
        }
        if voiceManager.isSpeaking {
            return Color.jarvisTeal
        }
        return Color.jarvisCyan
    }

    private var mainButtonIcon: String {
        if !voiceManager.voiceEnabled {
            return "mic.slash"
        }
        if isListeningBinding.wrappedValue {
            return "mic.fill"
        }
        if voiceManager.isSpeaking {
            return "speaker.wave.2.fill"
        }
        return "mic"
    }

    // MARK: - Actions

    private func toggleVoice() {
        if isListeningBinding.wrappedValue {
            voiceManager.stopListening()
        } else if isSpeakingBinding.wrappedValue {
            voiceManager.stopSpeaking()
        } else {
            voiceManager.startListening { text in
                // Transcription updates automatically via @Published
            }
        }
    }

    private func sendToChat() {
        let text = currentTranscriptionBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        // Switch to chat tab and send message
        // This would typically be done via a coordinator or app state
        if var conversation = appState.activeConversation {
            let message = JARVISIdentity.Message(text: text, isUser: true)
            appState.memoryManager.addMessage(message, to: conversation)
        } else {
            appState.startNewConversation()
            if let conversation = appState.activeConversation {
                let message = JARVISIdentity.Message(text: text, isUser: true)
                appState.memoryManager.addMessage(message, to: conversation)
            }
        }

        currentTranscriptionBinding.wrappedValue = ""
        voiceManager.stopListening()
    }

    private func startWaveformAnimation() {
        stopWaveformAnimation()
        animationTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
            Task { @MainActor in
                if isListeningBinding.wrappedValue {
                    // Simulate audio level
                    waveformAmplitudes = waveformAmplitudes.map { _ in CGFloat.random(in: 0.2...1.0) }
                } else if isSpeakingBinding.wrappedValue {
                    waveformAmplitudes = waveformAmplitudes.map { _ in CGFloat.random(in: 0.1...0.6) }
                } else {
                    waveformAmplitudes = waveformAmplitudes.map { _ in CGFloat.random(in: 0.05...0.15) }
                }
            }
        }
    }

    private func stopWaveformAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
    }
}

// MARK: - Supporting Views

struct StatusBadge: View {
    let label: String
    let color: Color
    var pulsing: Bool = false

    var body: some View {
        Text(label)
            .font(JARVISFont.caption2.weight(.medium))
            .foregroundColor(Color.jarvisBackground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color)
            .cornerRadius(8)
            .symbolEffect(.pulse, options: pulsing ? .repeating : .nonRepeating, value: pulsing)
    }
}

struct EngineBadge: View {
    let icon: String
    let label: String
    let detail: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(detail)
                .font(.system(size: 9))
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
}

struct VoiceActivityIndicator: View {
    let isListening: Bool
    let isSpeaking: Bool
    let level: CGFloat

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<5) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(barColor)
                    .frame(width: 6, height: barHeight(for: index))
                    .animation(
                        .spring(response: 0.1, dampingFraction: 0.5)
                        .delay(Double(index) * 0.02),
                        value: level
                    )
            }
        }
        .frame(width: 50, height: 40)
    }

    private var barColor: Color {
        if isListening { return Color.jarvisOffline }
        if isSpeaking { return Color.jarvisTeal }
        return Color.jarvisTextTertiary
    }

    private func barHeight(for index: Int) -> CGFloat {
        let baseHeight: CGFloat = 4
        let maxHeight: CGFloat = 36
        if isListening || isSpeaking {
            return baseHeight + (maxHeight - baseHeight) * level * CGFloat.random(in: 0.5...1.0)
        }
        return baseHeight
    }
}

struct ControlButton: View {
    let icon: String
    let label: String
    let color: Color
    var isActive: Bool = false
    var isProminent: Bool = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(isActive ? color : Color.jarvisTextSecondary)
                .frame(width: 48, height: 48)
                .background(
                    Circle()
                        .fill(isProminent ? color.opacity(0.15) : Color.jarvisSurfaceElevated)
                )
                .overlay(
                    Circle()
                        .stroke(isActive ? color : Color.jarvisGlassBorder, lineWidth: isActive ? 2 : 1)
                )

            Text(label)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
    }
}

struct WaveformView: View {
    let amplitudes: [CGFloat]
    let isActive: Bool
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let barWidth = width / CGFloat(amplitudes.count)
            let midY = height / 2

            ZStack {
                // Center line
                Rectangle()
                    .fill(Color.jarvisGlassBorder)
                    .frame(height: 1)
                    .position(x: width / 2, y: midY)

                // Waveform bars
                HStack(alignment: .center, spacing: 0) {
                    ForEach(0..<amplitudes.count, id: \.self) { index in
                        let amplitude = amplitudes[index]
                        let barHeight = amplitude * (height * 0.45)

                        VStack(spacing: 0) {
                            // Top bar (inverted)
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [color.opacity(0.4), color],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: max(barWidth - 1, 2), height: barHeight)

                            // Bottom bar
                            Rectangle()
                                .fill(
                                    LinearGradient(
                                        colors: [color, color.opacity(0.4)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: max(barWidth - 1, 2), height: barHeight)
                        }
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
}

// MARK: - Voice Settings View

struct VoiceViewSettingsView: View {
    @EnvironmentObject var voiceManager: VoiceManager
    @Environment(\.dismiss) var dismiss
    
    private var voiceEnabledBinding: Binding<Bool> {
        Binding(get: { voiceManager.voiceEnabled }, set: { voiceManager.voiceEnabled = $0 })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Voice Engine") {
                    HStack {
                        Image(systemName: "waveform")
                            .foregroundColor(Color.jarvisCyan)
                        Text("STT Engine")
                        Spacer()
                        Text("WhisperKit (On-device)")
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    HStack {
                        Image(systemName: "speaker.wave.2")
                            .foregroundColor(Color.jarvisTeal)
                        Text("TTS Engine")
                        Spacer()
                        Text("Kokoro (On-device)")
                            .foregroundColor(Color.jarvisTextSecondary)
                    }

                    HStack {
                        Image(systemName: "dial")
                            .foregroundColor(Color.jarvisAmber)
                        Text("Audio Processor")
                        Spacer()
                        Text("Phonon")
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                }

                Section("Voice Settings") {
                    Toggle("Voice Enabled", isOn: voiceEnabledBinding)

                    if !voiceManager.availableVoices.isEmpty {
                        Picker("Voice", selection: Binding(
                            get: { voiceManager.selectedVoice?.id ?? "" },
                            set: { newId in
                                if let voice = voiceManager.availableVoices.first(where: { $0.id == newId }) {
                                    voiceManager.setVoice(voice)
                                }
                            }
                        )) {
                            ForEach(voiceManager.availableVoices) { voice in
                                Text("\(voice.name) (\(voice.language))").tag(voice.id)
                            }
                        }
                    }
                }

                Section("Advanced") {
                    Button("Reinitialize Voice Engine") {
                        Task {
                            await voiceManager.initialize()
                        }
                    }
                    .foregroundColor(Color.jarvisCyan)

                    Button("Clear Voice Cache") {
                        // Clear any cached models
                    }
                    .foregroundColor(Color.jarvisAmber)
                }

                Section("Status") {
                    HStack {
                        Text("Initialized")
                        Spacer()
                        Image(systemName: voiceManager.isInitialized ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(voiceManager.isInitialized ? .green : .red)
                    }

                    HStack {
                        Text("Available Voices")
                        Spacer()
                        Text("\(voiceManager.availableVoices.count)")
                            .foregroundColor(Color.jarvisTextSecondary)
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
        }
    }
}

// MARK: - Preview

#Preview {
    VoiceView()
        .environmentObject(AppState.shared)
        .environmentObject(VoiceManager.shared)
        .preferredColorScheme(.dark)
}