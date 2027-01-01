//
//  ModelSettingsView.swift
//  JARVISApp
//
//  Model-specific settings: per-model quantization, context, auto-load, remote fallback.
//

import SwiftUI

/// Per-model configuration settings.
@MainActor
struct ModelSettingsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedModel: CatalogModel?
    @State private var showingModelPicker = false
    
    // Per-model settings (stored with model ID as key)
    @AppStorage("model.defaultQuantization") private var defaultQuantization = "Q4_K_M"
    @AppStorage("model.contextLength") private var contextLength = 4096
    @AppStorage("model.autoLoadOnLaunch") private var autoLoadOnLaunch = true
    @AppStorage("model.autoSwitchRemote") private var autoSwitchRemote = true
    @AppStorage("model.preferLocal") private var preferLocal = true
    @AppStorage("model.remoteTimeout") private var remoteTimeout = 30.0
    @AppStorage("model.streamingEnabled") private var streamingEnabled = true
    @AppStorage("model.toolCallingEnabled") private var toolCallingEnabled = true
    @AppStorage("model.visionEnabled") private var visionEnabled = true
    @AppStorage("model.thinkingEnabled") private var thinkingEnabled = false
    
    let quantizationOptions = ["Q4_K_M", "Q5_K_M", "Q8_0", "IQ4_XS", "IQ4_NL", "Q2_K", "Q3_K_M", "Q6_K"]
    let contextOptions = [2048, 4096, 8192, 16384, 32768, 65536, 131072]
    
    var body: some View {
        NavigationStack {
            List {
                // Model Selector
                Section {
                    Button {
                        showingModelPicker = true
                    } label: {
                        HStack {
                            Image(systemName: "cpu")
                                .font(.system(size: 20, weight: .light))
                                .foregroundColor(Color.jarvisCyan)
                                .frame(width: 40, height: 40)
                                .background(Color.jarvisCyan.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selectedModel?.name ?? "Select a Model")
                                    .font(JARVISFont.body)
                                    .foregroundColor(selectedModel == nil ? Color.jarvisTextSecondary : Color.jarvisTextPrimary)
                                if let model = selectedModel {
                                    Text("\(model.parameterCount) · \(model.quantization) · \(model.sizeGB)GB")
                                        .font(JARVISFont.caption2)
                                        .foregroundColor(Color.jarvisTextTertiary)
                                }
                            }
                            
                            Spacer()
                            
                            Image(systemName: "chevron.right")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                } header: {
                    SectionHeader(title: "Model Selection", subtitle: "Choose a model to configure")
                }
                
                if let model = selectedModel {
                    // Quantization
                    Section {
                        Picker("Default Quantization", selection: $defaultQuantization) {
                            ForEach(quantizationOptions, id: \.self) { option in
                                Text(option).tag(option)
                            }
                        }
                        Text("Quantization applied when downloading/loading this model. Q4_K_M = best balance.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        // Show current model's quantization
                        HStack {
                            Text("Current Quantization")
                            Spacer()
                            Text(model.quantization)
                                .font(JARVISFont.mono)
                                .foregroundColor(Color.jarvisCyan)
                        }
                    } header: {
                        SectionHeader(title: "Quantization", subtitle: "Model precision and size tradeoff")
                    }
                    
                    // Context Length
                    Section {
                        Picker("Context Length", selection: $contextLength) {
                            ForEach(contextOptions, id: \.self) { option in
                                Text("\(option) tokens").tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Text("Maximum conversation context. Larger = more memory. Requires reload.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        // Per-model override
                        Toggle("Use Global Context Setting", isOn: .constant(true))
                        Text("When off, this model uses its own context setting.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Context Window", subtitle: "Conversation history capacity")
                    }
                    
                    // Auto-Load Behavior
                    Section {
                        Toggle("Auto-Load on Launch", isOn: $autoLoadOnLaunch)
                        Text("Load this model automatically when app starts.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Prefer Local Inference", isOn: $preferLocal)
                        Text("Try local first, fallback to remote. When off, use remote by default.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Auto-Switch to Remote on Failure", isOn: $autoSwitchRemote)
                        Text("Automatically use JARVIS VM if local model fails or OOM.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Remote Timeout")
                                Spacer()
                                Text(String(format: "%.0fs", remoteTimeout))
                                    .font(JARVISFont.mono)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: $remoteTimeout, in: 5...120, step: 5)
                            Text("Seconds before falling back to remote.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                    } header: {
                        SectionHeader(title: "Loading Behavior", subtitle: "Local/remote preference and fallback")
                    }
                    
                    // Capabilities
                    Section {
                        Toggle("Enable Streaming", isOn: $streamingEnabled)
                        Text("Stream tokens as they're generated.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Enable Tool Calling", isOn: $toolCallingEnabled)
                        Text("Allow model to call MCP tools and functions.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Enable Vision", isOn: $visionEnabled)
                        Text("Process images with multimodal models.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Enable Thinking Mode", isOn: $thinkingEnabled)
                        Text("Allow reasoning tokens (requires compatible model).")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Capabilities", subtitle: "Model feature toggles")
                    }
                    
                    // Model Info
                    Section {
                        ModelInfoRow(label: "Model ID", value: model.id)
                        ModelInfoRow(label: "Parameters", value: model.parameterCount)
                        ModelInfoRow(label: "Quantization", value: model.quantization)
                        ModelInfoRow(label: "Size", value: String(format: "%.2f GB", model.sizeGB))
                        ModelInfoRow(label: "Context", value: "\(model.contextLength) tokens")
                        ModelInfoRow(label: "Architecture", value: model.family)
                        ModelInfoRow(label: "License", value: model.license)
                        ModelInfoRow(label: "Base Model", value: model.baseModel)
                    } header: {
                        SectionHeader(title: "Model Information", subtitle: "Read-only metadata")
                    }
                    
                    // Actions
                    Section {
                        Button(role: .destructive) {
                            Task {
                                await appState.inferenceManager.unloadModel()
                            }
                        } label: {
                            Label("Unload Model", systemImage: "memorychip")
                        }
                        
                        Button(role: .destructive) {
                            if let localModel = appState.modelManager.localModels.first(where: { $0.name.contains(model.name) }) {
                                try? appState.modelManager.deleteModel(localModel)
                            }
                        } label: {
                            Label("Delete Model", systemImage: "trash")
                        }
                    }
                } else {
                    Section {
                        Text("Select a model from the list above to configure its settings.")
                            .font(JARVISFont.body)
                            .foregroundColor(Color.jarvisTextSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(40)
                    }
                }
                
                // Global Defaults
                Section {
                    NavigationLink("Global Model Defaults") {
                        GlobalModelDefaultsView()
                    }
                    
                    NavigationLink("Remote Model Config") {
                        RemoteModelConfigView()
                    }
                } header: {
                    SectionHeader(title: "Global Settings", subtitle: "Defaults applied to all models")
                }
            }
            .navigationTitle("Model Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .sheet(isPresented: $showingModelPicker) {
                ModelPickerView(selectedModel: $selectedModel)
            }
        }
    }
}

struct ModelInfoRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .font(JARVISFont.mono)
                .foregroundColor(Color.jarvisTextSecondary)
        }
    }
}

struct ModelPickerView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedModel: CatalogModel?
    @State private var searchText = ""
    
    var filteredModels: [CatalogModel] {
        if searchText.isEmpty {
            return ModelCatalog.models
        }
        return ModelCatalog.models.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) ||
            $0.id.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredModels) { model in
                    Button {
                        selectedModel = model
                        dismiss()
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: model.isDownloaded ? "checkmark.circle.fill" : "icloud.and.arrow.down")
                                .font(.system(size: 24, weight: .light))
                                .foregroundColor(model.isDownloaded ? Color.jarvisOnline : Color.jarvisCyan)
                                .frame(width: 44, height: 44)
                                .background((model.isDownloaded ? Color.jarvisOnline : Color.jarvisCyan).opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            
                            VStack(alignment: .leading, spacing: 4) {
                                Text(model.name)
                                    .font(JARVISFont.headline)
                                    .foregroundColor(Color.jarvisTextPrimary)
                                
                                HStack(spacing: 12) {
                                    Text(model.parameterCount)
                                        .font(JARVISFont.caption2)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.jarvisSurface)
                                        .clipShape(Capsule())
                                    
                                    Text(model.quantization)
                                        .font(JARVISFont.caption2)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.jarvisSurface)
                                        .clipShape(Capsule())
                                    
                                    Text(String(format: "%.2f GB", model.sizeGB))
                                        .font(JARVISFont.caption2)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 2)
                                        .background(Color.jarvisSurface)
                                        .clipShape(Capsule())
                                }
                            }
                            
                            Spacer()
                            
                            if model.id == selectedModel?.id {
                                Image(systemName: "checkmark")
                                    .font(JARVISFont.caption)
                                    .foregroundColor(Color.jarvisCyan)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $searchText, prompt: "Search models...")
            .navigationTitle("Select Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

// MARK: - Global Model Defaults

struct GlobalModelDefaultsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("global.defaultQuantization") private var defaultQuantization = "Q4_K_M"
    @AppStorage("global.contextLength") private var contextLength = 4096
    @AppStorage("global.autoLoadOnLaunch") private var autoLoadOnLaunch = true
    @AppStorage("global.preferLocal") private var preferLocal = true
    @AppStorage("global.autoSwitchRemote") private var autoSwitchRemote = true
    @AppStorage("global.streamingEnabled") private var streamingEnabled = true
    @AppStorage("global.toolCallingEnabled") private var toolCallingEnabled = true
    @AppStorage("global.visionEnabled") private var visionEnabled = true
    
    let quantizationOptions = ["Q4_K_M", "Q5_K_M", "Q8_0", "IQ4_XS", "IQ4_NL", "Q2_K", "Q3_K_M", "Q6_K"]
    let contextOptions = [2048, 4096, 8192, 16384, 32768, 65536, 131072]
    
    var body: some View {
        Form {
            Section {
                Picker("Default Quantization", selection: $defaultQuantization) {
                    ForEach(quantizationOptions, id: \.self) { Text($0).tag($0) }
                }
            } header: {
                SectionHeader(title: "Quantization", subtitle: "Default for new model downloads")
            }
            
            Section {
                Picker("Default Context", selection: $contextLength) {
                    ForEach(contextOptions, id: \.self) { Text("\($0) tokens").tag($0) }
                }
            } header: {
                SectionHeader(title: "Context", subtitle: "Default context window")
            }
            
            Section {
                Toggle("Auto-Load Last Model", isOn: $autoLoadOnLaunch)
                Toggle("Prefer Local Inference", isOn: $preferLocal)
                Toggle("Auto-Switch to Remote", isOn: $autoSwitchRemote)
                Toggle("Enable Streaming", isOn: $streamingEnabled)
                Toggle("Enable Tool Calling", isOn: $toolCallingEnabled)
                Toggle("Enable Vision", isOn: $visionEnabled)
            } header: {
                SectionHeader(title: "Behavior", subtitle: "Global model behavior defaults")
            }
        }
        .navigationTitle("Global Defaults")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - Remote Model Config

struct RemoteModelConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("remote.defaultModel") private var defaultModel = "nemotron-3-ultra"
    @AppStorage("remote.endpoint") private var endpoint = "https://jarvis-ec2.taildddc83.ts.net:8444"
    @AppStorage("remote.timeout") private var timeout = 60.0
    @AppStorage("remote.streaming") private var streaming = true
    @AppStorage("remote.fallbackModels") private var fallbackModels = "nemotron-3-ultra,llama-3.1-70b,qwen2.5-72b"
    
    var body: some View {
        Form {
            Section {
                TextField("Default Remote Model", text: $defaultModel)
                    .textFieldStyle(.roundedBorder)
                Text("Model ID on JARVIS VM.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
                
                TextField("API Endpoint", text: $endpoint)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                Text("JARVIS MCP/REST endpoint.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Request Timeout")
                        Spacer()
                        Text(String(format: "%.0fs", timeout))
                            .font(JARVISFont.mono)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    Slider(value: $timeout, in: 10...300, step: 10)
                }
                .padding(.vertical, 4)
                
                Toggle("Stream Responses", isOn: $streaming)
                
                TextField("Fallback Models (comma-separated)", text: $fallbackModels)
                    .textFieldStyle(.roundedBorder)
                Text("Models to try in order if default fails.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            } header: {
                SectionHeader(title: "Remote Configuration", subtitle: "JARVIS VM cloud inference settings")
            }
            
            Section {
                Button("Test Connection") {
                    // Test remote connection
                }
                .foregroundColor(Color.jarvisCyan)
                
                Button("Sync Model List") {
                    // Fetch available models from remote
                }
                .foregroundColor(Color.jarvisCyan)
            }
        }
        .navigationTitle("Remote Models")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

#Preview {
    ModelSettingsView()
        .environmentObject(AppState.shared)
}