//
//  LiveActivitySettingsView.swift
//  JARVISApp
//
//  Live Activity configuration for streaming inference display.
//

import SwiftUI
import ActivityKit

/// Live Activity settings for real-time inference monitoring.
@MainActor
struct LiveActivitySettingsView: View {
    @Environment(\.dismiss) private var dismiss
    
    @AppStorage("liveActivity.enabled") private var liveActivityEnabled = true
    @AppStorage("liveActivity.showTokenCount") private var showTokenCount = true
    @AppStorage("liveActivity.showTokensPerSecond") private var showTPS = true
    @AppStorage("liveActivity.showModelName") private var showModelName = true
    @AppStorage("liveActivity.showProgressBar") private var showProgressBar = true
    @AppStorage("liveActivity.showOrb") private var showOrb = true
    @AppStorage("liveActivity.style") private var activityStyle = "compact"
    @AppStorage("liveActivity.autoStart") private var autoStart = true
    @AppStorage("liveActivity.autoEnd") private var autoEnd = true
    @AppStorage("liveActivity.endDelay") private var endDelay = 5.0
    @AppStorage("liveActivity.lockScreen") private var lockScreen = true
    @AppStorage("liveActivity.dynamicIsland") private var dynamicIsland = true
    @AppStorage("liveActivity.hapticFeedback") private var hapticFeedback = false
    @AppStorage("liveActivity.soundFeedback") private var soundFeedback = false
    
    let styles = [
        ("compact", "Compact", "Minimal token counter"),
        ("detailed", "Detailed", "Full stats with progress"),
        ("minimal", "Minimal", "Just the orb and status"),
        ("orb-only", "Orb Only", "Animated JARVIS orb")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Toggle
                Section {
                    Toggle("Enable Live Activities", isOn: $liveActivityEnabled)
                        .font(JARVISFont.headline)
                    
                    if !ActivityAuthorizationInfo().areActivitiesEnabled {
                        Text("Live Activities disabled in Settings → Face ID & Passcode → Live Activities")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisAmber)
                    }
                } header: {
                    SectionHeader(title: "Live Activity", subtitle: "Real-time inference on Lock Screen & Dynamic Island")
                }
                
                if liveActivityEnabled {
                    // Style
                    Section {
                        Picker("Display Style", selection: $activityStyle) {
                            ForEach(styles, id: \.0) { style in
                                VStack(alignment: .leading) {
                                    Text(style.1).font(JARVISFont.caption)
                                    Text(style.2).font(JARVISFont.caption2).foregroundColor(.secondary)
                                }.tag(style.0)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Text("Style applies to Lock Screen. Dynamic Island uses compact layout.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Style", subtitle: "Visual layout")
                    }
                    
                    // Content Modules
                    Section {
                        Toggle("Show Token Count", isOn: $showTokenCount)
                        Toggle("Show Tokens/Second", isOn: $showTPS)
                        Toggle("Show Model Name", isOn: $showModelName)
                        Toggle("Show Progress Bar", isOn: $showProgressBar)
                        Toggle("Show Animated Orb", isOn: $showOrb)
                    } header: {
                        SectionHeader(title: "Content", subtitle: "Information displayed")
                    }
                    
                    // Behavior
                    Section {
                        Toggle("Auto-start on Generation", isOn: $autoStart)
                        Text("Start Live Activity when inference begins.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Auto-end on Completion", isOn: $autoEnd)
                        
                        if autoEnd {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("End Delay")
                                    Spacer()
                                    Text(String(format: "%.0fs", endDelay))
                                        .font(JARVISFont.monospace)
                                        .foregroundColor(Color.jarvisTextSecondary)
                                }
                                Slider(value: $endDelay, in: 1...30, step: 1)
                                Text("Seconds to keep activity after generation ends.")
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextTertiary)
                            }
                            .padding(.vertical, 4)
                        }
                    } header: {
                        SectionHeader(title: "Behavior", subtitle: "Automatic lifecycle management")
                    }
                    
                    // Platform
                    Section {
                        Toggle("Lock Screen", isOn: $lockScreen)
                        Text("Show on Lock Screen when active.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Dynamic Island", isOn: $dynamicIsland)
                        Text("Show in Dynamic Island (iPhone 14 Pro+).")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("StandBy Mode", isOn: .constant(true))
                            .disabled(true)
                        Text("Automatically adapts to StandBy (iOS 17+).")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Platforms", subtitle: "Where Live Activity appears")
                    }
                    
                    // Feedback
                    Section {
                        Toggle("Haptic Feedback", isOn: $hapticFeedback)
                        Text("Light tap when generation starts/ends.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Toggle("Sound Feedback", isOn: $soundFeedback)
                        Text("Subtle tone on start/complete.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Feedback", subtitle: "Sensory confirmation")
                    }
                    
                    // Preview
                    Section {
                        NavigationLink("Live Activity Preview") {
                            LiveActivityPreviewView()
                        }
                        
                        Button("Test Live Activity (30s)") {
                            // Start test activity
                        }
                        .foregroundColor(Color.jarvisCyan)
                    } header: {
                        SectionHeader(title: "Preview & Test", subtitle: "See how it looks")
                    }
                }
            }
            .navigationTitle("Live Activity")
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

// MARK: - Live Activity Preview

struct LiveActivityPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("liveActivity.style") private var activityStyle = "compact"
    @AppStorage("liveActivity.showOrb") private var showOrb = true
    @AppStorage("liveActivity.showTokenCount") private var showTokenCount = true
    @AppStorage("liveActivity.showTokensPerSecond") private var showTPS = true
    @AppStorage("liveActivity.showProgressBar") private var showProgressBar = true
    @State private var tokensGenerated = 1247
    @State private var tokensPerSecond = 42.3
    @State private var isGenerating = true
    @State private var progress = 0.6
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("Live Activity Preview")
                        .font(JARVISFont.title)
                        .foregroundColor(Color.jarvisTextPrimary)
                    
                    // Lock Screen Preview
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Lock Screen")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextSecondary)
                        
                        LockScreenActivityView(
                            style: activityStyle,
                            showOrb: showOrb,
                            showTokenCount: showTokenCount,
                            showTPS: showTPS,
                            showProgressBar: showProgressBar,
                            tokensGenerated: tokensGenerated,
                            tokensPerSecond: tokensPerSecond,
                            modelName: "Nemotron 3 Ultra",
                            isGenerating: isGenerating,
                            progress: progress
                        )
                    }
                    
                    // Dynamic Island Preview
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Dynamic Island")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextSecondary)
                        
                        DynamicIslandPreview(
                            tokensGenerated: tokensGenerated,
                            tokensPerSecond: tokensPerSecond,
                            isGenerating: isGenerating
                        )
                    }
                    
                    // Controls
                    VStack(spacing: 16) {
                        HStack {
                            Text("Tokens: \(tokensGenerated)")
                            Slider(value: Binding(
                                get: { Double(tokensGenerated) },
                                set: { tokensGenerated = Int($0) }
                            ), in: 0...4096, step: 1)
                        }
                        
                        HStack {
                            Text("TPS: \(String(format: "%.1f", tokensPerSecond))")
                            Slider(value: $tokensPerSecond, in: 0...100, step: 0.5)
                        }
                        
                        HStack {
                            Text("Progress: \(Int(progress * 100))%")
                            Slider(value: $progress, in: 0...1, step: 0.01)
                        }
                        
                        Toggle("Generating", isOn: $isGenerating)
                        Toggle("Show Orb", isOn: $showOrb)
                    }
                    .padding()
                    .background(Color.jarvisSurface)
                    .cornerRadius(12)
                }
                .padding()
            }
            .navigationTitle("Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

struct LockScreenActivityView: View {
    let style: String
    let showOrb: Bool
    let showTokenCount: Bool
    let showTPS: Bool
    let showProgressBar: Bool
    let tokensGenerated: Int
    let tokensPerSecond: Double
    let modelName: String
    let isGenerating: Bool
    let progress: Double
    
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.jarvisBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
                .frame(height: style == "compact" ? 80 : 140)
            
            HStack(spacing: 16) {
                if showOrb {
                    JARVISOrb(size: 40, isActive: isGenerating)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("JARVIS")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Spacer()
                        Text(isGenerating ? "Generating" : "Complete")
                            .font(JARVISFont.caption2)
                            .foregroundColor(isGenerating ? Color.jarvisCyan : Color.jarvisOnline)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background((isGenerating ? Color.jarvisCyan : Color.jarvisOnline).opacity(0.2))
                            .clipShape(Capsule())
                    }
                    
                    if style != "compact" && style != "minimal" && style != "orb-only" {
                        Text(modelName)
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    
                    if style == "detailed" {
                        HStack(spacing: 16) {
                            if showTokenCount {
                                Stat(label: "Tokens", value: "\(tokensGenerated)")
                            }
                            if showTPS {
                                Stat(label: "Tokens/s", value: String(format: "%.1f", tokensPerSecond))
                            }
                        }
                        
                        if showProgressBar {
                            ProgressView(value: progress)
                                .tint(Color.jarvisCyan)
                        }
                    } else if style == "compact" {
                        HStack(spacing: 12) {
                            if showTokenCount {
                                Text("\(tokensGenerated) tokens")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisCyan)
                            }
                            if showTPS {
                                Text(String(format: "%.1f tok/s", tokensPerSecond))
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                        }
                    }
                }
                
                Spacer()
            }
            .padding(16)
        }
    }
}

struct Stat: View {
    let label: String
    let value: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
            Text(value).font(JARVISFont.monospace).foregroundColor(Color.jarvisCyan)
        }
    }
}

struct DynamicIslandPreview: View {
    let tokensGenerated: Int
    let tokensPerSecond: Double
    let isGenerating: Bool
    
    var body: some View {
        HStack(spacing: 12) {
            // Compact leading
            VStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.jarvisCyan.opacity(0.8), Color.jarvisTeal.opacity(0.3)],
                            center: .center,
                            startRadius: 0,
                            endRadius: 8
                        )
                    )
                    .frame(width: 16, height: 16)
                Text("JARVIS")
                    .font(.system(size: 8, weight: .medium))
                    .foregroundColor(Color.jarvisTextPrimary)
            }
            .frame(width: 50)
            
            // Compact trailing
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(tokensGenerated)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.jarvisCyan)
                Text(String(format: "%.0f tok/s", tokensPerSecond))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            
            // Minimal
            Circle()
                .fill(isGenerating ? Color.jarvisCyan : Color.jarvisOnline)
                .frame(width: 6, height: 6)
                .scaleEffect(isGenerating ? 1.2 : 1.0)
                .animation(.easeInOut(duration: 1).repeatForever(autoreverses: true), value: isGenerating)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.jarvisBackground)
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(Color.jarvisGlassBorder, lineWidth: 0.5)
        )
    }
}

struct JARVISOrb: View {
    @State private var pulse = false
    @State private var rotate = false
    let size: CGFloat
    let isActive: Bool
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.jarvisCyan.opacity(isActive ? 0.6 : 0.15),
                            Color.jarvisTeal.opacity(isActive ? 0.4 : 0.1),
                            Color.clear
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
                .frame(width: size + 12, height: size + 12)
                .scaleEffect(pulse ? 1.15 : 1.0)
                .animation(
                    .easeInOut(duration: 2.0).repeatForever(autoreverses: true),
                    value: pulse
                )
            
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.jarvisCyan.opacity(isActive ? 0.9 : 0.4),
                            Color.jarvisTeal.opacity(isActive ? 0.6 : 0.2),
                            Color.jarvisSurface.opacity(0.8)
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: size / 2
                    )
                )
                .frame(width: size, height: size)
                .scaleEffect(pulse ? 1.02 : 0.98)
                .animation(
                    .easeInOut(duration: 3.0).repeatForever(autoreverses: true),
                    value: pulse
                )
        }
        .onAppear {
            pulse = true
            rotate = true
        }
    }
}

#Preview {
    LiveActivitySettingsView()
}