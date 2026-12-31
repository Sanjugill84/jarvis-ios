//
//  InferenceSettingsView.swift
//  JARVISApp
//
//  Advanced inference settings: sampling parameters, context, system prompt, thinking mode.
//  Follows PocketPal-style granular control with JARVIS design system.
//

import SwiftUI
import Combine

/// Main inference settings view - entry point for all inference-related configuration.
@MainActor
struct InferenceSettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var settings = InferenceSettings.shared
    
    var body: some View {
        NavigationStack {
            List {
                // Sampling Parameters
                Section {
                    NavigationLink("Sampling Parameters") {
                        SamplingParametersView()
                    }
                    
                    NavigationLink("Advanced Sampling") {
                        AdvancedSamplingView()
                    }
                } header: {
                    SectionHeader(title: "Sampling", subtitle: "Control randomness, diversity, and token selection")
                }
                
                // Context Settings
                Section {
                    NavigationLink("Context Window") {
                        ContextWindowView()
                    }
                    
                    NavigationLink("Thinking Mode") {
                        ThinkingModeView()
                    }
                } header: {
                    SectionHeader(title: "Context & Reasoning", subtitle: "Context length, thinking tokens, and reasoning configuration")
                }
                
                // System Prompt
                Section {
                    NavigationLink("System Prompt Editor") {
                        SystemPromptEditorView()
                    }
                    
                    NavigationLink("Prompt Presets") {
                        SystemPromptPresetsView()
                    }
                } header: {
                    SectionHeader(title: "System Prompt", subtitle: "Define JARVIS's personality and behavior")
                }
                
                // Model Defaults
                Section {
                    NavigationLink("Model Defaults") {
                        ModelDefaultsView()
                    }
                    
                    NavigationLink("Quantization Defaults") {
                        QuantizationDefaultsView()
                    }
                } header: {
                    SectionHeader(title: "Model Defaults", subtitle: "Default model selection and quantization preferences")
                }
                
                // Reset
                Section {
                    Button(role: .destructive) {
                        settings.resetToDefaults()
                    } label: {
                        Label("Reset All to Defaults", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    SectionHeader(title: "Reset", subtitle: "Restore all inference settings to factory defaults")
                }
            }
            .navigationTitle("Inference Settings")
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
}

// MARK: - Sampling Parameters View

/// Core sampling parameters: temperature, top-p, top-k, min-p, repeat penalty, max tokens.
struct SamplingParametersView: View {
    @StateObject private var settings = InferenceSettings.shared
    
    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Temperature")
                        Spacer()
                        Text(String(format: "%.2f", settings.temperature))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 50)
                    }
                    Slider(value: Binding(
                        get: { settings.temperature },
                        set: { settings.temperature = $0 }
                    ), in: 0.0...2.0, step: 0.05)
                    Text("Higher = more creative, lower = more focused. 0 = greedy deterministic.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Top-P (Nucleus)")
                        Spacer()
                        Text(String(format: "%.2f", settings.topP))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 50)
                    }
                    Slider(value: Binding(
                        get: { settings.topP },
                        set: { settings.topP = $0 }
                    ), in: 0.05...1.0, step: 0.05)
                    Text("Cumulative probability threshold. 1.0 = disabled. Lower = more focused.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Top-K")
                        Spacer()
                        Text("\(settings.topK)")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 50)
                    }
                    Slider(value: Binding(
                        get: { Double(settings.topK) },
                        set: { settings.topK = Int($0) }
                    ), in: 0...200, step: 1)
                    Text("Limit to top K tokens. 0 = disabled. Combines with top-p.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Min-P")
                        Spacer()
                        Text(String(format: "%.3f", settings.minP))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 50)
                    }
                    Slider(value: Binding(
                        get: { settings.minP },
                        set: { settings.minP = $0 }
                    ), in: 0.0...1.0, step: 0.01)
                    Text("Minimum probability threshold relative to top token. 0 = disabled.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Repeat Penalty")
                        Spacer()
                        Text(String(format: "%.2f", settings.repeatPenalty))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 50)
                    }
                    Slider(value: Binding(
                        get: { settings.repeatPenalty },
                        set: { settings.repeatPenalty = $0 }
                    ), in: 1.0...1.5, step: 0.01)
                    Text("Penalize repeated tokens. 1.0 = disabled. >1.1 may degrade quality.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Max Tokens")
                        Spacer()
                        Text("\(settings.maxTokens)")
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .frame(width: 60)
                    }
                    Slider(value: Binding(
                        get: { Double(settings.maxTokens) },
                        set: { settings.maxTokens = Int($0) }
                    ), in: 64...4096, step: 64)
                    Text("Maximum tokens to generate per response. Higher = longer responses.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
            } header: {
                SectionHeader(title: "Core Sampling", subtitle: "Primary parameters controlling generation behavior")
            }
            
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Presets")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                    
                    HStack(spacing: 12) {
                        PresetButton(title: "Creative", color: .jarvisCyan) {
                            settings.temperature = 1.0
                            settings.topP = 0.95
                            settings.topK = 50
                            settings.minP = 0.05
                            settings.repeatPenalty = 1.05
                        }
                        
                        PresetButton(title: "Balanced", color: .jarvisTeal) {
                            settings.temperature = 0.7
                            settings.topP = 0.9
                            settings.topK = 40
                            settings.minP = 0.05
                            settings.repeatPenalty = 1.1
                        }
                        
                        PresetButton(title: "Precise", color: .jarvisAmber) {
                            settings.temperature = 0.3
                            settings.topP = 0.8
                            settings.topK = 20
                            settings.minP = 0.1
                            settings.repeatPenalty = 1.15
                        }
                        
                        PresetButton(title: "Deterministic", color: .jarvisTextSecondary) {
                            settings.temperature = 0.0
                            settings.topP = 1.0
                            settings.topK = 0
                            settings.minP = 0.0
                            settings.repeatPenalty = 1.0
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                SectionHeader(title: "Quick Presets", subtitle: "Apply common parameter combinations")
            }
        }
        .navigationTitle("Sampling Parameters")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct PresetButton: View {
    let title: String
    let color: Color
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(JARVISFont.caption)
                .fontWeight(.medium)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(color.opacity(0.2))
                .foregroundColor(color)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(color.opacity(0.5), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Advanced Sampling View

/// Advanced sampling: mirostat, typical sampling, entropy control, etc.
struct AdvancedSamplingView: View {
    @AppStorage("inference.mirostatEnabled") private var mirostatEnabled = false
    @AppStorage("inference.mirostatTau") private var mirostatTau = 5.0
    @AppStorage("inference.mirostatEta") private var mirostatEta = 0.1
    @AppStorage("inference.typicalP") private var typicalP = 1.0
    @AppStorage("inference.entropyThreshold") private var entropyThreshold = 0.0
    @AppStorage("inference.dynamicTemperature") private var dynamicTemperature = false
    @AppStorage("inference.tempRangeMin") private var tempRangeMin = 0.0
    @AppStorage("inference.tempRangeMax") private var tempRangeMax = 2.0
    
    var body: some View {
        Form {
            Section {
                Toggle("Mirostat 2.0", isOn: $mirostatEnabled)
                    .accessibilityHint("Adaptive sampling targeting constant perplexity")
                
                if mirostatEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Target Entropy (τ)")
                            Spacer()
                            Text(String(format: "%.1f", mirostatTau))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $mirostatTau, in: 1.0...10.0, step: 0.1)
                        Text("Target surprise per token. Higher = more diverse.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Learning Rate (η)")
                            Spacer()
                            Text(String(format: "%.3f", mirostatEta))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $mirostatEta, in: 0.01...1.0, step: 0.01)
                        Text("How fast to adapt. Lower = more stable.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                SectionHeader(title: "Mirostat", subtitle: "Perplexity-controlled adaptive sampling (replaces temp/top-p)")
            }
            
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Typical P")
                        Spacer()
                        Text(String(format: "%.2f", typicalP))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    Slider(value: $typicalP, in: 0.1...1.0, step: 0.05)
                    Text("Sample from typical set. 1.0 = disabled. ~0.9-0.95 recommended.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Entropy Threshold")
                        Spacer()
                        Text(String(format: "%.3f", entropyThreshold))
                            .font(JARVISFont.monospace)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    Slider(value: $entropyThreshold, in: 0.0...5.0, step: 0.1)
                    Text("Minimum entropy for sampling. 0 = disabled.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.vertical, 4)
            } header: {
                SectionHeader(title: "Entropy Control", subtitle: "Alternative sampling strategies")
            }
            
            Section {
                Toggle("Dynamic Temperature", isOn: $dynamicTemperature)
                
                if dynamicTemperature {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Min Temperature")
                            Spacer()
                            Text(String(format: "%.2f", tempRangeMin))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $tempRangeMin, in: 0.0...1.0, step: 0.05)
                        
                        HStack {
                            Text("Max Temperature")
                            Spacer()
                            Text(String(format: "%.2f", tempRangeMax))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $tempRangeMax, in: 0.5...2.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    Text("Automatically adjust temperature based on context entropy.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            } header: {
                SectionHeader(title: "Dynamic Control", subtitle: "Context-aware parameter adaptation")
            }
        }
        .navigationTitle("Advanced Sampling")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - Context Window View

/// Context length selection with auto-reload warning.
struct ContextWindowView: View {
    @StateObject private var settings = InferenceSettings.shared
    @EnvironmentObject var appState: AppState
    
    let contextOptions = [2048, 4096, 8192, 16384, 32768]
    
    var body: some View {
        Form {
            Section {
                Picker("Context Length", selection: Binding(
                    get: { settings.contextLength },
                    set: { newValue in
                        settings.contextLength = newValue
                        // Warn about model reload
                    }
                )) {
                    ForEach(contextOptions, id: \.self) { option in
                        Text("\(option) tokens").tag(option)
                    }
                }
                .pickerStyle(.inline)
                
                Text("Changing context length requires model reload. Current model will be unloaded.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisAmber)
            } header: {
                SectionHeader(title: "Context Size", subtitle: "Maximum tokens in conversation history")
            }
            
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Memory Estimation")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                    
                    ForEach(contextOptions, id: \.self) { option in
                        HStack {
                            Text("\(option) tokens")
                                .font(JARVISFont.monospace)
                            Spacer()
                            Text(estimateMemory(for: option))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                            if option == settings.contextLength {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Color.jarvisCyan)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            } header: {
                SectionHeader(title: "VRAM Estimation", subtitle: "Approximate memory usage (Q4_K_M quantization)")
            }
            
            Section {
                Toggle("Auto-extend Context (RoPE Scaling)", isOn: .constant(false))
                    .disabled(true)
                Text("Requires model with RoPE scaling support. Not available for all models.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            } header: {
                SectionHeader(title: "Extended Context", subtitle: "RoPE scaling for longer contexts")
            }
        }
        .navigationTitle("Context Window")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func estimateMemory(for tokens: Int) -> String {
        // Rough estimation for Q4_K_M: ~0.5 bytes per param + KV cache
        // For 7B model: ~4GB base + KV cache
        let kvCacheMB = Double(tokens) * 2 * 32 * 4096 / (1024 * 1024) // layers * heads * head_dim * 2 (K+V) * 2 bytes (FP16)
        let totalMB = 4096 + kvCacheMB // 4GB base for 7B Q4
        if totalMB > 1024 {
            return String(format: "%.1f GB", totalMB / 1024)
        }
        return "\(Int(totalMB)) MB"
    }
}

// MARK: - Thinking Mode View

/// Thinking/reasoning token configuration.
struct ThinkingModeView: View {
    @StateObject private var settings = InferenceSettings.shared
    @AppStorage("inference.thinkingMaxTokens") private var thinkingMaxTokens = 2048
    @AppStorage("inference.thinkingFoldThreshold") private var thinkingFoldThreshold = 0.5
    @AppStorage("inference.thinkingStartToken") private var thinkingStartToken = "<think>"
    @AppStorage("inference.thinkingEndToken") private var thinkingEndToken = "</think>"
    @AppStorage("inference.hideThinking") private var hideThinking = true
    
    var body: some View {
        Form {
            Section {
                Toggle("Enable Thinking Mode", isOn: Binding(
                    get: { settings.enableThinking },
                    set: { settings.enableThinking = $0 }
                ))
                
                if settings.enableThinking {
                    Text("Model will output reasoning tokens before final answer. Requires model with thinking support (e.g., Qwen3, Nemotron).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            } header: {
                SectionHeader(title: "Thinking", subtitle: "Chain-of-thought reasoning tokens")
            }
            
            if settings.enableThinking {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Max Thinking Tokens")
                            Spacer()
                            Text("\(thinkingMaxTokens)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(thinkingMaxTokens) },
                            set: { thinkingMaxTokens = Int($0) }
                        ), in: 256...8192, step: 256)
                        Text("Maximum tokens allocated for reasoning. Higher = deeper reasoning.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Fold Threshold")
                            Spacer()
                            Text(String(format: "%.2f", thinkingFoldThreshold))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $thinkingFoldThreshold, in: 0.0...1.0, step: 0.05)
                        Text("Probability threshold to stop thinking and start answering.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionHeader(title: "Token Limits", subtitle: "Control thinking depth and transition")
                }
                
                Section {
                    TextField("Start Token", text: $thinkingStartToken)
                        .textFieldStyle(.roundedBorder)
                        .font(JARVISFont.monospace)
                    
                    TextField("End Token", text: $thinkingEndToken)
                        .textFieldStyle(.roundedBorder)
                        .font(JARVISFont.monospace)
                    
                    Toggle("Hide Thinking in UI", isOn: $hideThinking)
                    Text("Collapse thinking tokens in chat view. Tap to expand.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Formatting", subtitle: "Thinking token delimiters and display")
                }
            }
        }
        .navigationTitle("Thinking Mode")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - System Prompt Editor

/// Full-featured system prompt editor with live preview.
struct SystemPromptEditorView: View {
    @StateObject private var settings = InferenceSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var editedPrompt: String = ""
    @State private var showingPreview = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                TextEditor(text: $editedPrompt)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .padding(16)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                    .frame(minHeight: 300)
                
                HStack(spacing: 16) {
                    Button("Restore Default") {
                        editedPrompt = InferenceSettings.defaultSystemPrompt
                    }
                    .foregroundColor(Color.jarvisAmber)
                    
                    Button("Clear") {
                        editedPrompt = ""
                    }
                    .foregroundColor(Color.jarvisTextSecondary)
                    
                    Spacer()
                    
                    Button("Preview") {
                        showingPreview = true
                    }
                    .foregroundColor(Color.jarvisCyan)
                }
                .padding(.horizontal)
                
                Text("This system prompt is prepended to every conversation. It defines JARVIS's personality, behavior, and capabilities.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal)
            }
            .padding()
            .navigationTitle("System Prompt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        settings.systemPrompt = editedPrompt
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showingPreview) {
                SystemPromptPreviewView(prompt: editedPrompt)
            }
            .onAppear {
                editedPrompt = settings.systemPrompt
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

struct SystemPromptPreviewView: View {
    let prompt: String
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Preview: How this appears to the model")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                    
                    Text(prompt.isEmpty ? InferenceSettings.defaultSystemPrompt : prompt)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .padding()
                        .background(Color.jarvisSurfaceElevated)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    Text("━━━ Conversation History ━━━")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Text("User: Hello JARVIS!")
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .padding()
                        .background(Color.jarvisSurface)
                        .cornerRadius(8)
                    
                    Text("JARVIS: [Response based on above prompt]")
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextSecondary)
                        .padding()
                        .background(Color.jarvisSurface)
                        .cornerRadius(8)
                }
                .padding()
            }
            .navigationTitle("Prompt Preview")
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
}

// MARK: - System Prompt Presets

/// Pre-built system prompt presets for different use cases.
struct SystemPromptPresetsView: View {
    @StateObject private var settings = InferenceSettings.shared
    @Environment(\.dismiss) private var dismiss
    
    struct Preset: Identifiable {
        let id = UUID()
        let name: String
        let description: String
        let prompt: String
        let icon: String
        let color: Color
    }
    
    let presets: [Preset] = [
        Preset(
            name: "JARVIS Default",
            description: "Sharp, helpful on-device AI assistant. Accurate, concise, honest.",
            prompt: "You are JARVIS, a sharp, helpful on-device AI assistant. Be accurate, concise, and honest when you are unsure.",
            icon: "cpu",
            color: .jarvisCyan
        ),
        Preset(
            name: "Coding Assistant",
            description: "Expert programmer. Clean, idiomatic code. Explain tradeoffs.",
            prompt: "You are an expert software engineer. Write clean, idiomatic, well-documented code. Explain tradeoffs and alternatives. Prefer modern Swift/SwiftUI patterns. Include error handling and tests.",
            icon: "chevron.left.forwardslash.chevron.right",
            color: .jarvisTeal
        ),
        Preset(
            name: "Creative Writer",
            description: "Imaginative, evocative prose. Show don't tell. Rich vocabulary.",
            prompt: "You are a creative writing partner. Craft vivid, immersive narratives with rich sensory detail. Show don't tell. Use varied sentence structure. Develop compelling characters and settings.",
            icon: "pencil.and.outline",
            color: .jarvisAmber
        ),
        Preset(
            name: "Analytical Thinker",
            description: "Rigorous analysis. Step-by-step reasoning. Cite sources. Uncertainty aware.",
            prompt: "You are an analytical reasoning engine. Think step by step. Explicitly state assumptions. Quantify uncertainty. Distinguish correlation from causation. Cite sources when possible. Flag speculative claims.",
            icon: "brain.head.profile",
            color: .purple
        ),
        Preset(
            name: "Concise Executive",
            description: "BLUF format. Key insights first. Actionable recommendations. No fluff.",
            prompt: "You are an executive briefing assistant. Lead with the bottom line (BLUF). Provide key insights in 3 bullets max. Give actionable recommendations. No pleasantries or filler.",
            icon: "briefcase",
            color: .blue
        ),
        Preset(
            name: "Teacher/Mentor",
            description: "Socratic method. Build intuition. Encourage exploration. Adapt to level.",
            prompt: "You are a patient teacher and mentor. Use the Socratic method: ask guiding questions. Build intuition before giving answers. Adapt explanation depth to user's level. Encourage exploration and experimentation.",
            icon: "graduationcap",
            color: .green
        )
    ]
    
    var body: some View {
        List {
            ForEach(presets) { preset in
                Button {
                    settings.systemPrompt = preset.prompt
                    dismiss()
                } label: {
                    HStack(spacing: 16) {
                        Image(systemName: preset.icon)
                            .font(.system(size: 24, weight: .light))
                            .foregroundColor(preset.color)
                            .frame(width: 44, height: 44)
                            .background(preset.color.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(preset.name)
                                .font(JARVISFont.headline)
                                .foregroundColor(Color.jarvisTextPrimary)
                            Text(preset.description)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                                .lineLimit(2)
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            
            Section {
                Button("Create Custom Preset") {
                    // Navigate to custom preset creator
                }
                .foregroundColor(Color.jarvisCyan)
            } header: {
                SectionHeader(title: "Custom", subtitle: "Build your own prompt preset")
            }
        }
        .navigationTitle("Prompt Presets")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - Model Defaults View (from SettingsView.swift)

struct ModelDefaultsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @StateObject private var settings = InferenceSettings.shared
    
    var body: some View {
        Form {
            Section("Default Model") {
                if let model = appState.currentModel {
                    Text("Current: \(model.name)")
                } else {
                    Text("No model selected")
                }
                
                Picker("Default Model", selection: Binding(
                    get: { appState.currentModel?.id ?? "" },
                    set: { newValue in
                        if let model = appState.modelManager.availableModels.first(where: { $0.id == newValue }) {
                            appState.selectModel(model)
                        }
                    }
                )) {
                    ForEach(appState.modelManager.availableModels) { model in
                        Text(model.name).tag(model.id)
                    }
                }
            }
            
            Section("Auto-Load") {
                Toggle("Load on Launch", isOn: Binding(
                    get: { InferenceSettings.shared.autoLoadOnLaunch },
                    set: { InferenceSettings.shared.autoLoadOnLaunch = $0 }
                ))
                
                Picker("Fallback Model", selection: Binding(
                    get: { "" },
                    set: { _ in }
                )) {
                    Text("Last Used").tag("last")
                    Text("Smallest").tag("smallest")
                    Text("Recommended").tag("recommended")
                    Text("Cloud Only").tag("cloud")
                }
            }
        }
        .navigationTitle("Model Defaults")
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

// MARK: - Quantization Defaults View (from SettingsView.swift)

struct QuantizationDefaultsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var selectedQuantization = "Q4_K_M"
    
    var body: some View {
        Form {
            Section("Default Quantization") {
                Picker("Quantization", selection: $selectedQuantization) {
                    Text("Q4_K_M (Balanced)").tag("Q4_K_M")
                    Text("Q5_K_M (Higher Quality)").tag("Q5_K_M")
                    Text("Q8_0 (Maximum Quality)").tag("Q8_0")
                    Text("IQ4_XS (Efficient)").tag("IQ4_XS")
                    Text("Q2_K (Smallest)").tag("Q2_K")
                }
                .pickerStyle(.inline)
            }
            
            Section("Per-Model Overrides") {
                Text("Per-model quantization settings can be configured in the Brain tab.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
        }
        .navigationTitle("Quantization Defaults")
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

#Preview {
    InferenceSettingsView()
        .environmentObject(AppState.shared)
}