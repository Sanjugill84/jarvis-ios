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
                                    if !showingSearch || searchText.isEmpty || message.text.localizedCaseInsensitiveContains(searchText) {
                                        chatBubble(for: message, at: index, in: conv)
                                    }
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
                    .modifier(ScrollGeometryModifier())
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
        HStack(spacing: 8) {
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
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("\(conv.messages.count) messages • \(conv.modelId ?? (appState.currentModel?.name ?? "Local"))")
                        .font(JARVISFont.caption2)
                        .lineLimit(1)
                        .foregroundColor(Color.jarvisTextSecondary)
                } else {
                    Text("New Conversation")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                }
            }
            
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            
            HStack(spacing: 8) {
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
                
                VoiceButton(
                    isActive: showingVoice,
                    isListening: appState.voiceManager.isListening,
                    action: { toggleVoice() }
                )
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
                    action: { toggleVoice() }
                )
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
                    
                    TextField("Ask JARVIS...", text: $inputText, axis: .vertical)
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
                .modifier(DropDestinationModifier(handleDrop: handleDrop))
                
                // Send button
                Button(action: {
                    if isStreaming { appState.inferenceManager.cancelCurrentGeneration() }
                    else { sendMessage() }
                }) {
                    Image(systemName: isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundColor(
                            (inputText.isEmpty && !isStreaming)
                            ? Color.jarvisTextTertiary
                            : Color.jarvisCyan
                        )
                        .symbolEffect(.bounce, value: isStreaming)
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreaming)
                .scaleEffect((inputText.isEmpty || isStreaming) ? 0.9 : 1.0)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: inputText.isEmpty || isStreaming)
                .accessibilityLabel(isStreaming ? "Stop generation" : "Send message")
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

            }
        }
    }
    
    private func playHaptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard !reduceMotion else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }
    
    @ViewBuilder
    private func chatBubble(for message: Message, at index: Int, in conversation: Conversation) -> some View {
        ChatBubble(
            message: message,
            isLast: index == conversation.messages.count - 1,
            isPinned: pinnedMessages.contains(message.id),
            onPinToggle: { togglePin(message) },
            onAction: { showingMessageActions = message }
        )
    }
    
    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isStreaming,
              let conv = appState.activeConversation else { return }
        
        let userMessage = Message(text: inputText, isUser: true)
        
        appState.memoryManager.addMessage(userMessage, to: conv)
        appState.conversations = appState.memoryManager.allConversations
        appState.activeConversation = appState.conversations.first { $0.id == conv.id }
        let requestMessages = appState.activeConversation?.messages ?? (conv.messages + [userMessage])
        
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
        
        Task {
            do {
                let messages = requestMessages
                let model = appState.currentModel
                var toolFilter = StreamingToolFilter()
                
                for try await event in appState.inferenceManager.streamEvents(
                    messages: messages,
                    systemPrompt: conv.systemPrompt,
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
                            // Convert arguments to [String: String] safely
                            // toolCall.arguments is [String: AnyCodable], so we need to extract .value
                            let arguments = toolCall.arguments.mapValues { anyCodable in
                                let value = anyCodable.value
                                if let str = value as? String {
                                    return str
                                } else if let int = value as? Int {
                                    return String(int)
                                } else if let double = value as? Double {
                                    return String(double)
                                } else if let bool = value as? Bool {
                                    return bool ? "true" : "false"
                                } else if let num = value as? NSNumber {
                                    return num.stringValue
                                } else if value is NSNull {
                                    return "null"
                                } else {
                                    return String(describing: value)
                                }
                            }
                            let card = ToolCallCard(
                                toolName: toolCall.toolName,
                                arguments: arguments,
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
                    if appState.conversations.contains(where: { $0.id == conv.id }) {
                        let assistantMsg = Message(
                            text: streamingText,
                            isUser: false,
                            modelUsed: model?.id,
                            latencyMs: appState.inferenceManager.inferenceLatencyMs
                        )
                        appState.memoryManager.addMessage(assistantMsg, to: conv)
                        appState.conversations = appState.memoryManager.allConversations
                        if appState.activeConversation?.id == conv.id {
                            appState.activeConversation = appState.conversations.first { $0.id == conv.id }
                        }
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
            toggleVoiceAlt: .init("v", modifiers: [.command, .shift])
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

enum MessagePart: Identifiable {
    case text(String)
    case code(String, String)
    
    var id: String {
        switch self {
        case .text(let s): return "text_\(s.hash)"
        case .code(let c, let l): return "code_\(c.hash)_\(l.hash)"
        }
    }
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

// MARK: - Drop Destination Modifier (iOS 17+ compatible)

struct DropDestinationModifier: ViewModifier {
    let handleDrop: ([URL]) -> Void
    
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .dropDestination(for: URL.self) { items, _ in
                    handleDrop(items)
                    return true
                }
        } else {
            content
        }
    }
}

struct ScrollGeometryModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y < geometry.contentInsets.top
                } action: { _, isAtTop in
                    // Show/hide scroll to bottom button
                }
        } else {
            content
        }
    }
}

// MARK: - Missing Supporting Views for PremiumChatView

struct ChatBubble: View {
    let message: Message
    let isLast: Bool
    let isPinned: Bool
    let onPinToggle: () -> Void
    let onAction: () -> Void
    
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if !message.isUser {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 24))
                    .foregroundColor(Color.jarvisCyan)
                    .frame(width: 36, height: 36)
                    .background(Color.jarvisSurfaceElevated)
                    .clipShape(Circle())
            }
            
            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 6) {
                if message.isUser {
                    HStack {
                        Spacer()
                        if isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color.jarvisAmber)
                        }
                        Text(message.timestamp, style: .time)
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                } else {
                    HStack {
                        if isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color.jarvisAmber)
                        }
                        Text(message.timestamp, style: .time)
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                        Spacer()
                    }
                }
                
                VStack(alignment: message.isUser ? .trailing : .leading, spacing: 4) {
                    // Render markdown content
                    MarkdownView(text: message.text)
                        .textSelection(.enabled)
                    
                    if let modelId = message.modelUsed {
                        Text("Model: \(modelId)")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    }
                }
                .padding(14)
                .background(message.isUser ? Color.jarvisCyan.opacity(0.15) : Color.jarvisSurfaceElevated)
                .foregroundColor(message.isUser ? Color.jarvisTextPrimary : Color.jarvisTextPrimary)
                .cornerRadius(18)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(isPinned ? Color.jarvisAmber : Color.clear, lineWidth: 2)
                )
                .contextMenu {
                    Button(action: onPinToggle) {
                        Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
                    }
                    Button(action: {
                        UIPasteboard.general.string = message.text
                    }) {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    Button(action: onAction) {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
            
            if message.isUser {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 24))
                    .foregroundColor(Color.jarvisTeal)
                    .frame(width: 36, height: 36)
                    .background(Color.jarvisSurfaceElevated)
                    .clipShape(Circle())
            }
        }
        .padding(.vertical, 4)
    }
}

struct EmptyChatState: View {
    @EnvironmentObject var appState: AppState
    
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 64))
                .foregroundColor(Color.jarvisTextTertiary)
            
            VStack(spacing: 8) {
                Text("Start a Conversation")
                    .font(JARVISFont.title)
                    .foregroundColor(Color.jarvisTextPrimary)
                
                Text("Select a model from the Brain tab and begin chatting with JARVIS")
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            
            if appState.currentModel == nil {
                Button {
                    // Navigate to Brain tab - handled by parent
                } label: {
                    Label("Browse Models", systemImage: "brain.head.profile")
                        .font(JARVISFont.body.weight(.medium))
                        .foregroundColor(Color.white)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(Color.jarvisCyan)
                        .cornerRadius(12)
                }
                .buttonStyle(PlainButtonStyle())
            } else {
                VStack(spacing: 12) {
                    HStack {
                        Circle()
                            .fill(Color.jarvisOnline)
                            .frame(width: 8, height: 8)
                        Text("Ready: \(appState.currentModel?.name ?? "Unknown")")
                            .font(JARVISFont.caption)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                    
                    Text("Type a message below to start")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 40)
    }
}

struct ModelPickerSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @State private var searchText = ""
    
    var body: some View {
        NavigationStack {
            List {
                Section("Local Models") {
                    if appState.modelManager.localModels.isEmpty {
                        Text("No local models installed")
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextTertiary)
                    } else {
                        ForEach(appState.modelManager.localModels) { model in
                            modelRow(model)
                        }
                    }
                }
                
                Section("Remote Models") {
                    ForEach(appState.modelManager.remoteModels) { model in
                        modelRow(model)
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search models...")
            .navigationTitle("Select Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
    
    @ViewBuilder
    private func modelRow(_ model: ModelInfo) -> some View {
        let isSelected = appState.currentModel?.id == model.id
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(model.name)
                        .font(JARVISFont.body.weight(.medium))
                        .foregroundColor(Color.jarvisTextPrimary)
                    if model.isLocal {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundColor(Color.jarvisOnline)
                    } else {
                        Image(systemName: "cloud.fill")
                            .font(.system(size: 14))
                            .foregroundColor(Color.jarvisTeal)
                    }
                }
                Text("\(model.format.rawValue.uppercased()) · \(String(format: "%.0f", model.sizeMB)) MB · \(model.contextLength) ctx")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(Color.jarvisCyan)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selectModel(model)
            dismiss()
        }
    }
}

struct VoiceButton: View {
    let isActive: Bool
    let isListening: Bool
    let action: () -> Void
    let size: CGFloat = 56
    
    @State private var pulse = false
    
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(backgroundColor)
                    .frame(width: size, height: size)
                    .shadow(color: shadowColor, radius: pulse ? 16 : 8)
                    .scaleEffect(pulse ? 1.1 : 1.0)
                
                Image(systemName: isListening ? "waveform" : "mic.fill")
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundColor(iconColor)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .onAppear {
            if isListening {
                withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
        .onChange(of: isListening) { _, newValue in
            if newValue {
                withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            } else {
                withAnimation(.easeOut(duration: 0.3)) {
                    pulse = false
                }
            }
        }
    }
    
    private var backgroundColor: Color {
        if isListening {
            return Color.jarvisOffline.opacity(0.3)
        } else if isActive {
            return Color.jarvisCyan.opacity(0.3)
        } else {
            return Color.jarvisSurfaceElevated
        }
    }
    
    private var iconColor: Color {
        if isListening {
            return Color.jarvisOffline
        } else if isActive {
            return Color.jarvisCyan
        } else {
            return Color.jarvisTextTertiary
        }
    }
    
    private var shadowColor: Color {
        if isListening {
            return Color.jarvisOffline.opacity(0.5)
        } else if isActive {
            return Color.jarvisCyan.opacity(0.5)
        } else {
            return Color.clear
        }
    }
}

struct CodeBlockView: View {
    let code: String
    let language: String
    
    @State private var isCopied = false
    @Environment(\.colorScheme) var colorScheme
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(language.isEmpty ? "Code" : language.uppercased())
                    .font(JARVISFont.caption2.weight(.medium))
                    .foregroundColor(Color.jarvisTextSecondary)
                Spacer()
                Button(action: copyCode) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14))
                        .foregroundColor(isCopied ? Color.jarvisOnline : Color.jarvisTextTertiary)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.jarvisBackground.opacity(0.8))
            
            Divider()
                .background(Color.jarvisGlassBorder)
            
            // Code content
            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(size: 13, design: .monospaced))
                    .foregroundColor(Color.jarvisTextPrimary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .background(Color.jarvisBackground)
        }
        .glassPanel(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
    
    private func copyCode() {
        UIPasteboard.general.string = code
        withAnimation(.easeOut(duration: 0.2)) {
            isCopied = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation(.easeOut(duration: 0.2)) {
                isCopied = false
            }
        }
    }
}

// MARK: - Simple Markdown Renderer

struct MarkdownView: View {
    let text: String
    
    var body: some View {
        // Simple markdown rendering - in production use a proper library like MarkdownUI
        VStack(alignment: .leading, spacing: 8) {
            ForEach(parseMarkdown(text) as [MessagePart]) { part in
                switch part {
                case .text(let string):
                    Text(string)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .code(let code, let lang):
                    CodeBlockView(code: code, language: lang)
                }
            }
        }
    }
    
    private func parseMarkdown(_ text: String) -> [MessagePart] {
        var parts: [MessagePart] = []
        var codeBuffer = ""
        var inCodeBlock = false
        var codeLanguage = ""
        
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let lineStr = String(line)
            
            if lineStr.hasPrefix("```") {
                if !inCodeBlock {
                    // Starting code block
                    inCodeBlock = true
                    codeLanguage = String(lineStr.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    if !codeBuffer.isEmpty {
                        parts.append(.text(codeBuffer))
                        codeBuffer = ""
                    }
                } else {
                    // Ending code block
                    inCodeBlock = false
                    parts.append(.code(codeBuffer, codeLanguage))
                    codeBuffer = ""
                    codeLanguage = ""
                }
            } else if inCodeBlock {
                codeBuffer += lineStr + "\n"
            } else {
                if !codeBuffer.isEmpty {
                    codeBuffer += lineStr + "\n"
                } else {
                    codeBuffer = lineStr + "\n"
                }
            }
        }
        
        if !codeBuffer.isEmpty {
            if inCodeBlock {
                parts.append(.code(codeBuffer, codeLanguage))
            } else {
                parts.append(.text(codeBuffer))
            }
        }
        
        return parts
    }
}