//
//  AdvancedInferenceView.swift
//  JARVISApp
//
//  PocketPal-style advanced inference settings for llama.cpp.
//  GPU layers, Flash Attention, KV cache, batch size, speculative decoding, etc.
//

import SwiftUI

/// Advanced inference configuration matching PocketPal/llama.cpp advanced options.
@MainActor
struct AdvancedInferenceView: View {
    @Environment(\.dismiss) private var dismiss
    
    // GPU & Acceleration
    @AppStorage("advanced.gpuLayers") private var gpuLayers = -1
    @AppStorage("advanced.flashAttention") private var flashAttention = "auto"
    @AppStorage("advanced.useMetal") private var useMetal = true
    @AppStorage("advanced.metalQueueCount") private var metalQueueCount = 1
    
    // KV Cache
    @AppStorage("advanced.kvCacheType") private var kvCacheType = "F16"
    @AppStorage("advanced.kvCacheQuantization") private var kvCacheQuantization = "F16"
    @AppStorage("advanced.kvCacheOffload") private var kvCacheOffload = false
    @AppStorage("advanced.contextSize") private var contextSize = 4096
    
    // Batch & Threading
    @AppStorage("advanced.batchSize") private var batchSize = 512
    @AppStorage("advanced.ubatchSize") private var ubatchSize = 512
    @AppStorage("advanced.cpuThreads") private var cpuThreads = 4
    @AppStorage("advanced.cpuThreadsBatch") private var cpuThreadsBatch = 4
    
    // Speculative Decoding
    @AppStorage("advanced.speculativeDecoding") private var speculativeDecoding = false
    @AppStorage("advanced.draftModel") private var draftModel = ""
    @AppStorage("advanced.numDraftTokens") private var numDraftTokens = 4
    @AppStorage("advanced.speculativeMinProb") private var speculativeMinProb = 0.1
    
    // Memory Management
    @AppStorage("advanced.memoryMapping") private var memoryMapping = true
    @AppStorage("advanced.memoryLock") private var memoryLock = false
    @AppStorage("advanced.noMmap") private var noMmap = false
    @AppStorage("advanced.noMlock") private var noMlock = true
    @AppStorage("advanced.numa") private var numa = false
    
    // Vision / Multimodal
    @AppStorage("advanced.imageMaxTokens") private var imageMaxTokens = 512
    @AppStorage("advanced.visionEnabled") private var visionEnabled = true
    @AppStorage("advanced.mmprojOffload") private var mmprojOffload = true
    
    // Advanced llama.cpp flags
    @AppStorage("advanced.ropeFreqBase") private var ropeFreqBase = 10000.0
    @AppStorage("advanced.ropeFreqScale") private var ropeFreqScale = 1.0
    @AppStorage("advanced.yarnExtFactor") private var yarnExtFactor = 1.0
    @AppStorage("advanced.yarnAttnFactor") private var yarnAttnFactor = 1.0
    @AppStorage("advanced.yarnBetaFast") private var yarnBetaFast = 32.0
    @AppStorage("advanced.yarnBetaSlow") private var yarnBetaSlow = 1.0
    @AppStorage("advanced.defragThreshold") private var defragThreshold = 0.1
    
    // Logging & Debug
    @AppStorage("advanced.verboseLogging") private var verboseLogging = false
    @AppStorage("advanced.profileTiming") private var profileTiming = false
    @AppStorage("advanced.dumpTensors") private var dumpTensors = false
    
    let flashAttentionOptions = ["auto", "on", "off"]
    let kvCacheTypeOptions = ["F16", "q8_0", "q4_0", "q4_1", "IQ4_XS", "IQ4_NL"]
    let draftModelOptions = ["", "tinyllama-1.1b", "qwen2-0.5b", "smollm-135m", "Custom..."]
    
    var body: some View {
        NavigationStack {
            Form {
                // GPU & Acceleration
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("GPU Layers")
                            Spacer()
                            Text(gpuLayers == -1 ? "All (Auto)" : gpuLayers == 0 ? "CPU Only" : "\(gpuLayers) Layers")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(gpuLayers) },
                            set: { gpuLayers = Int($0) }
                        ), in: -1...99, step: 1)
                        Text("-1 = Auto (all), 0 = CPU only, N = specific layer count. Metal on iOS.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    Toggle("Metal/GPU Acceleration", isOn: $useMetal)
                    
                    if useMetal {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Metal Command Queues")
                                Spacer()
                                Text("\(metalQueueCount)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(metalQueueCount) },
                                set: { metalQueueCount = Int($0) }
                            ), in: 1...4, step: 1)
                            Text("Number of parallel Metal command queues.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    
                    Picker("Flash Attention", selection: $flashAttention) {
                        ForEach(flashAttentionOptions, id: \.self) { option in
                            Text(option.capitalized).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    Text("Flash Attention v2 for faster attention. Auto = use if available.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "GPU & Acceleration", subtitle: "Metal/GPU offload and attention optimization")
                }
                
                // KV Cache
                Section {
                    Picker("KV Cache Type", selection: $kvCacheType) {
                        ForEach(kvCacheTypeOptions, id: \.self) { option in
                            Text(option).tag(option)
                        }
                    }
                    Text("F16 = default quality. q8_0/q4_0 = quantized KV cache (saves VRAM).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Picker("KV Cache Quantization", selection: $kvCacheQuantization) {
                        ForEach(kvCacheTypeOptions, id: \.self) { option in
                            Text(option).tag(option)
                        }
                    }
                    Text("Quantization for offloaded KV cache layers.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Offload KV Cache to GPU", isOn: $kvCacheOffload)
                    Text("Move KV cache to GPU memory. Requires sufficient VRAM.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Context Size")
                            Spacer()
                            Text("\(contextSize) tokens")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Picker("", selection: $contextSize) {
                            Text("2048").tag(2048)
                            Text("4096").tag(4096)
                            Text("8192").tag(8192)
                            Text("16384").tag(16384)
                            Text("32768").tag(32768)
                            Text("65536").tag(65536)
                            Text("131072").tag(131072)
                        }
                        .pickerStyle(.segmented)
                        Text("Maximum context window. Larger = more memory. Requires model reload.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionHeader(title: "KV Cache & Context", subtitle: "Key-value cache configuration and context window")
                }
                
                // Batch & Threading
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Batch Size (Prefill)")
                            Spacer()
                            Text("\(batchSize)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(batchSize) },
                            set: { batchSize = Int($0) }
                        ), in: 64...2048, step: 64)
                        Text("Tokens processed in parallel during prefill. Higher = faster prefill, more memory.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Ubatch Size")
                            Spacer()
                            Text("\(ubatchSize)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(ubatchSize) },
                            set: { ubatchSize = Int($0) }
                        ), in: 64...2048, step: 64)
                        Text("Micro-batch size for memory-constrained processing.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("CPU Threads (Generation)")
                            Spacer()
                            Text("\(cpuThreads)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(cpuThreads) },
                            set: { cpuThreads = Int($0) }
                        ), in: 1...8, step: 1)
                        Text("Threads for token generation. Match performance cores.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("CPU Threads (Batch/Prefill)")
                            Spacer()
                            Text("\(cpuThreadsBatch)")
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: Binding(
                            get: { Double(cpuThreadsBatch) },
                            set: { cpuThreadsBatch = Int($0) }
                        ), in: 1...8, step: 1)
                        Text("Threads for batch/prefill processing. Can use efficiency cores.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionHeader(title: "Batch & Threading", subtitle: "Parallelism and batch processing configuration")
                }
                
                // Speculative Decoding
                Section {
                    Toggle("Enable Speculative Decoding", isOn: $speculativeDecoding)
                    Text("Use a small draft model to predict tokens, verified by main model. 2-3x speedup.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    if speculativeDecoding {
                        Picker("Draft Model", selection: $draftModel) {
                            ForEach(draftModelOptions, id: \.self) { option in
                                Text(option.isEmpty ? "Auto-select" : option).tag(option)
                            }
                        }
                        Text("Smaller model for draft tokens. Must be compatible with main model vocab.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Draft Tokens per Step")
                                Spacer()
                                Text("\(numDraftTokens)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(numDraftTokens) },
                                set: { numDraftTokens = Int($0) }
                            ), in: 1...10, step: 1)
                            Text("Number of tokens drafted per verification step.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Min Acceptance Probability")
                                Spacer()
                                Text(String(format: "%.2f", speculativeMinProb))
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: $speculativeMinProb, in: 0.0...1.0, step: 0.05)
                            Text("Minimum probability to accept draft token without verification.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    SectionHeader(title: "Speculative Decoding", subtitle: "Accelerated generation via draft model")
                }
                
                // Memory Management
                Section {
                    Toggle("Memory Mapping (mmap)", isOn: $memoryMapping)
                    Text("Map model file into memory. Faster startup, allows >RAM models. Disable for slow storage.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Memory Lock (mlock)", isOn: $memoryLock)
                    Text("Lock model in RAM to prevent swapping. Requires sufficient RAM. Default: OFF.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Disable mmap (--no-mmap)", isOn: $noMmap)
                    Toggle("Disable mlock (--no-mlock)", isOn: $noMlock)
                    Toggle("NUMA Awareness", isOn: $numa)
                        .disabled(true)
                    Text("NUMA not applicable on iOS (single socket).")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Defrag Threshold")
                            Spacer()
                            Text(String(format: "%.2f", defragThreshold))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $defragThreshold, in: 0.0...1.0, step: 0.05)
                        Text("KV cache defragmentation threshold. Lower = more aggressive.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    SectionHeader(title: "Memory Management", subtitle: "mmap, mlock, and cache optimization")
                }
                
                // Vision / Multimodal
                Section {
                    Toggle("Vision Support", isOn: $visionEnabled)
                    
                    if visionEnabled {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Max Image Tokens")
                                Spacer()
                                Text("\(imageMaxTokens)")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(imageMaxTokens) },
                                set: { imageMaxTokens = Int($0) }
                            ), in: 64...2048, step: 64)
                            Text("Maximum tokens per image. Higher = more detail, slower.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                        
                        Toggle("Offload Vision Projector (mmproj)", isOn: $mmprojOffload)
                        Text("Offload multimodal projector to GPU.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Vision / Multimodal", subtitle: "Image processing and mmproj configuration")
                }
                
                // RoPE / YaRN Scaling
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("RoPE Base Frequency")
                            Spacer()
                            Text(String(format: "%.0f", ropeFreqBase))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $ropeFreqBase, in: 1000...1000000, step: 1000)
                        Text("Base frequency for RoPE. 10000 = default. 1000000+ for long context.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("RoPE Frequency Scale")
                            Spacer()
                            Text(String(format: "%.2f", ropeFreqScale))
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $ropeFreqScale, in: 0.01...10.0, step: 0.01)
                        Text("Scale factor for RoPE frequencies. <1 = extend context.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    .padding(.vertical, 4)
                    
                    Divider()
                    
                    Text("YaRN Scaling Parameters")
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisTextSecondary)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Ext Factor"); Spacer(); Text(String(format: "%.2f", yarnExtFactor)).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary) }
                        Slider(value: $yarnExtFactor, in: 0.1...10.0, step: 0.1)
                    }.padding(.vertical, 2)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Attn Factor"); Spacer(); Text(String(format: "%.2f", yarnAttnFactor)).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary) }
                        Slider(value: $yarnAttnFactor, in: 0.1...10.0, step: 0.1)
                    }.padding(.vertical, 2)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Beta Fast"); Spacer(); Text(String(format: "%.1f", yarnBetaFast)).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary) }
                        Slider(value: $yarnBetaFast, in: 1.0...100.0, step: 1.0)
                    }.padding(.vertical, 2)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text("Beta Slow"); Spacer(); Text(String(format: "%.1f", yarnBetaSlow)).font(JARVISFont.monospace).foregroundColor(Color.jarvisTextSecondary) }
                        Slider(value: $yarnBetaSlow, in: 0.1...10.0, step: 0.1)
                    }.padding(.vertical, 2)
                    
                    Text("YaRN (Yet another RoPE Normalization) for extended context. Requires model trained with YaRN.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "RoPE & YaRN Scaling", subtitle: "Positional encoding configuration for long context")
                }
                
                // Debug & Logging
                Section {
                    Toggle("Verbose Logging", isOn: $verboseLogging)
                    Toggle("Profile Timing", isOn: $profileTiming)
                    Toggle("Dump Tensors", isOn: $dumpTensors)
                    
                    Text("Debug options for development and troubleshooting. Impacts performance.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Debug & Logging", subtitle: "Development and profiling options")
                }
                
                // Reset
                Section {
                    Button(role: .destructive) {
                        resetToDefaults()
                    } label: {
                        Label("Reset All Advanced Settings", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Advanced Inference")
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
    
    private func resetToDefaults() {
        gpuLayers = -1
        flashAttention = "auto"
        useMetal = true
        metalQueueCount = 1
        kvCacheType = "F16"
        kvCacheQuantization = "F16"
        kvCacheOffload = false
        contextSize = 4096
        batchSize = 512
        ubatchSize = 512
        cpuThreads = 4
        cpuThreadsBatch = 4
        speculativeDecoding = false
        draftModel = ""
        numDraftTokens = 4
        speculativeMinProb = 0.1
        memoryMapping = true
        memoryLock = false
        noMmap = false
        noMlock = true
        numa = false
        imageMaxTokens = 512
        visionEnabled = true
        mmprojOffload = true
        ropeFreqBase = 10000.0
        ropeFreqScale = 1.0
        yarnExtFactor = 1.0
        yarnAttnFactor = 1.0
        yarnBetaFast = 32.0
        yarnBetaSlow = 1.0
        defragThreshold = 0.1
        verboseLogging = false
        profileTiming = false
        dumpTensors = false
    }
}

#Preview {
    AdvancedInferenceView()
}