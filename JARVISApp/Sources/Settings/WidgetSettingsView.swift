//
//  WidgetSettingsView.swift
//  JARVISApp
//
//  Widget customization: layout, themes, data sources, interactive actions.
//

import SwiftUI
import WidgetKit

/// Widget configuration and customization.
@MainActor
struct WidgetSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    
    @AppStorage("widget.enabled") private var widgetEnabled = true
    @AppStorage("widget.family") private var widgetFamily = "systemMedium"
    @AppStorage("widget.theme") private var widgetTheme = "jarvis"
    @AppStorage("widget.showModelStatus") private var showModelStatus = true
    @AppStorage("widget.showTokenUsage") private var showTokenUsage = true
    @AppStorage("widget.showQuickActions") private var showQuickActions = true
    @AppStorage("widget.showOrb") private var showOrb = true
    @AppStorage("widget.showConnectionStatus") private var showConnectionStatus = true
    @AppStorage("widget.customBackground") private var customBackground = false
    @AppStorage("widget.backgroundImage") private var backgroundImage = ""
    @AppStorage("widget.refreshInterval") private var refreshInterval = 15
    @AppStorage("widget.interactiveActions") private var interactiveActions = true
    
    let themes = [
        ("jarvis", "JARVIS Dark", Color.jarvisCyan),
        ("amber", "Amber Alert", Color.jarvisAmber),
        ("teal", "Teal Energy", Color.jarvisTeal),
        ("monochrome", "Monochrome", Color.jarvisTextSecondary),
        ("high-contrast", "High Contrast", Color.white),
        ("custom", "Custom", Color.purple)
    ]
    
    let families = [
        ("systemSmall", "Small", "2×2", "Compact status"),
        ("systemMedium", "Medium", "4×2", "Status + actions"),
        ("systemLarge", "Large", "4×4", "Full dashboard"),
        ("systemExtraLarge", "Extra Large", "8×4", "Maximum info"),
        ("accessoryRectangular", "Lock Screen Rect", "—", "Lock screen"),
        ("accessoryCircular", "Lock Screen Circ", "—", "Lock screen"),
        ("accessoryInline", "Lock Screen Line", "—", "Lock screen")
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Toggle
                Section {
                    Toggle("Enable Widgets", isOn: $widgetEnabled)
                        .font(JARVISFont.headline)
                    
                    if !widgetEnabled {
                        Text("Widgets will be removed from home/lock screen.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } header: {
                    SectionHeader(title: "Widgets", subtitle: "Home Screen and Lock Screen widgets")
                }
                
                if widgetEnabled {
                    // Widget Family
                    Section {
                        Picker("Default Widget Size", selection: $widgetFamily) {
                            ForEach(families, id: \.0) { family in
                                VStack(alignment: .leading) {
                                    Text(family.1).font(JARVISFont.caption)
                                    Text(family.3).font(JARVISFont.caption2).foregroundColor(.secondary)
                                }.tag(family.0)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        Text("Default size when adding widget. Can add multiple sizes.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Widget Size", subtitle: "Default display size")
                    }
                    
                    // Theme
                    Section {
                        Picker("Theme", selection: $widgetTheme) {
                            ForEach(themes, id: \.0) { theme in
                                HStack {
                                    Circle()
                                        .fill(theme.2)
                                        .frame(width: 12, height: 12)
                                    Text(theme.1)
                                }.tag(theme.0)
                            }
                        }
                        .pickerStyle(.menu)
                        
                        if widgetTheme == "custom" {
                            Toggle("Custom Background Image", isOn: $customBackground)
                            
                            if customBackground {
                                TextField("Image Name (Assets)", text: $backgroundImage)
                                    .textFieldStyle(.roundedBorder)
                                Text("Add image to Assets.xcassets and enter name here.")
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextTertiary)
                            }
                        }
                    } header: {
                        SectionHeader(title: "Appearance", subtitle: "Color theme and background")
                    }
                    
                    // Content Modules
                    Section {
                        Toggle("Show Model Status", isOn: $showModelStatus)
                        Toggle("Show Token Usage", isOn: $showTokenUsage)
                        Toggle("Show Tokens/Second", isOn: $showTokenUsage)
                        Toggle("Show Quick Actions", isOn: $showQuickActions)
                        Toggle("Show Animated Orb", isOn: $showOrb)
                        Toggle("Show Connection Status", isOn: $showConnectionStatus)
                    } header: {
                        SectionHeader(title: "Content Modules", subtitle: "Enable/disable widget components")
                    }
                    
                    // Quick Actions Config
                    if showQuickActions {
                        Section {
                            NavigationLink("Configure Quick Actions") {
                                QuickActionsConfigView()
                            }
                            
                            Text("Customize which actions appear in the widget.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        } header: {
                            SectionHeader(title: "Quick Actions", subtitle: "Interactive widget buttons")
                        }
                    }
                    
                    // Refresh & Performance
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Refresh Interval")
                                Spacer()
                                Text("\(refreshInterval) min")
                                    .font(JARVISFont.monospace)
                                    .foregroundColor(Color.jarvisTextSecondary)
                            }
                            Slider(value: Binding(
                                get: { Double(refreshInterval) },
                                set: { refreshInterval = Int($0) }
                            ), in: 5...60, step: 5)
                            Text("Background refresh frequency. Lower = more current, more battery.")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                        
                        Toggle("Interactive Actions", isOn: $interactiveActions)
                        Text("Enable button taps without opening app (iOS 17+).")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Button("Refresh All Widgets Now") {
                            WidgetCenter.shared.reloadAllTimelines()
                        }
                        .foregroundColor(Color.jarvisCyan)
                    } header: {
                        SectionHeader(title: "Performance", subtitle: "Refresh rate and interactivity")
                    }
                    
                    // Preview
                    Section {
                        NavigationLink("Widget Preview") {
                            WidgetPreviewView()
                        }
                        
                        NavigationLink("Widget Gallery") {
                            WidgetGalleryView()
                        }
                    } header: {
                        SectionHeader(title: "Preview", subtitle: "See how widgets look")
                    }
                }
            }
            .navigationTitle("Widget Settings")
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

// MARK: - Quick Actions Config

struct QuickActionsConfigView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("widget.action.0") private var action0 = "new_chat"
    @AppStorage("widget.action.1") private var action1 = "voice"
    @AppStorage("widget.action.2") private var action2 = "model_switch"
    @AppStorage("widget.action.3") private var action3 = "mcp_connect"
    
    let availableActions = [
        ("new_chat", "New Chat", "plus.bubble"),
        ("voice", "Voice Mode", "mic.fill"),
        ("model_switch", "Switch Model", "cpu"),
        ("mcp_connect", "MCP Connect", "server.rack"),
        ("memory", "Memory", "brain.head.profile"),
        ("settings", "Settings", "gear"),
        ("cmd_center", "Command Center", "command"),
        ("lab", "Autonomous Lab", "flask"),
        ("system", "System Control", "gearshape.2"),
        ("shortcuts", "Shortcuts", "shortcuts")
    ]
    
    var body: some View {
        Form {
            ForEach(0..<4, id: \.self) { index in
                Section("Action Slot \(index + 1)") {
                    Picker("Action", selection: bindingForIndex(index)) {
                        ForEach(availableActions, id: \.0) { action in
                            Label(action.1, systemImage: action.2).tag(action.0)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
            
            Section {
                Button("Reset to Defaults") {
                    action0 = "new_chat"
                    action1 = "voice"
                    action2 = "model_switch"
                    action3 = "mcp_connect"
                }
                .foregroundColor(Color.jarvisAmber)
            }
        }
        .navigationTitle("Quick Actions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func bindingForIndex(_ index: Int) -> Binding<String> {
        switch index {
        case 0: return $action0
        case 1: return $action1
        case 2: return $action2
        case 3: return $action3
        default: return .constant("")
        }
    }
}

// MARK: - Widget Preview

struct WidgetPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("widget.family") private var widgetFamily = "systemMedium"
    @AppStorage("widget.theme") private var widgetTheme = "jarvis"
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Widget Preview")
                    .font(JARVISFont.title)
                    .foregroundColor(Color.jarvisTextPrimary)
                
                // Simulated widget previews for each family
                ForEach(["systemSmall", "systemMedium", "systemLarge", "accessoryRectangular", "accessoryCircular"], id: \.self) { family in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(family.replacingOccurrences(of: "system", with: "").replacingOccurrences(of: "accessory", with: "Lock ").capitalized)
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTextSecondary)
                        
                        SimulatedWidgetView(family: family)
                            .frame(height: widgetHeight(for: family))
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
    
    private func widgetHeight(for family: String) -> CGFloat {
        switch family {
        case "systemSmall": return 110
        case "systemMedium": return 110
        case "systemLarge": return 220
        case "accessoryRectangular": return 80
        case "accessoryCircular": return 80
        default: return 110
        }
    }
}

struct SimulatedWidgetView: View {
    let family: String
    @AppStorage("widget.theme") private var widgetTheme = "jarvis"
    @AppStorage("widget.showOrb") private var showOrb = true
    
    var themeColor: Color {
        switch widgetTheme {
        case "amber": return .jarvisAmber
        case "teal": return .jarvisTeal
        case "monochrome": return .jarvisTextSecondary
        case "high-contrast": return .white
        default: return .jarvisCyan
        }
    }
    
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.jarvisSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
            
            VStack(spacing: 8) {
                HStack {
                    if showOrb {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [themeColor.opacity(0.8), themeColor.opacity(0.3)],
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: 12
                                )
                            )
                            .frame(width: 24, height: 24)
                    }
                    
                    Text("JARVIS")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    
                    Spacer()
                    
                    HStack(spacing: 4) {
                        Circle().fill(Color.jarvisOnline).frame(width: 6, height: 6)
                        Text("Local").font(JARVISFont.caption2).foregroundColor(Color.jarvisTextSecondary)
                    }
                }
                
                if family.contains("Medium") || family.contains("Large") {
                    HStack(spacing: 16) {
                        StatPill(label: "Model", value: "Nemotron 3 Ultra", color: themeColor)
                        StatPill(label: "Tokens/s", value: "42.3", color: themeColor)
                    }
                }
                
                if family.contains("Large") {
                    HStack(spacing: 12) {
                        ActionButton(icon: "plus.bubble", label: "Chat")
                        ActionButton(icon: "mic.fill", label: "Voice")
                        ActionButton(icon: "cpu", label: "Model")
                        ActionButton(icon: "server.rack", label: "MCP")
                    }
                }
            }
            .padding(16)
        }
    }
}

struct StatPill: View {
    let label: String
    let value: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 2) {
            Text(label).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextTertiary)
            Text(value).font(JARVISFont.monospace).foregroundColor(color)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color.opacity(0.15))
        .clipShape(Capsule())
    }
}

struct ActionButton: View {
    let icon: String
    let label: String
    
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 18, weight: .light)).foregroundColor(Color.jarvisCyan)
            Text(label).font(JARVISFont.caption2).foregroundColor(Color.jarvisTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.jarvisSurfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Widget Gallery

struct WidgetGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        List {
            Section("Home Screen") {
                ForEach(["Small", "Medium", "Large", "Extra Large"], id: \.self) { size in
                    HStack {
                        Image(systemName: "square.grid.2x2")
                            .foregroundColor(Color.jarvisCyan)
                        Text("\(size) Widget")
                    }
                }
            }
            
            Section("Lock Screen") {
                ForEach(["Rectangular", "Circular", "Inline"], id: \.self) { type in
                    HStack {
                        Image(systemName: "lock.rectangle")
                            .foregroundColor(Color.jarvisAmber)
                        Text("\(type) Widget")
                    }
                }
            }
            
            Section("StandBy Mode") {
                Text("StandBy widgets (iOS 17+)")
                    .foregroundColor(Color.jarvisTextSecondary)
            }
        }
        .navigationTitle("Widget Gallery")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

#Preview {
    WidgetSettingsView()
}