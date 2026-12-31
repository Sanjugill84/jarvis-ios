//
//  ShortcutsSettingsView.swift
//  JARVISApp
//
//  App Shortcuts (Siri/Shortcuts app) configuration and custom shortcut builder.
//

import SwiftUI
import AppIntents

/// App Shortcuts configuration for Siri and Shortcuts app integration.
@MainActor
struct ShortcutsSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    
    @AppStorage("shortcuts.enabled") private var shortcutsEnabled = true
    @AppStorage("shortcuts.voiceTrigger") private var voiceTrigger = "Hey JARVIS"
    @AppStorage("shortcuts.showInSiri") private var showInSiri = true
    @AppStorage("shortcuts.showInSearch") private var showInSearch = true
    @AppStorage("shortcuts.showInShortcutsApp") private var showInShortcutsApp = true
    @AppStorage("shortcuts.allowBackground") private var allowBackground = true
    @AppStorage("shortcuts.confirmBeforeRun") private var confirmBeforeRun = false
    
    var body: some View {
        NavigationStack {
            Form {
                // Master Toggle
                Section {
                    Toggle("Enable App Shortcuts", isOn: $shortcutsEnabled)
                        .font(JARVISFont.headline)
                    
                    Text("Integrate with Siri, Shortcuts app, Spotlight, and Action Button.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                } header: {
                    SectionHeader(title: "App Shortcuts", subtitle: "Siri & Shortcuts app integration")
                }
                
                if shortcutsEnabled {
                    // Voice Trigger
                    Section {
                        TextField("Voice Trigger Phrase", text: $voiceTrigger)
                            .textFieldStyle(.roundedBorder)
                        Text("Say '\(voiceTrigger)' followed by command. E.g., '\(voiceTrigger), new chat'")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        Button("Test with Siri") {
                            // Open Siri with test phrase
                        }
                        .foregroundColor(Color.jarvisCyan)
                    } header: {
                        SectionHeader(title: "Voice Trigger", subtitle: "Custom Siri invocation phrase")
                    }
                    
                    // Visibility
                    Section {
                        Toggle("Show in Siri", isOn: $showInSiri)
                        Toggle("Show in Spotlight Search", isOn: $showInSearch)
                        Toggle("Show in Shortcuts App", isOn: $showInShortcutsApp)
                        Toggle("Allow Background Execution", isOn: $allowBackground)
                        Toggle("Confirm Before Running", isOn: $confirmBeforeRun)
                    } header: {
                        SectionHeader(title: "Visibility & Behavior", subtitle: "Where shortcuts appear and how they run")
                    }
                    
                    // Built-in Shortcuts
                    Section {
                        ForEach(BuiltInShortcut.allCases, id: \.self) { shortcut in
                            NavigationLink(shortcut.displayName) {
                                ShortcutDetailView(shortcut: shortcut)
                            }
                        }
                    } header: {
                        SectionHeader(title: "Built-in Shortcuts", subtitle: "Pre-configured JARVIS actions")
                    }
                    
                    // Custom Shortcuts
                    Section {
                        NavigationLink("Create Custom Shortcut") {
                            CustomShortcutBuilderView()
                        }
                        
                        NavigationLink("Manage Custom Shortcuts") {
                            CustomShortcutsListView()
                        }
                        
                        Text("Build shortcuts combining multiple JARVIS actions with parameters.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } header: {
                        SectionHeader(title: "Custom Shortcuts", subtitle: "Build your own workflows")
                    }
                    
                    // Action Button Integration
                    Section {
                        Toggle("Action Button Support", isOn: .constant(true))
                            .disabled(true)
                        Text("Assign JARVIS shortcuts to iPhone 15 Pro+ Action Button in Settings → Action Button.")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        
                        NavigationLink("Action Button Shortcuts") {
                            ActionButtonShortcutsView()
                        }
                    } header: {
                        SectionHeader(title: "Action Button", subtitle: "iPhone 15 Pro/16 Pro hardware button")
                    }
                    
                    // Sync & Backup
                    Section {
                        Button("Sync Shortcuts with iCloud") {
                            // Sync shortcuts
                        }
                        .foregroundColor(Color.jarvisCyan)
                        
                        Button("Export All Shortcuts") {
                            // Export .shortcuts file
                        }
                        .foregroundColor(Color.jarvisCyan)
                        
                        Button("Import Shortcuts") {
                            // Import .shortcuts file
                        }
                        .foregroundColor(Color.jarvisCyan)
                    } header: {
                        SectionHeader(title: "Sync & Backup", subtitle: "Cross-device shortcut management")
                    }
                }
            }
            .navigationTitle("App Shortcuts")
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

// MARK: - Built-in Shortcuts

enum BuiltInShortcut: String, CaseIterable {
    case newChat = "new_chat"
    case voiceMode = "voice_mode"
    case sendMessage = "send_message"
    case switchModel = "switch_model"
    case connectMCP = "connect_mcp"
    case runMemory = "run_memory"
    case systemControl = "system_control"
    case autonomousLab = "autonomous_lab"
    case quickQuestion = "quick_question"
    case summarize = "summarize"
    case codeReview = "code_review"
    case research = "research"
    
    var displayName: String {
        switch self {
        case .newChat: return "New Chat"
        case .voiceMode: return "Toggle Voice Mode"
        case .sendMessage: return "Send Message"
        case .switchModel: return "Switch Model"
        case .connectMCP: return "Connect MCP"
        case .runMemory: return "Query Memory"
        case .systemControl: return "System Control"
        case .autonomousLab: return "Run Lab Mission"
        case .quickQuestion: return "Quick Question"
        case .summarize: return "Summarize Text"
        case .codeReview: return "Code Review"
        case .research: return "Research Topic"
        }
    }
    
    var description: String {
        switch self {
        case .newChat: return "Start a new conversation with JARVIS"
        case .voiceMode: return "Enable/disable voice input and output"
        case .sendMessage: return "Send a message to the current conversation"
        case .switchModel: return "Change the active LLM model"
        case .connectMCP: return "Connect to JARVIS MCP server"
        case .runMemory: return "Search and query conversation memory"
        case .systemControl: return "Control system functions (brightness, volume, etc.)"
        case .autonomousLab: return "Execute an autonomous research mission"
        case .quickQuestion: return "Ask a quick question without opening app"
        case .summarize: return "Summarize clipboard or selected text"
        case .codeReview: return "Review code from clipboard or file"
        case .research: return "Start a deep research mission"
        }
    }
    
    var intentName: String {
        "JARVIS\(rawValue.capitalized)Intent"
    }
    
    var parameters: [String] {
        switch self {
        case .sendMessage: return ["message", "conversation"]
        case .switchModel: return ["model_id"]
        case .quickQuestion: return ["question"]
        case .summarize: return ["text", "length"]
        case .codeReview: return ["code", "focus"]
        case .research: return ["topic", "depth"]
        default: return []
        }
    }
}

struct ShortcutDetailView: View {
    let shortcut: BuiltInShortcut
    @Environment(\.dismiss) private var dismiss
    @State private var isEnabled = true
    @State private var customPhrase = ""
    
    var body: some View {
        Form {
            Section {
                Toggle("Enabled", isOn: $isEnabled)
                Text(shortcut.description)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            
            Section("Parameters") {
                if shortcut.parameters.isEmpty {
                    Text("No parameters")
                        .foregroundColor(Color.jarvisTextTertiary)
                } else {
                    ForEach(shortcut.parameters, id: \.self) { param in
                        HStack {
                            Text(param)
                                .font(JARVISFont.monospace)
                                .foregroundColor(Color.jarvisCyan)
                            Spacer()
                            Text("Required")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisAmber)
                        }
                    }
                }
            }
            
            Section("Custom Voice Phrase") {
                TextField("Custom Siri phrase (optional)", text: $customPhrase)
                    .textFieldStyle(.roundedBorder)
                Text("Override default invocation. Leave empty for default.")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
            
            Section {
                Button("Add to Siri") {
                    // Present INUIAddVoiceShortcutViewController
                }
                .foregroundColor(Color.jarvisCyan)
                
                Button("Create Shortcut in App") {
                    // Open Shortcuts app with pre-filled action
                }
                .foregroundColor(Color.jarvisCyan)
            }
        }
        .navigationTitle(shortcut.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

// MARK: - Custom Shortcut Builder

struct CustomShortcutBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var actions: [ShortcutAction] = []
    @State private var showingActionPicker = false
    
    struct ShortcutAction: Identifiable {
        let id = UUID()
        let type: ActionType
        var parameters: [String: String] = [:]
        
        enum ActionType: String, CaseIterable {
            case sendMessage = "Send Message"
            case loadModel = "Load Model"
            case startVoice = "Start Voice"
            case stopVoice = "Stop Voice"
            case connectMCP = "Connect MCP"
            case runTool = "Run MCP Tool"
            case queryMemory = "Query Memory"
            case startLab = "Start Lab Mission"
            case systemCmd = "System Command"
            case wait = "Wait"
            case conditional = "If/Else"
            
            var icon: String {
                switch self {
                case .sendMessage: return "bubble.left.and.bubble.right"
                case .loadModel: return "cpu"
                case .startVoice: return "mic.fill"
                case .stopVoice: return "mic.slash.fill"
                case .connectMCP: return "server.rack"
                case .runTool: return "wrench.and.screwdriver"
                case .queryMemory: return "brain.head.profile"
                case .startLab: return "flask"
                case .systemCmd: return "terminal"
                case .wait: return "clock"
                case .conditional: return "arrow.triangle.branch"
                }
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Shortcut Info") {
                    TextField("Name", text: $name)
                    TextField("Description", text: $description, axis: .vertical)
                }
                
                Section("Actions") {
                    if actions.isEmpty {
                        Text("No actions added. Tap + to add.")
                            .foregroundColor(Color.jarvisTextTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding()
                    } else {
                        ForEach(actions) { action in
                            HStack {
                                Image(systemName: action.type.icon)
                                    .foregroundColor(Color.jarvisCyan)
                                Text(action.type.rawValue)
                                    .font(JARVISFont.body)
                                Spacer()
                                Image(systemName: "line.3.horizontal")
                                    .foregroundColor(Color.jarvisTextTertiary)
                            }
                            .padding(.vertical, 4)
                        }
                        .onMove { indices, newOffset in
                            actions.move(fromOffsets: indices, toOffset: newOffset)
                        }
                        .onDelete { indexSet in
                            actions.remove(atOffsets: indexSet)
                        }
                    }
                    
                    Button {
                        showingActionPicker = true
                    } label: {
                        Label("Add Action", systemImage: "plus")
                    }
                    .foregroundColor(Color.jarvisCyan)
                }
            }
            .navigationTitle("New Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        // Save custom shortcut
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    EditButton()
                }
            }
            .sheet(isPresented: $showingActionPicker) {
                ActionPickerView { actionType in
                    actions.append(ShortcutAction(type: actionType))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

struct ActionPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let onSelect: (CustomShortcutBuilderView.ShortcutAction.ActionType) -> Void
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(CustomShortcutBuilderView.ShortcutAction.ActionType.allCases, id: \.self) { action in
                    Button {
                        onSelect(action)
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: action.icon)
                                .foregroundColor(Color.jarvisCyan)
                                .frame(width: 24)
                            Text(action.rawValue)
                                .foregroundColor(Color.jarvisTextPrimary)
                        }
                    }
                }
            }
            .navigationTitle("Add Action")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Cancel") { dismiss() } } }
            .scrollContentBackground(.hidden)
            .background(Color.jarvisBackground)
        }
    }
}

// MARK: - Custom Shortcuts List

struct CustomShortcutsListView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shortcuts: [CustomShortcut] = []
    
    struct CustomShortcut: Identifiable {
        let id = UUID()
        let name: String
        let actionCount: Int
        let lastModified: Date
    }
    
    var body: some View {
        List {
            if shortcuts.isEmpty {
                Text("No custom shortcuts yet.")
                    .foregroundColor(Color.jarvisTextTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            } else {
                ForEach(shortcuts) { shortcut in
                    NavigationLink {
                        CustomShortcutEditorView(shortcut: shortcut)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(shortcut.name)
                                .font(JARVISFont.headline)
                            Text("\(shortcut.actionCount) actions · Updated \(shortcut.lastModified.formatted(date: .abbreviated, time: .shortened))")
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete { _ in }
            }
            
            Section {
                NavigationLink("Create New Shortcut") {
                    CustomShortcutBuilderView()
                }
            }
        }
        .navigationTitle("Custom Shortcuts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

struct CustomShortcutEditorView: View {
    let shortcut: CustomShortcutsListView.CustomShortcut
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        Text("Edit: \(shortcut.name)")
            .navigationTitle("Edit Shortcut")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
    }
}

// MARK: - Action Button Shortcuts

struct ActionButtonShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var singlePress = "voice_mode"
    @State private var doublePress = "new_chat"
    @State private var longPress = "quick_question"
    
    let shortcutOptions = [
        ("voice_mode", "Toggle Voice Mode"),
        ("new_chat", "New Chat"),
        ("quick_question", "Quick Question"),
        ("send_message", "Send Message"),
        ("switch_model", "Switch Model"),
        ("run_memory", "Query Memory"),
        ("system_control", "System Control"),
        ("autonomous_lab", "Run Lab Mission"),
        ("none", "None")
    ]
    
    var body: some View {
        Form {
            Section {
                Picker("Single Press", selection: $singlePress) {
                    ForEach(shortcutOptions, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("Double Press", selection: $doublePress) {
                    ForEach(shortcutOptions, id: \.0) { Text($0.1).tag($0.0) }
                }
                Picker("Long Press", selection: $longPress) {
                    ForEach(shortcutOptions, id: \.0) { Text($0.1).tag($0.0) }
                }
            } header: {
                SectionHeader(title: "Action Button Mapping", subtitle: "iPhone 15 Pro / 16 Pro only")
            }
            
            Section {
                Text("Configure in Settings → Action Button → Shortcut")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .navigationTitle("Action Button")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { dismiss() } } }
        .scrollContentBackground(.hidden)
        .background(Color.jarvisBackground)
    }
}

#Preview {
    ShortcutsSettingsView()
}