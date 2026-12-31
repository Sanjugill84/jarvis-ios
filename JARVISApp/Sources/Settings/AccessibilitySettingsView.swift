//
//  AccessibilitySettingsView.swift
//  JARVISApp
//
//  Accessibility: VoiceOver, Dynamic Type, Reduce Motion, High Contrast, etc.
//

import SwiftUI

/// Comprehensive accessibility settings.
@MainActor
struct AccessibilitySettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var systemReduceMotion
    @Environment(\.accessibilityReduceTransparency) var systemReduceTransparency
    @Environment(\.accessibilityDifferentiateWithoutColor) var systemDifferentiateWithoutColor
    @Environment(\.colorScheme) var colorScheme
    
    @AppStorage("accessibility.dynamicTypeEnabled") private var dynamicTypeEnabled = true
    @AppStorage("accessibility.reduceMotionEnabled") private var reduceMotionEnabled = true
    @AppStorage("accessibility.voiceOverOptimized") private var voiceOverOptimized = true
    @AppStorage("accessibility.highContrast") private var highContrastEnabled = false
    @AppStorage("accessibility.differentiateWithoutColor") private var differentiateWithoutColor = false
    @AppStorage("accessibility.reduceTransparency") private var reduceTransparencyEnabled = false
    @AppStorage("accessibility.boldText") private var boldTextEnabled = false
    @AppStorage("accessibility.buttonShapes") private var buttonShapesEnabled = false
    @AppStorage("accessibility.onOffLabels") private var onOffLabelsEnabled = false
    @AppStorage("accessibility.largerText") private var largerTextEnabled = false
    @AppStorage("accessibility.autoSpeakResponses") private var autoSpeakResponses = false
    @AppStorage("accessibility.speakOnTap") private var speakOnTap = false
    @AppStorage("accessibility.hapticFeedback") private var hapticFeedbackEnabled = true
    @AppStorage("accessibility.soundEffects") private var soundEffectsEnabled = true
    @AppStorage("accessibility.announceNotifications") private var announceNotifications = false
    @AppStorage("accessibility.customRotorEnabled") private var customRotorEnabled = true
    @AppStorage("accessibility.focusTracking") private var focusTracking = true
    
    // VoiceOver specific
    @AppStorage("accessibility.verbosity") private var verbosity = "medium"
    @AppStorage("accessibility.punctuation") private var punctuation = "some"
    @AppStorage("accessibility.typingFeedback") private var typingFeedback = "characters"
    @AppStorage("accessibility.speechRate") private var speechRate = 0.5
    @AppStorage("accessibility.speechPitch") private var speechPitch = 1.0
    @AppStorage("accessibility.speechVolume") private var speechVolume = 1.0
    
    var body: some View {
        NavigationStack {
            Form {
                // System Integration
                Section {
                    Toggle("Follow System Dynamic Type", isOn: $dynamicTypeEnabled)
                    Text("Respect system text size setting. Current: \(dynamicTypeSizeDescription)")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Follow System Reduce Motion", isOn: $reduceMotionEnabled)
                    Text("Reduce animations when system setting enabled.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Follow System Reduce Transparency", isOn: $reduceTransparencyEnabled)
                    Text("Reduce transparency effects when system setting enabled.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "System Integration", subtitle: "Sync with iOS accessibility settings")
                }
                
                // Visual
                Section {
                    Toggle("High Contrast", isOn: $highContrastEnabled)
                    Text("Increase color contrast for better visibility.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Differentiate Without Color", isOn: $differentiateWithoutColor)
                    Text("Use shapes and text instead of color alone.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Bold Text", isOn: $boldTextEnabled)
                    Toggle("Button Shapes", isOn: $buttonShapesEnabled)
                    Toggle("On/Off Labels", isOn: $onOffLabelsEnabled)
                    Toggle("Larger Text", isOn: $largerTextEnabled)
                    
                    Text("App restart required for some visual changes.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Visual", subtitle: "Display and contrast options")
                }
                
                // VoiceOver
                Section {
                    Toggle("VoiceOver Optimized", isOn: $voiceOverOptimized)
                    Text("Optimize UI structure for VoiceOver navigation.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    NavigationLink("VoiceOver Labels") {
                        VoiceOverLabelsConfigView()
                    }
                    
                    NavigationLink("Custom Rotors") {
                        CustomRotorsConfigView()
                    }
                    
                    Picker("Verbosity", selection: $verbosity) {
                        Text("Minimal").tag("minimal")
                        Text("Medium").tag("medium")
                        Text("Verbose").tag("verbose")
                    }
                    
                    Picker("Punctuation", selection: $punctuation) {
                        Text("None").tag("none")
                        Text("Some").tag("some")
                        Text("All").tag("all")
                    }
                    
                    Picker("Typing Feedback", selection: $typingFeedback) {
                        Text("Nothing").tag("nothing")
                        Text("Characters").tag("characters")
                        Text("Words").tag("words")
                        Text("Characters & Words").tag("both")
                    }
                } header: {
                    SectionHeader(title: "VoiceOver", subtitle: "Screen reader optimization")
                }
                
                // Speech
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Speech Rate")
                            Spacer()
                            Text(String(format: "%.1f", speechRate))
                                .font(JARVISFont.monoBodyBody)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $speechRate, in: 0.1...1.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Speech Pitch")
                            Spacer()
                            Text(String(format: "%.1f", speechPitch))
                                .font(JARVISFont.monoBodyBody)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $speechPitch, in: 0.5...2.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Speech Volume")
                            Spacer()
                            Text("\(Int(speechVolume * 100))%")
                                .font(JARVISFont.monoBodyBody)
                                .foregroundColor(Color.jarvisTextSecondary)
                        }
                        Slider(value: $speechVolume, in: 0.0...1.0, step: 0.05)
                    }
                    .padding(.vertical, 4)
                    
                    Button("Test Speech") {
                        // Test speech with current settings
                    }
                    .foregroundColor(Color.jarvisCyan)
                } header: {
                    SectionHeader(title: "Speech Output", subtitle: "TTS voice configuration")
                }
                
                // Interaction
                Section {
                    Toggle("Auto-Speak Responses", isOn: $autoSpeakResponses)
                    Text("Automatically read JARVIS responses aloud.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Speak on Tap", isOn: $speakOnTap)
                    Text("Speak element label when tapped.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Haptic Feedback", isOn: $hapticFeedbackEnabled)
                    Toggle("Sound Effects", isOn: $soundEffectsEnabled)
                    
                    Toggle("Announce Notifications", isOn: $announceNotifications)
                    Text("Read notifications aloud when received.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    Toggle("Focus Tracking", isOn: $focusTracking)
                    Text("Track VoiceOver focus for better context.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Interaction", subtitle: "Touch, haptics, and audio feedback")
                }
                
                // Motion & Animation
                Section {
                    Toggle("Reduce Motion", isOn: $reduceMotionEnabled)
                    
                    if reduceMotionEnabled {
                        Text("Disables: orb animation, transitions, loading spinners, progress animations")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                    
                    Toggle("Crossfade Transitions", isOn: .constant(true)).disabled(true)
                    Text("Crossfade enabled when reduce motion is OFF.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "Motion", subtitle: "Animation and transition control")
                }
                
                // Navigation
                Section {
                    Toggle("Custom Rotor", isOn: $customRotorEnabled)
                    Text("Add custom VoiceOver rotor for conversations, models, tools.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    
                    NavigationLink("Keyboard Navigation") {
                        KeyboardNavigationView()
                    }
                    
                    NavigationLink("Switch Control") {
                        SwitchControlView()
                    }
                    
                    NavigationLink("Voice Control") {
                        VoiceControlView()
                    }
                } header: {
                    SectionHeader(title: "Navigation", subtitle: "Alternative input methods")
                }
                
                // Testing
                Section {
                    Button("Audit Accessibility") {
                        // Run accessibility audit
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Simulate VoiceOver") {
                        // Show VoiceOver simulation
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Test with Larger Text") {
                        // Preview with max Dynamic Type
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    NavigationLink("Accessibility Inspector") {
                        AccessibilityInspectorView()
                    }
                } header: {
                    SectionHeader(title: "Testing", subtitle: "Verify accessibility compliance")
                }
            }
            .navigationTitle("Accessibility")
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
    
    private var dynamicTypeSizeDescription: String {
        switch dynamicTypeSize {
        case .xSmall: return "Extra Small"
        case .small: return "Small"
        case .medium: return "Medium (Default)"
        case .large: return "Large"
        case .xLarge: return "Extra Large"
        case .xxLarge: return "2X Large"
        case .xxxLarge: return "3X Large"
        case .accessibility1: return "Accessibility 1"
        case .accessibility2: return "Accessibility 2"
        case .accessibility3: return "Accessibility 3"
        case .accessibility4: return "Accessibility 4"
        case .accessibility5: return "Accessibility 5"
        @unknown default: return "Unknown"
        }
    }
}

// MARK: - VoiceOver Labels Config

struct VoiceOverLabelsConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var labels: [VoiceOverLabel] = [
        VoiceOverLabel(element: "Chat Input", label: "Message input field", hint: "Double tap to edit", enabled: true),
        VoiceOverLabel(element: "Send Button", label: "Send message", hint: "Double tap to send", enabled: true),
        VoiceOverLabel(element: "Voice Button", label: "Toggle voice mode", hint: "Double tap to start listening", enabled: true),
        VoiceOverLabel(element: "Model Selector", label: "Current model Nemotron 3 Ultra", hint: "Double tap to change model", enabled: true),
        VoiceOverLabel(element: "MCP Status", label: "MCP connected", hint: "Double tap for details", enabled: true),
        VoiceOverLabel(element: "Orb", label: "JARVIS status indicator", hint: "Animating when active", enabled: true),
    ]
    
    var body: some View {
        List {
            ForEach($labels) { $label in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(label.element)
                            .font(JARVISFont.headline)
                        Spacer()
                        Toggle("", isOn: $label.enabled)
                            .labelsHidden()
                    }
                    
                    TextField("Label", text: $label.label)
                        .textFieldStyle(.roundedBorder)
                    
                    TextField("Hint", text: $label.hint)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("VoiceOver Labels")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct VoiceOverLabel: Identifiable {
    let id = UUID()
    let element: String
    var label: String
    var hint: String
    var enabled: Bool
}

// MARK: - Custom Rotors Config

struct CustomRotorsConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rotors: [CustomRotor] = [
        CustomRotor(name: "Conversations", items: "Conversation list", enabled: true),
        CustomRotor(name: "Models", items: "Available models", enabled: true),
        CustomRotor(name: "Tools", items: "MCP tools", enabled: true),
        CustomRotor(name: "Messages", items: "Current conversation messages", enabled: true),
        CustomRotor(name: "Memory", items: "Memory entries", enabled: false),
    ]
    
    var body: some View {
        List {
            ForEach($rotors) { $rotor in
                Toggle(rotor.name, isOn: $rotor.enabled)
            }
        }
        .navigationTitle("Custom Rotors")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct CustomRotor: Identifiable {
    let id = UUID()
    let name: String
    let items: String
    var enabled: Bool
}

// MARK: - Keyboard Navigation

struct KeyboardNavigationView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accessibility.keyboardNavigation") private var keyboardNavEnabled = true
    @AppStorage("accessibility.fullKeyboardAccess") private var fullKeyboardAccess = true
    @AppStorage("accessibility.tabNavigation") private var tabNavigation = true
    
    var body: some View {
        Form {
            Section {
                Toggle("Enable Keyboard Navigation", isOn: $keyboardNavEnabled)
                Toggle("Full Keyboard Access", isOn: $fullKeyboardAccess)
                Toggle("Tab Navigation", isOn: $tabNavigation)
            }
            
            Section("Shortcuts") {
                AccessibilityShortcutRow(key: "Tab", action: "Next Element")
                AccessibilityShortcutRow(key: "Shift+Tab", action: "Previous Element")
                AccessibilityShortcutRow(key: "Space", action: "Activate")
                AccessibilityShortcutRow(key: "Enter", action: "Confirm")
                AccessibilityShortcutRow(key: "Esc", action: "Dismiss/Cancel")
                AccessibilityShortcutRow(key: "⌘+Tab", action: "App Switcher")
                AccessibilityShortcutRow(key: "Arrow Keys", action: "Navigate Lists")
            }
        }
        .navigationTitle("Keyboard Navigation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct AccessibilityShortcutRow: View {
    let key: String
    let action: String
    
    var body: some View {
        HStack {
            Text(key)
                .font(JARVISFont.monoBodyBody)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.jarvisSurface)
                .cornerRadius(6)
            Text(action)
                .foregroundColor(Color.jarvisTextSecondary)
        }
    }
}

// MARK: - Switch Control

struct SwitchControlView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var autoScanning = true
    @State private var scanRate = 1.0
    
    var body: some View {
        Form {
            Section {
                Toggle("Auto Scanning", isOn: $autoScanning)
                
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Scan Rate")
                        Spacer()
                        Text(String(format: "%.1fs", scanRate))
                            .font(JARVISFont.monoBodyBody)
                    }
                    Slider(value: $scanRate, in: 0.5...5.0, step: 0.1)
                }
                .padding(.vertical, 4)
            }
            
            Section("Recipes") {
                Text("Custom Switch Control recipes for JARVIS actions")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .navigationTitle("Switch Control")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - Voice Control

struct VoiceControlView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var customCommands: [VoiceCommand] = [
        VoiceCommand(phrase: "New Chat", action: "new_chat"),
        VoiceCommand(phrase: "Send Message", action: "send_message"),
        VoiceCommand(phrase: "Switch Model", action: "switch_model"),
        VoiceCommand(phrase: "Voice Mode", action: "toggle_voice"),
    ]
    
    var body: some View {
        Form {
            Section("Custom Commands") {
                ForEach($customCommands) { $cmd in
                    HStack {
                        TextField("Phrase", text: $cmd.phrase)
                        Spacer()
                        Text(cmd.action)
                            .font(JARVISFont.monoBodyBody)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                }
            }
            
            Section {
                Text("Configure in Settings → Accessibility → Voice Control")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .navigationTitle("Voice Control")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct VoiceCommand: Identifiable {
    let id = UUID()
    var phrase: String
    let action: String
}

// MARK: - Accessibility Inspector

struct AccessibilityInspectorView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Accessibility Inspector")
            .navigationTitle("Inspector")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

// MARK: - SectionHeader

struct SectionHeader: View {
    let title: String
    let subtitle: String?
    
    init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(JARVISFont.caption2.weight(.medium))
                .foregroundColor(Color.jarvisTextSecondary)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
    }
}

#Preview {
    AccessibilitySettingsView()
}