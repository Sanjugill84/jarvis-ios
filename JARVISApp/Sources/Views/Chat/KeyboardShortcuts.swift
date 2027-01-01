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

// MARK: - JARVISKeyboardShortcut

/// Represents a keyboard shortcut with key and modifiers.
public struct JARVISKeyboardShortcut: Hashable, Sendable {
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
        case comma = ","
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

    public struct Modifiers: OptionSet, Hashable, Sendable {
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
    public static let shared = KeyboardShortcutsManager()

    @Published public private(set) var shortcuts: ShortcutSet
    @Published public private(set) var isEnabled = true

    private var cancellables = Set<AnyCancellable>()

    public init(shortcuts: ShortcutSet? = nil) {
        self.shortcuts = shortcuts ?? .default
        setupKeyObservation()
    }

    /// Default shortcut set.
    public struct ShortcutSet: Equatable, Sendable {
        public var sendMessage: JARVISKeyboardShortcut
        public var newConversation: JARVISKeyboardShortcut
        public var toggleVoice: JARVISKeyboardShortcut
        public var toggleSearch: JARVISKeyboardShortcut
        public var newLine: JARVISKeyboardShortcut
        public var focusInput: JARVISKeyboardShortcut
        public var toggleReasoning: JARVISKeyboardShortcut
        public var togglePin: JARVISKeyboardShortcut
        public var toggleBookmark: JARVISKeyboardShortcut
        public var regenerate: JARVISKeyboardShortcut
        public var copyLast: JARVISKeyboardShortcut
        public var scrollToBottom: JARVISKeyboardShortcut
        public var scrollToTop: JARVISKeyboardShortcut
        public var nextConversation: JARVISKeyboardShortcut
        public var previousConversation: JARVISKeyboardShortcut
        public var openSettings: JARVISKeyboardShortcut
        public var openModels: JARVISKeyboardShortcut

        public static let `default` = ShortcutSet(
            sendMessage: JARVISKeyboardShortcut(.returnKey, modifiers: []),
            newConversation: JARVISKeyboardShortcut(.n, modifiers: [.command]),
            toggleVoice: JARVISKeyboardShortcut(.v, modifiers: [.command, .shift]),
            toggleSearch: JARVISKeyboardShortcut(.f, modifiers: [.command]),
            newLine: JARVISKeyboardShortcut(.returnKey, modifiers: [.shift]),
            focusInput: JARVISKeyboardShortcut(.l, modifiers: [.command]),
            toggleReasoning: JARVISKeyboardShortcut(.r, modifiers: [.command]),
            togglePin: JARVISKeyboardShortcut(.p, modifiers: [.command]),
            toggleBookmark: JARVISKeyboardShortcut(.b, modifiers: [.command]),
            regenerate: JARVISKeyboardShortcut(.g, modifiers: [.command]),
            copyLast: JARVISKeyboardShortcut(.c, modifiers: [.command, .shift]),
            scrollToBottom: JARVISKeyboardShortcut(.downArrow, modifiers: [.command]),
            scrollToTop: JARVISKeyboardShortcut(.upArrow, modifiers: [.command]),
            nextConversation: JARVISKeyboardShortcut(.rightArrow, modifiers: [.command, .shift]),
            previousConversation: JARVISKeyboardShortcut(.leftArrow, modifiers: [.command, .shift]),
            openSettings: JARVISKeyboardShortcut(.comma, modifiers: [.command]),
            openModels: JARVISKeyboardShortcut(.m, modifiers: [.command])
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
    public func matches(_ shortcut: JARVISKeyboardShortcut, key: String, modifiers: JARVISKeyboardShortcut.Modifiers) -> Bool {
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
        content.background {
            Group {
                shortcutButton(manager.shortcuts.sendMessage, key: .returnKey) { actions.onSendMessage?() }
                shortcutButton(manager.shortcuts.newConversation) { actions.onNewConversation?() }
                shortcutButton(manager.shortcuts.toggleVoice) { actions.onToggleVoice?() }
                shortcutButton(manager.shortcuts.toggleSearch) { actions.onToggleSearch?() }
                shortcutButton(manager.shortcuts.focusInput) { actions.onFocusInput?() }
                shortcutButton(manager.shortcuts.toggleReasoning) { actions.onToggleReasoning?() }
                shortcutButton(manager.shortcuts.togglePin) { actions.onTogglePin?() }
                shortcutButton(manager.shortcuts.toggleBookmark) { actions.onToggleBookmark?() }
                shortcutButton(manager.shortcuts.regenerate) { actions.onRegenerate?() }
                shortcutButton(manager.shortcuts.copyLast) { actions.onCopyLast?() }
                shortcutButton(manager.shortcuts.scrollToBottom) { actions.onScrollToBottom?() }
                shortcutButton(manager.shortcuts.scrollToTop) { actions.onScrollToTop?() }
                shortcutButton(manager.shortcuts.nextConversation) { actions.onNextConversation?() }
                shortcutButton(manager.shortcuts.previousConversation) { actions.onPreviousConversation?() }
                shortcutButton(manager.shortcuts.openSettings) { actions.onOpenSettings?() }
                shortcutButton(manager.shortcuts.openModels) { actions.onOpenModels?() }
            }
            .opacity(0)
            .frame(width: 0, height: 0)
        }
    }

    @ViewBuilder
    private func shortcutButton(_ shortcut: JARVISKeyboardShortcut, key: JARVISKeyboardShortcut.Key? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { EmptyView() }
            .keyboardShortcut(keyEquivalent(for: key ?? shortcut.key), modifiers: swiftUIModifiers(shortcut.modifiers))
    }

    private func keyEquivalent(for key: JARVISKeyboardShortcut.Key) -> KeyEquivalent {
        switch key {
        case .returnKey: return .return
        case .escape: return .escape
        case .tab: return .tab
        case .space: return .space
        case .delete: return .delete
        case .upArrow: return .upArrow
        case .downArrow: return .downArrow
        case .leftArrow: return .leftArrow
        case .rightArrow: return .rightArrow
        default:
            if let character = key.rawValue.first {
                return KeyEquivalent(character)
            }
            return .clear
        }
    }

    private func swiftUIModifiers(_ modifiers: JARVISKeyboardShortcut.Modifiers) -> EventModifiers {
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
                ChatShortcutRow(title: "Send Message", shortcut: $shortcuts.sendMessage)
                ChatShortcutRow(title: "New Line", shortcut: $shortcuts.newLine)
                ChatShortcutRow(title: "Regenerate Response", shortcut: $shortcuts.regenerate)
                ChatShortcutRow(title: "Copy Last Response", shortcut: $shortcuts.copyLast)
            }

            Section("Navigation") {
                ChatShortcutRow(title: "New Conversation", shortcut: $shortcuts.newConversation)
                ChatShortcutRow(title: "Next Conversation", shortcut: $shortcuts.nextConversation)
                ChatShortcutRow(title: "Previous Conversation", shortcut: $shortcuts.previousConversation)
                ChatShortcutRow(title: "Scroll to Bottom", shortcut: $shortcuts.scrollToBottom)
                ChatShortcutRow(title: "Scroll to Top", shortcut: $shortcuts.scrollToTop)
            }

            Section("Features") {
                ChatShortcutRow(title: "Toggle Voice", shortcut: $shortcuts.toggleVoice)
                ChatShortcutRow(title: "Toggle Search", shortcut: $shortcuts.toggleSearch)
                ChatShortcutRow(title: "Focus Input", shortcut: $shortcuts.focusInput)
                ChatShortcutRow(title: "Toggle Reasoning", shortcut: $shortcuts.toggleReasoning)
                ChatShortcutRow(title: "Toggle Pin", shortcut: $shortcuts.togglePin)
                ChatShortcutRow(title: "Toggle Bookmark", shortcut: $shortcuts.toggleBookmark)
            }

            Section("App") {
                ChatShortcutRow(title: "Open Settings", shortcut: $shortcuts.openSettings)
                ChatShortcutRow(title: "Open Models", shortcut: $shortcuts.openModels)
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

private struct ChatShortcutRow: View {
    let title: String
    @Binding var shortcut: JARVISKeyboardShortcut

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
    @Binding var shortcut: JARVISKeyboardShortcut
    @State private var isRecording = false

    var body: some View {
        Button(action: { isRecording = true }) {
            HStack(spacing: 4) {
                ForEach(shortcut.modifiers.sorted, id: \.self) { modifier in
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
    }

    private func modifierName(_ modifier: JARVISKeyboardShortcut.Modifiers) -> String {
        if modifier == .command { return "⌘" }
        if modifier == .shift { return "⇧" }
        if modifier == .option { return "⌥" }
        if modifier == .control { return "⌃" }
        return ""
    }

    private func keyName(_ key: JARVISKeyboardShortcut.Key) -> String {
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
extension JARVISKeyboardShortcut.Modifiers {
    var sorted: [JARVISKeyboardShortcut.Modifiers] {
        var result: [JARVISKeyboardShortcut.Modifiers] = []
        if contains(.control) { result.append(.control) }
        if contains(.option) { result.append(.option) }
        if contains(.shift) { result.append(.shift) }
        if contains(.command) { result.append(.command) }
        return result
    }
}
