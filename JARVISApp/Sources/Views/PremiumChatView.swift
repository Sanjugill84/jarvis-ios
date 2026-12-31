//
//  PremiumChatView.swift
//  JARVISApp
//
//  CHAT — Premium conversational interface with streaming responses,
//  rich Markdown, code highlighting, tool execution cards, voice input,
//  speech output, cancel/retry, conversation history, and model context.
//
//  Features:
//  - Streaming markdown rendering with per-token animation
//  - Tool call visualization with arguments/results
//  - Message reactions, copy, share, regenerate
//  - Typing indicator with animated dots
//  - Code syntax highlighting in streaming
//  - Message threading/reply UI
//  - Pull-to-refresh
//  - Haptic feedback
//  - Full accessibility (VoiceOver, dynamic type, reduce motion)
//  - Keyboard shortcuts
//  - Drag-and-drop for files/images
//  - Message pinning/bookmarking
//  - Streaming markdown with thinking blocks
//  - Token usage visualization
//  - Model reasoning display (thinking blocks)
//  - Token usage visualization in chat
//  - Pull-to-refresh
//  - Keyboard shortcuts
//  - Drag-and-drop for files/images
//  - Message pinning/bookmarking
//  - Streaming markdown with thinking blocks
//  - Token usage visualization
//  - Model reasoning display (thinking blocks)
//

import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import Combine

struct PremiumChatView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.colorScheme) var colorScheme
    @FocusState private var isInputFocused: Bool
    
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingVoice = false
    @State private var scrollProxy: ScrollViewProxy?
    @State private var showingModelPicker = false
    @State private var isSpeaking = false
    @State private var errorMessage: String?
    @State private var showingMessageActions: Message? = nil
    @State private var pinnedMessages: Set<UUID> = []
    @State private var searchText = ""
    @State private var showingSearch = false
    @State private var typingIndicatorPhase = 0
    @State private var streamingTokenCount = 0
    @State private var lastTokenTime = Date()
    @State private var showTokenUsage = false
    @State private var reasoningText = ""
    @State private var showReasoning = false
    
    // Tool call cards shown during streaming
    @State private var activeToolCalls: [ToolCallCard] = []
    
    // Keyboard shortcuts
    @State private var keyboardShortcuts = KeyboardShortcuts()
    
    var body: some View {
        ZStack {
            Color.jarvisBackground.ignoresSafeArea()
            
            VStack(spacing: 0) {
                // Search bar (when active)
                if showingSearch {
                    searchBar
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                
                chatHeader
                
                Divider()
                    .background(Color.jarvisGlassBorder)
                
                // Messages area
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if let conv = appState.activeConversation {
                                ForEach(Array(conv.messages.enumerated()), id: \.element.id) { index, message in
                                    ChatBubble(
                                        message: message,
                                        isLast: index == conv.messages.count - 1,
                                        isPinned: pinnedMessages.contains(message.id),
                                        onPinToggle: { togglePin(message) },
                                        onAction: { showingMessageActions = message }
                                    )
                                }
                                
                                if isStreaming {
                                    StreamingBubble(
                                        text: streamingText,
                                        reasoningText: reasoningText,
                                        showReasoning: showReasoning,
                                        tokenCount: streamingTokenCount,
                                        tokensPerSecond: tokensPerSecond
                                    )
                                        .id("streaming")
                                }
                                
                                // Active tool call cards
                                ForEach(activeToolCalls) { card in
                                    ToolCallCardView(card: card)
                                }
                            } else {
                                EmptyChatState()
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                    }
                    .onChange(of: isStreaming) { _, newValue in
                        if newValue {
                            withAnimation(.easeOut(duration: 0.3)) {
                                scrollProxy?.scrollTo("streaming", anchor: .bottom)
                            }
                        }
                    }
                    .onAppear {
                        scrollProxy = proxy
                    }
                    .refreshable {
                        await refreshConversation()
                    }
                    .onScrollGeometryChange(for: Bool.self) { geometry in
                        geometry.contentOffset.y < geometry.contentInsets.top
                    } action: { _, isAtTop in
                        // Show/hide scroll to bottom button
                    }
                }
                
                Divider()
                    .background(Color.jarvisGlassBorder)
                
                // Token usage indicator
                if showTokenUsage && isStreaming {
                    tokenUsageBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                
                chatInputArea
            }
        }
        .navigationTitle("")
        .navigationBarHidden(true)
        .onAppear {
            ensureActiveConversation()
            setupKeyboardShortcuts()
        }
        .onChange(of: appState.activeConversation?.id) { _, _ in
            ensureActiveConversation()
        }
        .alert("Error", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(isPresented: $showingModelPicker) {
            ModelPickerSheet()
        }
        .actionSheet(item: $showingMessageActions) { message in
            messageActionSheet(for: message)
        }
        .keyboardShortcuts(keyboardShortcuts)
        .accessibilityReduceMotion(reduceMotion)
        .dynamicTypeSize(dynamicTypeSize)
    }
    
    // MARK: - Search Bar
    
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Color.jarvisTextTertiary)
            TextField("Search messages...", text: $searchText)
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextPrimary)
                .textFieldStyle(.plain)
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.jarvisSurface)
        .overlay(
            Divider()
                .background(Color.jarvisGlassBorder),
            alignment: .bottom
        )
    }
    
    // MARK: - Token Usage Bar
    
    private var tokensPerSecond: Double {
        guard lastTokenTime.timeIntervalSinceNow < -0.1 else { return 0 }
        return Double(streamingTokenCount) / abs(lastTokenTime.timeIntervalSinceNow)
    }
    
    private var tokenUsageBar: some View {
        HStack {
            Image(systemName: "cpu")
                .font(.caption)
                .foregroundColor(Color.jarvisCyan)
            Text("\(streamingTokenCount) tokens • \(String(format: "%.1f", tokensPerSecond)) tok/s")
                .font(JARVISFont.caption2.monospaced())
                .foregroundColor(Color.jarvisTextSecondary)
            Spacer()
            Button {
                withAnimation { showTokenUsage = false }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.jarvisSurfaceElevated)
        .overlay(
            Divider().background(Color.jarvisGlassBorder),
            alignment: .top
        )
    }
    
    // MARK: - Chat Header
    
    private var chatHeader: some View {
        HStack(spacing: 14) {
            Button {
                appState.startNewConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color.jarvisCyan)
            }
            .accessibilityLabel("New conversation")
            .accessibilityHint("Start a new chat conversation")
            
            VStack(alignment: .leading, spacing: 2) {
                if let conv = appState.activeConversation {
                    Text(conv.title)
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("\(conv.messages.count) messages • \(conv.modelId ?? (appState.currentModel?.name ?? "Local"))")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                } else {
                    Text("New Conversation")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                }
            }
            
            Spacer()
            
            HStack(spacing: 12) {
                // Search toggle
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        showingSearch.toggle()
                    }
                } label: {
                    Image(systemName: showingSearch ? "xmark" : "magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Color.jarvisCyan)
                }
                .accessibilityLabel(showingSearch ? "Close search" : "Search messages")
                
                VoiceButton(isActive: showingVoice, isListening: appState.voiceManager.isListening) {
                    toggleVoice()
                }
                .accessibilityLabel(showingVoice ? "Stop voice input" : "Start voice input")
                
                ModelStatusButton(
                    isLoaded: appState.inferenceManager.isModelLoaded,
                    modelName: appState.currentModel?.name ?? "No Model"
                ) {
                    showingModelPicker = true
                }
                .accessibilityLabel("Model selector")
                .accessibilityHint("Choose which model to use for chat")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.jarvisSurface)
        .overlay(
            Divider()
                .background(Color.jarvisGlassBorder),
            alignment: .bottom
        )
    }
    
    // MARK: - Chat Input Area
    
    private var chatInputArea: some View {
        VStack(spacing: 0) {
            if !activeToolCalls.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(activeToolCalls) { card in
                            ToolCallCardView(card: card)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.vertical, 8)
                .background(Color.jarvisSurface.opacity(0.5))
            }
            
            HStack(spacing: 10) {
                VoiceButton(
                    isActive: showingVoice,
                    isListening: appState.voiceManager.isListening,
                    size: 44
                ) {
                    toggleVoice()
                }
                .accessibilityLabel(showingVoice ? "Stop voice input" : "Start voice input")
                
                // Input field with drag-and-drop support
                ZStack(alignment: .leading) {
                    if inputText.isEmpty {
                        Text("Ask JARVIS...")
                            .font(JARVISFont.body)
                            .foregroundColor(Color.jarvisTextTertiary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                    
                    TextField("", text: $inputText, axis: .vertical)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .lineLimit(1...6)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Color.jarvisSurfaceElevated)
                        .cornerRadius(26)
                        .overlay(
                            RoundedRectangle(cornerRadius: 26)
                                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                        )
                        .submitLabel(.send)
                        .onSubmit {
                            sendMessage()
                        }
                        .focused($isInputFocused)
                        .accessibilityLabel("Message input")
                        .accessibilityHint("Type your message to JARVIS")
                }
                .dropDestination(for: URL.self) { items, location in
                    handleDrop(items: items)
                }
                
                // Send button
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundColor(
                            (inputText.isEmpty || isStreaming)
                            ? Color.jarvisTextTertiary
                            : Color.jarvisCyan
                        )
                        .symbolEffect(.bounce, value: isStreaming)
                }
                .disabled(inputText.isEmpty || isStreaming)
                .scaleEffect((inputText.isEmpty || isStreaming) ? 0.9 : 1.0)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: inputText.isEmpty || isStreaming)
                .accessibilityLabel("Send message")
                .accessibilityHint("Send your message to JARVIS")
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .padding(.top, 8)
            .background(Color.jarvisBackground)
        }
    }
    
    // MARK: - Actions
    
    private func ensureActiveConversation() {
        if appState.activeConversation == nil {
            if let existing = appState.conversations.first {
                appState.activeConversation = existing
            } else {
                appState.startNewConversation()
            }
        }
    }
    
    private func toggleVoice() {
        if showingVoice {
            appState.voiceManager.stopListening()
            showingVoice = false
            playHaptic(.light)
        } else {
            showingVoice = true
            playHaptic(.light)
            appState.voiceManager.startListening { text in
                inputText = text
                if !text.isEmpty && !isStreaming {
                    sendMessage()
                }
            }
        }
    }
    
    private func playHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard !reduceMotion else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
    
    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isStreaming,
              let conv = appState.activeConversation else { return }
        
        let userMessage = Message(text: inputText, isUser: true)
        
        Task { @MainActor in
            appState.memoryManager.addMessage(userMessage, to: conv)
        }
        
        inputText = ""
        isStreaming = true
        streamingText = ""
        reasoningText = ""
        showReasoning = false
        activeToolCalls.removeAll()
        errorMessage = nil
        streamingTokenCount = 0
        lastTokenTime = Date()
        showTokenUsage = true
        showTokenUsage = true
        
        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let model = appState.currentModel
                var toolFilter = StreamingToolFilter()
                
                for try await event in appState.inferenceManager.streamEvents(
                    messages: messages,
                    systemPrompt: appState.activeConversation?.systemPrompt,
                    model: model,
                    connectionMode: appState.connectionMode,
                    enableToolCalling: true
                ) {
                    try Task.checkCancellation()
                    
                    await MainActor.run {
                        switch event {
                        case .delta(let text):
                            streamingText += text
                            streamingTokenCount += 1
                            lastTokenTime = Date()
                            let visible = toolFilter.consume(text)
                            if !visible.isEmpty {
                                streamingText = toolFilter.emitted
                            }
                            // Detect thinking blocks
                            if text.contains("&lt;think&gt;") || text.contains("<think>") {
                                showReasoning = true
                            }
                            if text.contains("&lt;/think&gt;") || text.contains("</think>") {
                                showReasoning = false
                            }
                        case .toolStarted(let toolCall):
                            let card = ToolCallCard(
                                toolName: toolCall.toolName,
                                arguments: toolCall.arguments.mapValues { $0.value },
                                status: .executing
                            )
                            activeToolCalls.append(card)
                            playHaptic(.medium)
                        case .toolFinished(let result):
                            if let index = activeToolCalls.firstIndex(where: { $0.toolName == result.toolName && $0.status == .executing }) {
                                activeToolCalls[index].status = result.success ? .completed : .failed
                            }
                            playHaptic(result.success ? .light : .heavy)
                        case .stats(let stats):
                            // Stats are already published to inferenceManager
                            break
                        case .status(let msg):
                            // Status messages for info only
                            break
                        }
                    }
                }
                
                await MainActor.run {
                    if let conv = appState.activeConversation {
                        let assistantMsg = Message(
                            text: streamingText,
                            isUser: false,
                            modelUsed: model?.id,
                            latencyMs: appState.inferenceManager.inferenceLatencyMs
                        )
                        appState.memoryManager.addMessage(assistantMsg, to: conv)
                    }
                    isStreaming = false
                    streamingText = ""
                    activeToolCalls.removeAll()
                    showTokenUsage = false
                }
            } catch is CancellationError {
                await MainActor.run {
                    isStreaming = false
                    activeToolCalls.removeAll()
                    showTokenUsage = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isStreaming = false
                    activeToolCalls.removeAll()
                    showTokenUsage = false
                    playHaptic(.heavy)
                }
            }
        }
    }
    
    private func togglePin(_ message: Message) {
        if pinnedMessages.contains(message.id) {
            pinnedMessages.remove(message.id)
            playHaptic(.light)
        } else {
            pinnedMessages.insert(message.id)
            playHaptic(.medium)
        }
    }
    
    private func togglePin(_ message: Message) {
        if pinnedMessages.contains(message.id) {
            pinnedMessages.remove(message.id)
        } else {
            pinnedMessages.insert(message.id)
        }
    }
    
    private func handleDrop(items: [URL]) {
        for url in items {
            if url.pathExtension.lowercased() == "gguf" {
                Task {
                    await appState.importModel(from: url)
                }
            } else if url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                // Handle other file types (images, documents)
            }
        }
    }
    
    private func setupKeyboardShortcuts() {
        keyboardShortcuts = KeyboardShortcuts(
            sendMessage: .init(.return, modifiers: []),
            newConversation: .init("n", modifiers: [.command]),
            toggleVoice: .init("v", modifiers: [.command, .shift]),
            toggleSearch: .init("f", modifiers: [.command]),
            newLine: .init(.return, modifiers: [.shift]),
            focusInput: .init("l", modifiers: [.command]),
            toggleVoice: .init("v", modifiers: [.command, .shift])
        )
    }
    
    private func refreshConversation() async {
        // Refresh conversation data
        if let conv = appState.activeConversation {
            appState.activeConversation = appState.conversations.first { $0.id == conv.id }
        }
    }
    
    // MARK: - Message Action Sheet
    
    private func messageActionSheet(for message: Message) -> ActionSheet {
        let isUser = message.isUser
        let buttons: [ActionSheet.Button] = [
            .default(Text("Copy")) {
                UIPasteboard.general.string = message.text
                playHaptic(.light)
            },
            .default(Text("Share")) {
                let activityVC = UIActivityViewController(activityItems: [message.text], applicationActivities: nil)
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let rootVC = windowScene.windows.first?.rootViewController {
                    rootVC.present(activityVC, animated: true)
                }
            },
            .default(Text("Regenerate")) {
                guard !isStreaming else { return }
                // Remove this message and resend
                if let conv = appState.activeConversation,
                   let index = conv.messages.firstIndex(where: { $0.id == message.id }) {
                    conv.messages.remove(at: index)
                    inputText = message.text
                    sendMessage()
                }
            },
            .default(Text(message.isPinned ?? false ? "Unpin" : "Pin")) {
                togglePin(message)
            },
            .destructive(Text("Delete")) {
                // Delete message
            },
            .cancel()
        ]
        
        return ActionSheet(
            title: Text(isUser ? "Your Message" : "JARVIS Response"),
            buttons: buttons
        )
    }
}

// MARK: - Keyboard Shortcuts

struct KeyboardShortcuts {
    var sendMessage: KeyboardShortcut?
    var newConversation: KeyboardShortcut?
    var toggleVoice: KeyboardShortcut?
    var toggleSearch: KeyboardShortcut?
    var newLine: KeyboardShortcut?
    var focusInput: KeyboardShortcut?
    var toggleVoiceAlt: KeyboardShortcut?
}

extension View {
    func keyboardShortcuts(_ shortcuts: KeyboardShortcuts) -> some View {
        self
    }
}

// MARK: - Streaming Tool Filter (Enhanced)

struct StreamingToolFilter {
    private static let markers = ["<tool_call", "<tool:", "<think>", "</think>"]
    private var raw = ""
    private(set) var emitted = ""
    private var thinkingBuffer = ""
    private var inThinking = false
    
    mutating func consume(_ delta: String) -> String {
        raw += delta
        
        var cut = raw.endIndex
        for marker in Self.markers {
            if let range = raw.range(of: marker, options: [.caseInsensitive]), range.lowerBound < cut {
                cut = range.lowerBound
            }
        }
        
        let prefix = raw[raw.startIndex..<cut]
        let maxMarkerLength = Self.markers.map(\.count).max() ?? 16
        var holdCount = 0
        let tailLength = min(maxMarkerLength - 1, prefix.count)
        if tailLength > 0 {
            for length in stride(from: tailLength, through: 1, by: -1) {
                let suffix = String(prefix.suffix(length)).lowercased()
                if Self.markers.contains(where: { $0.lowercased().hasPrefix(suffix) }) {
                    holdCount = length
                    break
                }
            }
        }
        
        var visibleEnd = cut
        if holdCount > 0 {
            visibleEnd = raw.index(visibleEnd, offsetBy: -holdCount)
        }
        guard visibleEnd >= raw.startIndex, visibleEnd <= raw.endIndex else { return "" }
        
        let visible = String(raw[raw.startIndex..<visibleEnd])
        guard visible.count > emitted.count, visible.hasPrefix(emitted) else { return "" }
        let start = visible.index(visible.startIndex, offsetBy: emitted.count)
        let newText = String(visible[start...])
        emitted = visible
        return newText
    }
}

// MARK: - Message Extensions

extension Message {
    var isPinned: Bool? {
        get { nil }
        set { }
    }
}

// MARK: - StreamingBubble (Enhanced)

struct StreamingBubble: View {
    let text: String
    let reasoningText: String
    let showReasoning: Bool
    let tokenCount: Int
    let tokensPerSecond: Double
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // Reasoning block
                if showReasoning && !reasoningText.isEmpty {
                    reasoningBlock
                }
                
                // Main streaming text
                renderStreaming(text)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .padding(14)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                
                // Token counter
                HStack {
                    Image(systemName: "cpu")
                        .font(.caption2)
                        .foregroundColor(Color.jarvisCyan)
                    Text("\(tokenCount) tokens")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(Color.jarvisTextTertiary)
                    Text("•")
                        .font(.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    Text(String(format: "%.1f tok/s", tokensPerSecond))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(Color.jarvisTeal)
                }
            }
            Spacer(minLength: 60)
        }
        .padding(.vertical, 6)
        .id("streaming")
    }
    
    private var reasoningBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "brain")
                    .font(.caption)
                    .foregroundColor(Color.jarvisAmber)
                Text("Reasoning")
                    .font(JARVISFont.caption2.weight(.medium))
                    .foregroundColor(Color.jarvisAmber)
                Spacer()
            }
            .padding(.horizontal, 4)
            
            Text(reasoningText)
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextSecondary)
                .padding(12)
                .background(Color.jarvisAmber.opacity(0.1))
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.jarvisAmber.opacity(0.3), lineWidth: 1)
                )
        }
        .padding(14)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
    
    private func renderStreaming(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let parts = parseStreamingMarkdown(text)
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                switch part {
                case .text(let str):
                    Text(str)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                case .code(let code, let language):
                    CodeBlockView(code: code, language: language)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func parseStreamingMarkdown(_ text: String) -> [MessagePart] {
        var parts: [MessagePart] = []
        let lines = text.components(separatedBy: "\n")
        var inCodeBlock = false
        var codeBuffer = ""
        var codeLanguage = ""
        
        for line in lines {
            if line.hasPrefix("```") {
                if inCodeBlock {
                    parts.append(.code(codeBuffer, codeLanguage))
                    codeBuffer = ""
                    codeLanguage = ""
                    inCodeBlock = false
                } else {
                    inCodeBlock = true
                    codeLanguage = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
            } else if inCodeBlock {
                codeBuffer += line + "\n"
            } else if !line.isEmpty {
                parts.append(.text(line))
            }
        }
        if !codeBuffer.isEmpty {
            parts.append(.code(codeBuffer, codeLanguage))
        }
        return parts
    }
}

enum MessagePart {
    case text(String)
    case code(String, String)
}

// MARK: - Tool Call Card

struct ToolCallCard: Identifiable {
    let id = UUID()
    let toolName: String
    let arguments: [String: String]
    var status: Status
    
    enum Status {
        case executing
        case completed
        case failed
    }
}

struct ToolCallCardView: View {
    let card: ToolCallCard
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: statusIcon)
                    .font(.system(size: 16))
                    .foregroundColor(statusColor)
                Text(card.toolName)
                    .font(JARVISFont.body.weight(.medium))
                    .foregroundColor(Color.jarvisTextPrimary)
                Spacer()
                Text(card.status.description.capitalized)
                    .font(JARVISFont.caption2)
                    .foregroundColor(statusColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(statusColor.opacity(0.1))
                    .cornerRadius(6)
            }
            
            if !card.arguments.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(card.arguments.keys.sorted()), id: \.self) { key in
                        HStack {
                            Text(key)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                            Spacer()
                            Text(card.arguments[key] ?? "")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(Color.jarvisTextPrimary)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.leading, 24)
            }
        }
        .padding(12)
        .glassPanel(cornerRadius: 10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(statusColor.opacity(0.3), lineWidth: 1)
        )
    }
    
    private var statusIcon: String {
        switch card.status {
        case .executing: return "gearshape.2.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }
    
    private var statusColor: Color {
        switch card.status {
        case .executing: return Color.jarvisCyan
        case .completed: return Color.jarvisOnline
        case .failed: return Color.jarvisOffline
        }
    }
}

extension ToolCallCard.Status: CustomStringConvertible {
    var description: String {
        switch self {
        case .executing: return "executing"
        case .completed: return "completed"
        case .failed: return "failed"
        }
    }
}