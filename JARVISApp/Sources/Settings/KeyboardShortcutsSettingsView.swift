//
//  KeyboardShortcutsSettingsView.swift
//  JARVISApp
//
//  Full keyboard shortcut customization for iPad/external keyboard support.
//

import SwiftUI

/// Comprehensive keyboard shortcuts configuration.
@MainActor
struct KeyboardShortcutsSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var appState: AppState
    
    // Global shortcuts
    @AppStorage("keyboard.shortcuts.sendMessage") private var shortcutSendMessage = "⌘↩"
    @AppStorage("keyboard.shortcuts.newConversation") private var shortcutNewConversation = "⌘N"
    @AppStorage("keyboard.shortcuts.toggleVoice") private var shortcutToggleVoice = "⌘⇧V"
    @AppStorage("keyboard.shortcuts.toggleSearch") private var shortcutToggleSearch = "⌘F"
    @AppStorage("keyboard.shortcuts.focusInput") private var shortcutFocusInput = "⌘L"
    @AppStorage("keyboard.shortcuts.toggleSidebar") private var shortcutToggleSidebar = "⌘S"
    @AppStorage("keyboard.shortcuts.showSettings") private var shortcutShowSettings = "⌘,"
    @AppStorage("keyboard.shortcuts.showMemory") private var shortcutShowMemory = "⌘M"
    @AppStorage("keyboard.shortcuts.showTools") private var shortcutShowTools = "⌘T"
    @AppStorage("keyboard.shortcuts.showModel") private var shortcutShowModel = "⌘⇧M"
    @AppStorage("keyboard.shortcuts.showMCP") private var shortcutShowMCP = "⌘⇧C"
    @AppStorage("keyboard.shortcuts.showSystem") private var shortcutShowSystem = "⌘⇧S"
    @AppStorage("keyboard.shortcuts.showLab") private var shortcutShowLab = "⌘⇧L"
    
    // Chat shortcuts
    @AppStorage("keyboard.shortcuts.copyLast") private var shortcutCopyLast = "⌘⇧C"
    @AppStorage("keyboard.shortcuts.regenerate") private var shortcutRegenerate = "⌘R"
    @AppStorage("keyboard.shortcuts.clearChat") private var shortcutClearChat = "⌘⌫"
    @AppStorage("keyboard.shortcuts.exportChat") private var shortcutExportChat = "⌘E"
    @AppStorage("keyboard.shortcuts.pinMessage") private var shortcutPinMessage = "⌘P"
    
    // Navigation shortcuts
    @AppStorage("keyboard.shortcuts.nextTab") private var shortcutNextTab = "⌘]"
    @AppStorage("keyboard.shortcuts.prevTab") private var shortcutPrevTab = "⌘["
    @AppStorage("keyboard.shortcuts.firstTab") private var shortcutFirstTab = "⌘1"
    @AppStorage("keyboard.shortcuts.lastTab") private var shortcutLastTab = "⌘9"
    @AppStorage("keyboard.shortcuts.scrollTop") private var shortcutScrollTop = "⌘↑"
    @AppStorage("keyboard.shortcuts.scrollBottom") private var shortcutScrollBottom = "⌘↓"
    
    // Voice shortcuts
    @AppStorage("keyboard.shortcuts.startListening") private var shortcutStartListening = "⌘⇧Space"
    @AppStorage("keyboard.shortcuts.stopListening") private var shortcutStopListening = "⌘⇧."
    @AppStorage("keyboard.shortcuts.cancelVoice") private var shortcutCancelVoice = "⌘."
    
    // Power user shortcuts
    @AppStorage("keyboard.shortcuts.openDebug") private var shortcutOpenDebug = "⌘⇧D"
    @AppStorage("keyboard.shortcuts.reloadModel") private var shortcutReloadModel = "⌘⇧R"
    @AppStorage("keyboard.shortcuts.togglePerformance") private var shortcutTogglePerf = "⌘⇧P"
    @AppStorage("keyboard.shortcuts.toggleLogs") private var shortcutToggleLogs = "⌘⇧L"
    
    // Custom shortcuts
    @State private var customShortcuts: [CustomShortcut] = []
    @State private var showingCustomEditor = false
    @State private var editingShortcut: CustomShortcut?
    @State private var conflicts: [String: Bool] = [:]
    
    struct CustomShortcut: Identifiable, Codable {
        let id = UUID()
        var name: String
        var keyEquivalent: String
        var modifiers: ModifierFlags
        var action: String
        var context: ShortcutContext
        var enabled: Bool = true
        
        enum ModifierFlags: Int, Codable, CaseIterable {
            case none = 0
            case command = 1
            case shift = 2
            case option = 4
            case control = 8
            case cmdShift = 3
            case cmdOption = 5
            case cmdControl = 9
            case cmdShiftOption = 7
            case all = 15
            
            var symbol: String {
                var result = ""
                if self.rawValue & 1 != 0 { result += "⌘" }
                if self.rawValue & 2 != 0 { result += "⇧" }
                if self.rawValue & 4 != 0 { result += "⌥" }
                if self.rawValue & 8 != 0 { result += "⌃" }
                return result
            }
            
            var displayName: String {
                var result = ""
                if self.rawValue & 1 != 0 { result += "Command + " }
                if self.rawValue & 2 != 0 { result += "Shift + " }
                if self.rawValue & 4 != 0 { result += "Option + " }
                if self.rawValue & 8 != 0 { result += "Control + " }
                return result.isEmpty ? "None" : String(result.dropLast(3))
            }
        }
        
        enum ShortcutContext: String, Codable, CaseIterable {
            case global = "Global"
            case chat = "Chat View"
            case voice = "Voice Mode"
            case settings = "Settings"
            case modelPicker = "Model Picker"
            case memory = "Memory View"
        }
        
        var fullKeyString: String {
            "\(modifiers.symbol)\(keyEquivalent.uppercased())"
        }
    }
    
    let availableActions = [
        // Global
        ("new_conversation", "New Conversation", "Global"),
        ("toggle_sidebar", "Toggle Sidebar", "Global"),
        ("show_settings", "Show Settings", "Global"),
        ("show_memory", "Show Memory", "Global"),
        ("show_tools", "Show Tools/MCP", "Global"),
        ("show_model", "Show Model Picker", "Global"),
        ("show_mcp", "Show MCP", "Global"),
        ("show_system", "Show System", "Global"),
        ("show_lab", "Show Autonomous Lab", "Global"),
        ("open_debug", "Open Debug Console", "Global"),
        ("reload_model", "Reload Model", "Global"),
        ("toggle_performance", "Toggle Performance Overlay", "Global"),
        ("toggle_logs", "Toggle Debug Logs", "Global"),
        
        // Chat
        ("send_message", "Send Message", "Chat"),
        ("focus_input", "Focus Input", "Chat"),
        ("toggle_search", "Toggle Search", "Chat"),
        ("copy_last", "Copy Last Response", "Chat"),
        ("regenerate", "Regenerate Response", "Chat"),
        ("clear_chat", "Clear Chat", "Chat"),
        ("export_chat", "Export Chat", "Chat"),
        ("pin_message", "Pin Message", "Chat"),
        ("scroll_top", "Scroll to Top", "Chat"),
        ("scroll_bottom", "Scroll to Bottom", "Chat"),
        
        // Voice
        ("toggle_voice", "Toggle Voice Mode", "Voice"),
        ("start_listening", "Start Listening", "Voice"),
        ("stop_listening", "Stop Listening", "Voice"),
        ("cancel_voice", "Cancel Voice", "Voice"),
        
        // Navigation
        ("next_tab", "Next Tab", "Navigation"),
        ("prev_tab", "Previous Tab", "Navigation"),
        ("first_tab", "First Tab", "Navigation"),
        ("last_tab", "Last Tab", "Navigation"),
    ]
    
    var body: some View {
        NavigationStack {
            Form {
                // Global Shortcuts
                Section {
                    ShortcutRow(title: "Send Message", shortcut: $shortcutSendMessage)
                    ShortcutRow(title: "New Conversation", shortcut: $shortcutNewConversation)
                    ShortcutRow(title: "Toggle Sidebar", shortcut: $shortcutToggleSidebar)
                    ShortcutRow(title: "Settings", shortcut: $shortcutShowSettings)
                    ShortcutRow(title: "Memory", shortcut: $shortcutShowMemory)
                    ShortcutRow(title: "Tools/MCP", shortcut: $shortcutShowTools)
                    ShortcutRow(title: "Model Picker", shortcut: $shortcutShowModel)
                    ShortcutRow(title: "MCP", shortcut: $shortcutShowMCP)
                    ShortcutRow(title: "System", shortcut: $shortcutShowSystem)
                    ShortcutRow(title: "Autonomous Lab", shortcut: $shortcutShowLab)
                } header: {
                    SectionHeader(title: "Global", subtitle: "Available from anywhere in the app")
                }
                
                // Chat Shortcuts
                Section {
                    ShortcutRow(title: "Focus Input", shortcut: $shortcutFocusInput)
                    ShortcutRow(title: "Search", shortcut: $shortcutToggleSearch)
                    ShortcutRow(title: "Copy Last Response", shortcut: $shortcutCopyLast)
                    ShortcutRow(title: "Regenerate", shortcut: $shortcutRegenerate)
                    ShortcutRow(title: "Clear Chat", shortcut: $shortcutClearChat)
                    ShortcutRow(title: "Export Chat", shortcut: $shortcutExportChat)
                    ShortcutRow(title: "Pin Message", shortcut: $shortcutPinMessage)
                    ShortcutRow(title: "Scroll to Top", shortcut: $shortcutScrollTop)
                    ShortcutRow(title: "Scroll to Bottom", shortcut: $shortcutScrollBottom)
                } header: {
                    SectionHeader(title: "Chat", subtitle: "Conversation-specific shortcuts")
                }
                
                // Voice Shortcuts
                Section {
                    ShortcutRow(title: "Toggle Voice", shortcut: $shortcutToggleVoice)
                    ShortcutRow(title: "Start Listening", shortcut: $shortcutStartListening)
                    ShortcutRow(title: "Stop Listening", shortcut: $shortcutStopListening)
                    ShortcutRow(title: "Cancel Voice", shortcut: $shortcutCancelVoice)
                } header: {
                    SectionHeader(title: "Voice", subtitle: "Voice mode control")
                }
                
                // Navigation Shortcuts
                Section {
                    ShortcutRow(title: "Next Tab", shortcut: $shortcutNextTab)
                    ShortcutRow(title: "Previous Tab", shortcut: $shortcutPrevTab)
                    ShortcutRow(title: "First Tab", shortcut: $shortcutFirstTab)
                    ShortcutRow(title: "Last Tab", shortcut: $shortcutLastTab)
                } header: {
                    SectionHeader(title: "Navigation", subtitle: "Tab and view navigation")
                }
                
                // Power User Shortcuts
                Section {
                    ShortcutRow(title: "Debug Console", shortcut: $shortcutOpenDebug)
                    ShortcutRow(title: "Reload Model", shortcut: $shortcutReloadModel)
                    ShortcutRow(title: "Performance Overlay", shortcut: $shortcutTogglePerf)
                    ShortcutRow(title: "Debug Logs", shortcut: $shortcutToggleLogs)
                } header: {
                    SectionHeader(title: "Power User", subtitle: "Developer and advanced shortcuts")
                }
                
                // Custom Shortcuts
                Section {
                    ForEach(customShortcuts) { shortcut in
                        CustomShortcutRow(shortcut: shortcut) {
                            editingShortcut = shortcut
                            showingCustomEditor = true
                        } onDelete: {
                            customShortcuts.removeAll { $0.id == shortcut.id }
                        }
                    }
                    
                    Button {
                        editingShortcut = nil
                        showingCustomEditor = true
                    } label: {
                        Label("Add Custom Shortcut", systemImage: "plus")
                    }
                    .foregroundColor(Color.jarvisCyan)
                } header: {
                    SectionHeader(title: "Custom Shortcuts", subtitle: "User-defined shortcuts")
                }
                
                // Management
                Section {
                    Button("Reset All to Defaults") {
                        resetToDefaults()
                    }
                    .foregroundColor(Color.jarvisAmber)
                    
                    Button("Export Shortcuts") {
                        // Export to file
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    Button("Import Shortcuts") {
                        // Import from file
                    }
                    .foregroundColor(Color.jarvisCyan)
                    
                    NavigationLink("Shortcut Reference") {
                        ShortcutReferenceView()
                    }
                } header: {
                    SectionHeader(title: "Management", subtitle: "Backup, restore, and reference")
                }
            }
            .navigationTitle("Keyboard Shortcuts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .sheet(isPresented: $showingCustomEditor) {
                CustomShortcutEditorView(
                    shortcut: editingShortcut,
                    onSave: { shortcut in
                        if let index = customShortcuts.firstIndex(where: { $0.id == shortcut.id }) {
                            customShortcuts[index] = shortcut
                        } else {
                            customShortcuts.append(shortcut)
                        }
                    }
                )
            }
        }
    }
    
    private func resetToDefaults() {
        shortcutSendMessage = "⌘↩"
        shortcutNewConversation = "⌘N"
        shortcutToggleVoice = "⌘⇧V"
        shortcutToggleSearch = "⌘F"
        shortcutFocusInput = "⌘L"
        shortcutToggleSidebar = "⌘S"
        shortcutShowSettings = "⌘,"
        shortcutShowMemory = "⌘M"
        shortcutShowTools = "⌘T"
        shortcutShowModel = "⌘⇧M"
        shortcutShowMCP = "⌘⇧C"
        shortcutShowSystem = "⌘⇧S"
        shortcutShowLab = "⌘⇧L"
        shortcutCopyLast = "⌘⇧C"
        shortcutRegenerate = "⌘R"
        shortcutClearChat = "⌘⌫"
        shortcutExportChat = "⌘E"
        shortcutPinMessage = "⌘P"
        shortcutNextTab = "⌘]"
        shortcutPrevTab = "⌘["
        shortcutFirstTab = "⌘1"
        shortcutLastTab = "⌘9"
        shortcutScrollTop = "⌘↑"
        shortcutScrollBottom = "⌘↓"
        shortcutStartListening = "⌘⇧Space"
        shortcutStopListening = "⌘⇧."
        shortcutCancelVoice = "⌘."
        shortcutOpenDebug = "⌘⇧D"
        shortcutReloadModel = "⌘⇧R"
        shortcutTogglePerf = "⌘⇧P"
        shortcutToggleLogs = "⌘⇧L"
    }
}

// MARK: - Shortcut Row

struct ShortcutRow: View {
    let title: String
    @Binding var shortcut: String
    @State private var showingEditor = false
    
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(shortcut)
                .font(JARVISFont.monospace)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.jarvisSurface)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )
                .onTapGesture { showingEditor = true }
        }
        .sheet(isPresented: $showingEditor) {
            ShortcutEditorView(title: title, shortcut: $shortcut)
        }
    }
}

struct ShortcutEditorView: View {
    let title: String
    @Binding var shortcut: String
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var modifiers: CustomShortcut.ModifierFlags = .command
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Current Shortcut") {
                    Text(shortcut)
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisCyan)
                }
                
                Section("New Shortcut") {
                    Picker("Modifiers", selection: $modifiers) {
                        ForEach(CustomShortcut.ModifierFlags.allCases, id: \.self) { mod in
                            Text(mod.displayName).tag(mod)
                        }
                    }
                    
                    TextField("Key", text: $key)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.allCharacters)
                    
                    Text("Preview: \(modifiers.symbol)\(key.uppercased())")
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                
                Section {
                    Button("Save") {
                        shortcut = "\(modifiers.symbol)\(key.uppercased())"
                        dismiss()
                    }
                    .disabled(key.isEmpty)
                    .foregroundColor(Color.jarvisCyan)
                }
            }
            .navigationTitle("Edit: \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Cancel") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

// MARK: - Custom Shortcut Row

struct CustomShortcutRow: View {
    let shortcut: KeyboardShortcutsSettingsView.CustomShortcut
    let onEdit: () -> Void
    let onDelete: () -> Void
    
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(shortcut.name)
                        .font(JARVISFont.headline)
                    if !shortcut.enabled {
                        Text("Disabled")
                            .font(JARVISFont.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.jarvisTextTertiary.opacity(0.2))
                            .foregroundColor(Color.jarvisTextTertiary)
                            .clipShape(Capsule())
                    }
                }
                
                Text("\(shortcut.context.rawValue) · \(shortcut.action)")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
            
            Spacer()
            
            Text(shortcut.fullKeyString)
                .font(JARVISFont.monospace)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.jarvisSurface)
                .cornerRadius(6)
            
            Menu {
                Button("Edit", action: onEdit)
                Button("Delete", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Custom Shortcut Editor

struct CustomShortcutEditorView: View {
    let shortcut: KeyboardShortcutsSettingsView.CustomShortcut?
    let onSave: (KeyboardShortcutsSettingsView.CustomShortcut) -> Void
    @Environment(\.dismiss) private var dismiss
    
    @State private var name = ""
    @State private var keyEquivalent = ""
    @State private var modifiers: KeyboardShortcutsSettingsView.CustomShortcut.ModifierFlags = .command
    @State private var action = ""
    @State private var context: KeyboardShortcutsSettingsView.CustomShortcut.ShortcutContext = .global
    @State private var enabled = true
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Shortcut Details") {
                    TextField("Name", text: $name)
                    TextField("Action ID", text: $action)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                    
                    Picker("Context", selection: $context) {
                        ForEach(KeyboardShortcutsSettingsView.CustomShortcut.ShortcutContext.allCases, id: \.self) { ctx in
                            Text(ctx.rawValue).tag(ctx)
                        }
                    }
                    
                    Toggle("Enabled", isOn: $enabled)
                }
                
                Section("Key Combination") {
                    Picker("Modifiers", selection: $modifiers) {
                        ForEach(KeyboardShortcutsSettingsView.CustomShortcut.ModifierFlags.allCases, id: \.self) { mod in
                            Text(mod.displayName).tag(mod)
                        }
                    }
                    
                    TextField("Key", text: $keyEquivalent)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.allCharacters)
                    
                    Text("Preview: \(modifiers.symbol)\(keyEquivalent.uppercased())")
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisCyan)
                }
            }
            .navigationTitle(shortcut == nil ? "New Shortcut" : "Edit Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        let newShortcut = KeyboardShortcutsSettingsView.CustomShortcut(
                            name: name,
                            keyEquivalent: keyEquivalent,
                            modifiers: modifiers,
                            action: action,
                            context: context,
                            enabled: enabled
                        )
                        onSave(newShortcut)
                        dismiss()
                    }
                    .disabled(name.isEmpty || keyEquivalent.isEmpty || action.isEmpty)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
            .onAppear {
                if let shortcut = shortcut {
                    name = shortcut.name
                    keyEquivalent = shortcut.keyEquivalent
                    modifiers = shortcut.modifiers
                    action = shortcut.action
                    context = shortcut.context
                    enabled = shortcut.enabled
                }
            }
        }
    }
}

// MARK: - Shortcut Reference

struct ShortcutReferenceView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    
    let allShortcuts: [(category: String, shortcuts: [(String, String, String)])] = [
        ("Global", [
            ("⌘↩", "Send Message", "Send current message"),
            ("⌘N", "New Conversation", "Start new chat"),
            ("⌘⇧V", "Toggle Voice", "Enable/disable voice mode"),
            ("⌘S", "Toggle Sidebar", "Show/hide sidebar"),
            ("⌘,", "Settings", "Open settings"),
            ("⌘M", "Memory", "Open memory view"),
            ("⌘T", "Tools/MCP", "Open tools panel"),
            ("⌘⇧M", "Model Picker", "Switch model"),
            ("⌘⇧C", "MCP", "Open MCP settings"),
            ("⌘⇧S", "System", "Open system control"),
            ("⌘⇧L", "Lab", "Open autonomous lab"),
        ]),
        ("Chat", [
            ("⌘L", "Focus Input", "Focus message input"),
            ("⌘F", "Search", "Search conversations"),
            ("⌘⇧C", "Copy Last", "Copy last response"),
            ("⌘R", "Regenerate", "Regenerate response"),
            ("⌘⌫", "Clear Chat", "Clear conversation"),
            ("⌘E", "Export Chat", "Export conversation"),
            ("⌘P", "Pin Message", "Pin current message"),
            ("⌘↑", "Scroll Top", "Scroll to top"),
            ("⌘↓", "Scroll Bottom", "Scroll to bottom"),
        ]),
        ("Voice", [
            ("⌘⇧Space", "Start Listening", "Begin voice input"),
            ("⌘⇧.", "Stop Listening", "End voice input"),
            ("⌘.", "Cancel Voice", "Cancel voice mode"),
        ]),
        ("Navigation", [
            ("⌘]", "Next Tab", "Next tab/view"),
            ("⌘[", "Prev Tab", "Previous tab/view"),
            ("⌘1", "First Tab", "Go to first tab"),
            ("⌘9", "Last Tab", "Go to last tab"),
        ]),
        ("Power User", [
            ("⌘⇧D", "Debug Console", "Open debug console"),
            ("⌘⇧R", "Reload Model", "Reload current model"),
            ("⌘⇧P", "Performance", "Toggle performance overlay"),
            ("⌘⇧L", "Logs", "Toggle debug logs"),
        ]),
    ]
    
    var filteredShortcuts: [(String, [(String, String, String)])] {
        if searchText.isEmpty {
            return allShortcuts
        }
        return allShortcuts.compactMap { category, shortcuts in
            let filtered = shortcuts.filter {
                $0.0.localizedCaseInsensitiveContains(searchText) ||
                $0.1.localizedCaseInsensitiveContains(searchText) ||
                $0.2.localizedCaseInsensitiveContains(searchText)
            }
            return filtered.isEmpty ? nil : (category, filtered)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredShortcuts, id: \.0) { category, shortcuts in
                    Section(category) {
                        ForEach(shortcuts, id: \.0) { shortcut in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(shortcut.0)
                                        .font(JARVISFont.monospace)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.jarvisSurface)
                                        .cornerRadius(6)
                                    Text(shortcut.1)
                                        .font(JARVISFont.headline)
                                }
                                Text(shortcut.2)
                                    .font(JARVISFont.caption2)
                                    .foregroundColor(Color.jarvisTextTertiary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search shortcuts...")
            .navigationTitle("Shortcut Reference")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

#Preview {
    KeyboardShortcutsSettingsView()
        .environmentObject(AppState.shared)
}