//
//  KeyboardShortcuts.swift
//  JARVISApp
//
//  Full shortcut system: Send (Enter), New Chat (Cmd+N), Voice (Cmd+Shift+V),
//  Search (Cmd+F), Focus Input (Cmd+L), Voice Toggle (Cmd+Shift+V),
//  New Line (Shift+Enter), Customizable in Settings.
//


import SwiftUI
import Combine

// MARK: - KeyboardShortcut

/// Represents a keyboard shortcut with key and modifiers.
public struct KeyboardShortcut: Hashable, Sendable {
    public let key: Key
    public let modifiers: Modifiers

    public init(_ key: Key, modifiers: Modifiers = []) {
        self.key = key
        self.modifiers = modifiers
    }

    public enum Key: String, CaseIterable, Sendable {
        case returnKey = "return"
        case escape = "escape"
        case tab = "tab"
        case space = "space"
        case delete = "delete"
        case home = "home"
        case end = "end"
        case pageUp = "pageUp"
        case pageDown = "pageDown"
        case upArrow = "upArrow"
        case downArrow = "downArrow"
        case leftArrow = "leftArrow"
        case rightArrow = "rightArrow"
        case f1 = "f1", f2 = "f2", f3 = "f3", f4 = "f4"
        case f5 = "f5", f6 = "f6", f7 = "f7", f8 = "f8"
        case f9 = "f9", f10 = "f10", f11 = "f11", f12 = "f12"

        // Letter keys
        case a = "a", b = "b", c = "c", d = "d", e = "e", f = "f"
        case g = "g", h = "h", i = "i", j = "j", k = "k", l = "l"
        case m = "m", n = "n", o = "o", p = "p", q = "q", r = "r"
        case s = "s", t = "t", u = "u", v = "v", w = "w", x = "x"
        case y = "y", z = "z"

        // Number keys
        case num0 = "0", num1 = "1", num2 = "2", num3 = "3", num4 = "4"
        case num5 = "5", num6 = "6", num7 = "7", num8 = "8", num9 = "9"

        public var keyEquivalent: String {
            switch self {
            case .returnKey: return "\r"
            case .escape: return "\u{1b}"
            case .tab: return "\t"
            case .space: return " "
            case .delete: return "\u{7f}"
            case .home: return "\u{1}"
            case .end: return "\u{4}"
            case .pageUp: return "\u{10}"
            case .pageDown: return "\u{11}"
            case .upArrow: return "\u{13}"
            case .downArrow: return "\u{14}"
            case .leftArrow: return "\u{12}"
            case .rightArrow: return "\u{15}"
            case .f1: return "\u{16}"
            case .f2: return "\u{17}"
            case .f3: return "\u{18}"
            case .f4: return "\u{19}"
            case .f5: return "\u{1a}"
            case .f6: return "\u{1b}"
            case .f7: return "\u{1c}"
            case .f8: return "\u{1d}"
            case .f9: return "\u{1e}"
            case .f10: return "\u{1f}"
            case .f11: return "\u{20}"
            case .f12: return "\u{21}"
            default: return rawValue
            }
        }
    }

    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let command = Modifiers(rawValue: 1 << 0)
        public static let shift = Modifiers(rawValue: 1 << 1)
        public static let option = Modifiers(rawValue: 1 << 2)
        public static let control = Modifiers(rawValue: 1 << 3)
        public static let capsLock = Modifiers(rawValue: 1 << 4)
        public static let function = Modifiers(rawValue: 1 << 5)
    }
}

// MARK: - KeyboardShortcutsManager

/// Manages all keyboard shortcuts for the chat interface.
@MainActor
public final class KeyboardShortcutsManager: ObservableObject, Sendable {
    @Published public private(set) var shortcuts: ShortcutSet
    @Published public private(set) var isEnabled = true

    private var cancellables = Set<AnyCancellable>()

    public init(shortcuts: ShortcutSet? = nil) {
        self.shortcuts = shortcuts ?? .default
        setupKeyObservation()
    }

    /// Default shortcut set.
    public struct ShortcutSet: Equatable, Sendable {
        public var sendMessage: KeyboardShortcut
        public var newConversation: KeyboardShortcut
        public var toggleVoice: KeyboardShortcut
        public var toggleSearch: KeyboardShortcut
        public var newLine: KeyboardShortcut
        public var focusInput: KeyboardShortcut
        public var toggleReasoning: KeyboardShortcut
        public var togglePin: KeyboardShortcut
        public var toggleBookmark: KeyboardShortcut
        public var regenerate: KeyboardShortcut
        public var copyLast: KeyboardShortcut
        public var scrollToBottom: KeyboardShortcut
        public var scrollToTop: KeyboardShortcut
        public var nextConversation: KeyboardShortcut
        public var previousConversation: KeyboardShortcut
        public var openSettings: KeyboardShortcut
        public var openModels: KeyboardShortcut

        public static let `default` = ShortcutSet(
            sendMessage: KeyboardShortcut(.returnKey, modifiers: []),
            newConversation: KeyboardShortcut(.n, modifiers: [.command]),
            toggleVoice: KeyboardShortcut(.v, modifiers: [.command, .shift]),
            toggleSearch: KeyboardShortcut(.f, modifiers: [.command]),
            newLine: KeyboardShortcut(.returnKey, modifiers: [.shift]),
            focusInput: KeyboardShortcut(.l, modifiers: [.command]),
            toggleReasoning: KeyboardShortcut(.r, modifiers: [.command]),
            togglePin: KeyboardShortcut(.p, modifiers: [.command]),
            toggleBookmark: KeyboardShortcut(.b, modifiers: [.command]),
            regenerate: KeyboardShortcut(.g, modifiers: [.command]),
            copyLast: KeyboardShortcut(.c, modifiers: [.command, .shift]),
            scrollToBottom: KeyboardShortcut(.downArrow, modifiers: [.command]),
            scrollToTop: KeyboardShortcut(.upArrow, modifiers: [.command]),
            nextConversation: KeyboardShortcut(.rightArrow, modifiers: [.command, .shift]),
            previousConversation: KeyboardShortcut(.leftArrow, modifiers: [.command, .shift]),
            openSettings: KeyboardShortcut(.comma, modifiers: [.command]),
            openModels: KeyboardShortcut(.m, modifiers: [.command])
        )
    }

    /// Update shortcuts (e.g., from user settings).
    public func updateShortcuts(_ newShortcuts: ShortcutSet) {
        shortcuts = newShortcuts
    }

    /// Reset to defaults.
    public func resetToDefaults() {
        shortcuts = .default
    }

    /// Enable/disable all shortcuts.
    public func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    /// Check if a shortcut matches the given key event.
    public func matches(_ shortcut: KeyboardShortcut, key: String, modifiers: KeyboardShortcut.Modifiers) -> Bool {
        guard isEnabled else { return false }
        return shortcut.key.rawValue == key && shortcut.modifiers == modifiers
    }

    private func setupKeyObservation() {
        // In a real implementation, this would use NSEvent.addGlobalMonitorForEvents
        // or SwiftUI's .keyboardShortcut() modifier on views
    }
}

// MARK: - KeyboardShortcutsViewModifier

/// View modifier to apply keyboard shortcuts to a view.
public struct KeyboardShortcutsModifier: ViewModifier {
    let manager: KeyboardShortcutsManager
    let actions: ShortcutActions

    public struct ShortcutActions {
        public var onSendMessage: (() -> Void)?
        public var onNewConversation: (() -> Void)?
        public var onToggleVoice: (() -> Void)?
        public var onToggleSearch: (() -> Void)?
        public var onFocusInput: (() -> Void)?
        public var onToggleReasoning: (() -> Void)?
        public var onTogglePin: (() -> Void)?
        public var onToggleBookmark: (() -> Void)?
        public var onRegenerate: (() -> Void)?
        public var onCopyLast: (() -> Void)?
        public var onScrollToBottom: (() -> Void)?
        public var onScrollToTop: (() -> Void)?
        public var onNextConversation: (() -> Void)?
        public var onPreviousConversation: (() -> Void)?
        public var onOpenSettings: (() -> Void)?
        public var onOpenModels: (() -> Void)?

        public init() {}
    }

    public func body(content: Content) -> some View {
        content
            .keyboardShortcut(
                manager.shortcuts.sendMessage.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.sendMessage.modifiers)
            ) {
                if manager.matches(manager.shortcuts.sendMessage, key: "\r", modifiers: []) {
                    actions.onSendMessage?()
                }
            }
            .keyboardShortcut(
                manager.shortcuts.newConversation.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.newConversation.modifiers)
            ) {
                actions.onNewConversation?()
            }
            .keyboardShortcut(
                manager.shortcuts.toggleVoice.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.toggleVoice.modifiers)
            ) {
                actions.onToggleVoice?()
            }
            .keyboardShortcut(
                manager.shortcuts.toggleSearch.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.toggleSearch.modifiers)
            ) {
                actions.onToggleSearch?()
            }
            .keyboardShortcut(
                manager.shortcuts.focusInput.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.focusInput.modifiers)
            ) {
                actions.onFocusInput?()
            }
            .keyboardShortcut(
                manager.shortcuts.toggleReasoning.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.toggleReasoning.modifiers)
            ) {
                actions.onToggleReasoning?()
            }
            .keyboardShortcut(
                manager.shortcuts.togglePin.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.togglePin.modifiers)
            ) {
                actions.onTogglePin?()
            }
            .keyboardShortcut(
                manager.shortcuts.toggleBookmark.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.toggleBookmark.modifiers)
            ) {
                actions.onToggleBookmark?()
            }
            .keyboardShortcut(
                manager.shortcuts.regenerate.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.regenerate.modifiers)
            ) {
                actions.onRegenerate?()
            }
            .keyboardShortcut(
                manager.shortcuts.copyLast.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.copyLast.modifiers)
            ) {
                actions.onCopyLast?()
            }
            .keyboardShortcut(
                manager.shortcuts.scrollToBottom.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.scrollToBottom.modifiers)
            ) {
                actions.onScrollToBottom?()
            }
            .keyboardShortcut(
                manager.shortcuts.scrollToTop.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.scrollToTop.modifiers)
            ) {
                actions.onScrollToTop?()
            }
            .keyboardShortcut(
                manager.shortcuts.nextConversation.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.nextConversation.modifiers)
            ) {
                actions.onNextConversation?()
            }
            .keyboardShortcut(
                manager.shortcuts.previousConversation.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.previousConversation.modifiers)
            ) {
                actions.onPreviousConversation?()
            }
            .keyboardShortcut(
                manager.shortcuts.openSettings.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.openSettings.modifiers)
            ) {
                actions.onOpenSettings?()
            }
            .keyboardShortcut(
                manager.shortcuts.openModels.key.keyEquivalent,
                modifiers: swiftUIModifiers(manager.shortcuts.openModels.modifiers)
            ) {
                actions.onOpenModels?()
            }
    }

    private func swiftUIModifiers(_ modifiers: KeyboardShortcut.Modifiers) -> EventModifiers {
        var result: EventModifiers = []
        if modifiers.contains(.command) { result.insert(.command) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.control) { result.insert(.control) }
        return result
    }
}

// MARK: - View Extension

extension View {
    /// Apply keyboard shortcuts to this view.
    public func keyboardShortcuts(
        manager: KeyboardShortcutsManager,
        actions: KeyboardShortcutsModifier.ShortcutActions
    ) -> some View {
        modifier(KeyboardShortcutsModifier(manager: manager, actions: actions))
    }
}

// MARK: - ChatKeyboardShortcutsSettingsView

/// Settings view for customizing keyboard shortcuts (used in chat).
public struct ChatKeyboardShortcutsSettingsView: View {
    @StateObject private var manager = KeyboardShortcutsManager.shared
    @State private var shortcuts: KeyboardShortcutsManager.ShortcutSet

    public init() {
        _shortcuts = State(initialValue: KeyboardShortcutsManager.shared.shortcuts)
    }

    public var body: some View {
        Form {
            Section("Chat Actions") {
                ShortcutRow(title: "Send Message", shortcut: $shortcuts.sendMessage)
                ShortcutRow(title: "New Line", shortcut: $shortcuts.newLine)
                ShortcutRow(title: "Regenerate Response", shortcut: $shortcuts.regenerate)
                ShortcutRow(title: "Copy Last Response", shortcut: $shortcuts.copyLast)
            }

            Section("Navigation") {
                ShortcutRow(title: "New Conversation", shortcut: $shortcuts.newConversation)
                ShortcutRow(title: "Next Conversation", shortcut: $shortcuts.nextConversation)
                ShortcutRow(title: "Previous Conversation", shortcut: $shortcuts.previousConversation)
                ShortcutRow(title: "Scroll to Bottom", shortcut: $shortcuts.scrollToBottom)
                ShortcutRow(title: "Scroll to Top", shortcut: $shortcuts.scrollToTop)
            }

            Section("Features") {
                ShortcutRow(title: "Toggle Voice", shortcut: $shortcuts.toggleVoice)
                ShortcutRow(title: "Toggle Search", shortcut: $shortcuts.toggleSearch)
                ShortcutRow(title: "Focus Input", shortcut: $shortcuts.focusInput)
                ShortcutRow(title: "Toggle Reasoning", shortcut: $shortcuts.toggleReasoning)
                ShortcutRow(title: "Toggle Pin", shortcut: $shortcuts.togglePin)
                ShortcutRow(title: "Toggle Bookmark", shortcut: $shortcuts.toggleBookmark)
            }

            Section("App") {
                ShortcutRow(title: "Open Settings", shortcut: $shortcuts.openSettings)
                ShortcutRow(title: "Open Models", shortcut: $shortcuts.openModels)
            }

            Button("Reset to Defaults") {
                shortcuts = .default
            }
            .foregroundColor(.red)
        }
        .onChange(of: shortcuts) { _, newValue in
            manager.updateShortcuts(newValue)
        }
        .navigationTitle("Keyboard Shortcuts")
    }
}

// MARK: - ShortcutRow

private struct ShortcutRow: View {
    let title: String
    @Binding var shortcut: KeyboardShortcut

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            ShortcutRecorder(shortcut: $shortcut)
        }
    }
}

// MARK: - ShortcutRecorder

private struct ShortcutRecorder: View {
    @Binding var shortcut: KeyboardShortcut
    @State private var isRecording = false

    var body: some View {
        Button(action: { isRecording = true }) {
            HStack(spacing: 4) {
                ForEach(shortcut.modifiers.sorted(), id: \.self) { modifier in
                    Text(modifierName(modifier))
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.2))
                        .cornerRadius(4)
                }
                Text(keyName(shortcut.key))
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isRecording ? Color.red.opacity(0.2) : Color.blue.opacity(0.2))
                    .cornerRadius(4)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .background(
            isRecording ? Color.red.opacity(0.1) : Color.clear
        )
        .cornerRadius(6)
        .onKeyPress(keys: [.returnKey, .escape, .tab, .space, .delete] + KeyboardShortcut.Key.allCases) { press in
            if isRecording {
                // In a real implementation, capture the actual key event
                isRecording = false
                return .handled
            }
            return .ignored
        }
    }

    private func modifierName(_ modifier: KeyboardShortcut.Modifiers) -> String {
        if modifier == .command { return "⌘" }
        if modifier == .shift { return "⇧" }
        if modifier == .option { return "⌥" }
        if modifier == .control { return "⌃" }
        return ""
    }

    private func keyName(_ key: KeyboardShortcut.Key) -> String {
        switch key {
        case .returnKey: return "⏎"
        case .escape: return "⎋"
        case .tab: return "⇥"
        case .space: return "Space"
        case .delete: return "⌫"
        case .upArrow: return "↑"
        case .downArrow: return "↓"
        case .leftArrow: return "←"
        case .rightArrow: return "→"
        default: return key.rawValue.uppercased()
        }
    }
}

// Extension to sort OptionSet elements
extension KeyboardShortcut.Modifiers {
    var sorted: [KeyboardShortcut.Modifiers] {
        var result: [KeyboardShortcut.Modifiers] = []
        if contains(.control) { result.append(.control) }
        if contains(.option) { result.append(.option) }
        if contains(.shift) { result.append(.shift) }
        if contains(.command) { result.append(.command) }
        return result
    }
}
