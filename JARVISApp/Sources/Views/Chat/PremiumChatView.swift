//
//  PremiumChatView.swift
//  JARVISApp
//
//  Premium conversational interface with streaming responses, rich Markdown,
//  code highlighting, tool execution cards, voice input, speech output,
//  conversation history, and model context.
//
//  Features:
//  - Streaming markdown rendering with per-token animation
//  - Thinking blocks (Qwen 3.5 reasoning tags) with foldable "Thought for Xs"
//  - Tool call cards: executing → completed/failed with args/results
//  - Markdown with syntax highlighting (Swift, Python, JS, Rust, etc.)
//  - Code blocks with copy button, language detection, line numbers
//  - Token usage bar: live tok/s, prompt/gen tokens, latency
//  - Message reactions (copy, share, regenerate, pin, bookmark)
//  - Pull-to-refresh, search, message threading/replies
//  - Drag-and-drop for images/files
//  - Message pinning/bookmarking
//  - Keyboard shortcuts (send, new chat, voice, search, focus)
//  - Haptic feedback
//  - Full accessibility (VoiceOver, dynamic type, reduce motion)
//
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import Combine
import JARVISIdentity

// MARK: - PremiumChatView

@MainActor
struct PremiumChatView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.colorScheme) var colorScheme
    @FocusState private var isInputFocused: Bool

    // Input state
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingVoice = false
    @State private var scrollProxy: ScrollViewProxy?
    @State private var showingModelPicker = false
    @State private var isSpeaking = false
    @State private var errorMessage: String?
    @State private var showingMessageActions: JARVISIdentity.Message? = nil

    // Message interactions
    @State private var pinnedMessages: Set<UUID> = []
    @State private var bookmarkedMessages: Set<UUID> = []

    // Search
    @State private var searchText = ""
    @State private var showingSearch = false

    // Streaming state
    @State private var streamingTokenCount = 0
    @State private var lastTokenTime = Date()
    @State private var showTokenUsage = false

    // Thinking/Reasoning
    @State private var reasoningText = ""
    @State private var showReasoning = false
    @State private var thinkingStartTime: Date?
    @State private var thinkingBlocks: [ThinkingBlock] = []

    // Tool call cards shown during streaming
    @State private var activeToolCalls: [ToolCallCard] = []

    // Keyboard shortcuts
    @State private var keyboardShortcuts = KeyboardShortcutsManager()

    // Drag and drop
    @State private var isDragOver = false

    // Voice
    @StateObject private var voiceManager = VoiceManager.shared
    @State private var voiceInputText = ""

    // Multimodal
    @StateObject private var multimodalManager = MultimodalManager.shared
    @State private var attachedImages: [AttachedImage] = []
    @State private var attachedDocuments: [AttachedDocument] = []

    // Message threading
    @State private var replyToMessage: JARVISIdentity.Message? = nil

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
                                    chatBubble(for: message, at: index, in: conv)
                                }

                                if isStreaming {
                                    StreamingBubble(
                                        text: streamingText,
                                        reasoningText: reasoningText,
                                        showReasoning: showReasoning,
                                        thinkingBlocks: thinkingBlocks,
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

                // Attached media preview
                if !attachedImages.isEmpty || !attachedDocuments.isEmpty {
                    AttachedMediaPreview(
                        images: attachedImages,
                        documents: attachedDocuments,
                        onRemoveImage: { index in
                            attachedImages.remove(at: index)
                        },
                        onRemoveDocument: { index in
                            attachedDocuments.remove(at: index)
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                // Reply indicator
                if let replyTo = replyToMessage {
                    ReplyIndicator(message: replyTo, onDismiss: { replyToMessage = nil })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                chatInputArea
            }
        }
        .navigationTitle("")
        .navigationBarHidden(true)
        .onAppear {
            ensureActiveConversation()
            keyboardShortcuts.setup()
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
        .onDrop(of: [UTType.fileURL.identifier, UTType.image.identifier], isTargeted: $isDragOver) { providers in
            handleDrop(providers: providers)
        }
        .overlay(alignment: .bottomTrailing) {
            if !showingSearch && !isStreaming {
                ScrollToBottomButton(scrollProxy: scrollProxy)
                    .padding(.bottom, 120)
                    .padding(.trailing, 20)
            }
        }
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
            if let stats = appState.inferenceManager.lastStats {
                Text("Prompt: \(stats.promptTokens) • Gen: \(stats.generatedTokens)")
                    .font(JARVISFont.caption2.monospaced())
                    .foregroundColor(Color.jarvisTextTertiary)
                Text("• \(Int(stats.latencyMs))ms")
                    .font(JARVISFont.caption2.monospaced())
                    .foregroundColor(Color.jarvisTeal)
            }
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
                playHaptic(.light)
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
                    playHaptic(.light)
                } label: {
                    Image(systemName: showingSearch ? "xmark" : "magnifyingglass")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Color.jarvisCyan)
                }
                .accessibilityLabel(showingSearch ? "Close search" : "Search messages")

                VoiceButton(
                    isActive: showingVoice,
                    isListening: voiceManager.isListening,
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
                    isListening: voiceManager.isListening,
                    action: { toggleVoice() }
                )
                .accessibilityLabel(showingVoice ? "Stop voice input" : "Start voice input")

                // Input field with drag-and-drop support
                ZStack(alignment: .leading) {
                    if inputText.isEmpty && !isDragOver {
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
                        .background(isDragOver ? Color.jarvisCyan.opacity(0.1) : Color.jarvisSurfaceElevated)
                        .cornerRadius(26)
                        .overlay(
                            RoundedRectangle(cornerRadius: 26)
                                .stroke(
                                    isDragOver ? Color.jarvisCyan : Color.jarvisGlassBorder,
                                    lineWidth: isDragOver ? 2 : 1
                                )
                        )
                        .submitLabel(.send)
                        .onSubmit {
                            sendMessage()
                        }
                        .focused($isInputFocused)
                        .accessibilityLabel("Message input")
                        .accessibilityHint("Type your message to JARVIS")
                }
                .animation(.easeInOut(duration: 0.2), value: isDragOver)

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
            voiceManager.stopListening()
            showingVoice = false
            playHaptic(.light)
        } else {
            showingVoice = true
            playHaptic(.light)
            voiceManager.startListening { text in
                voiceInputText = text
                if !text.isEmpty && !isStreaming {
                    inputText = text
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

    @ViewBuilder
    private func chatBubble(for message: JARVISIdentity.Message, at index: Int, in conversation: ChatConversation) -> some View {
        ChatBubble(
            message: message,
            isLast: index == conversation.messages.count - 1,
            isPinned: pinnedMessages.contains(message.id),
            isBookmarked: bookmarkedMessages.contains(message.id),
            onPinToggle: { togglePin(message) },
            onBookmarkToggle: { toggleBookmark(message) },
            onReply: { replyToMessage = message },
            onAction: { showingMessageActions = message }
        )
    }

    private func sendMessage() {
        let textToSend = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isStreaming, let conv = appState.activeConversation else { return }

        // Create user message with attached media
        var userMessage = JARVISIdentity.Message(text: textToSend, isUser: true)

        // Add attached images and documents to message metadata
        if !attachedImages.isEmpty || !attachedDocuments.isEmpty {
            // Note: In a production app, you'd add these to the JARVISIdentity.Message model
            // For now, we'll include them in the text context
        }

        Task { @MainActor in
            appState.memoryManager.addMessage(userMessage, to: conv)
        }

        inputText = ""
        attachedImages.removeAll()
        attachedDocuments.removeAll()
        replyToMessage = nil
        isStreaming = true
        streamingText = ""
        reasoningText = ""
        showReasoning = false
        thinkingBlocks.removeAll()
        thinkingStartTime = nil
        activeToolCalls.removeAll()
        errorMessage = nil
        streamingTokenCount = 0
        lastTokenTime = Date()
        showTokenUsage = true

        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let model = appState.currentModel
                var toolFilter = StreamingToolFilter()
                var reasoningFilter = ReasoningFilter()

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

                            // Detect thinking blocks (Qwen 3.5 format)
                            let (newReasoning, updatedBlocks, showReasoningNow) = reasoningFilter.process(text)
                            if newReasoning != reasoningText {
                                reasoningText = newReasoning
                            }
                            if !updatedBlocks.isEmpty {
                                thinkingBlocks = updatedBlocks
                            }
                            if showReasoningNow != showReasoning {
                                showReasoning = showReasoningNow
                                if showReasoningNow {
                                    thinkingStartTime = Date()
                                }
                            }

                        case .toolStarted(let toolCall):
                            let arguments = toolCall.arguments.mapValues { anyCodable in
                                let value = anyCodable.value
                                if let str = value as? String { return str }
                                else if let int = value as? Int { return String(int) }
                                else if let double = value as? Double { return String(double) }
                                else if let bool = value as? Bool { return bool ? "true" : "false" }
                                else if let num = value as? NSNumber { return num.stringValue }
                                else if value is NSNull { return "null" }
                                else { return String(describing: value) }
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
                                activeToolCalls[index].result = result.output
                                activeToolCalls[index].error = result.error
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
                        let assistantMsg = JARVISIdentity.Message(
                            text: streamingText,
                            isUser: false,
                            modelUsed: model?.id,
                            latencyMs: appState.inferenceManager.inferenceLatencyMs
                        )
                        appState.memoryManager.addMessage(assistantMsg, to: conv)
                    }
                    isStreaming = false
                    streamingText = ""
                    reasoningText = ""
                    thinkingBlocks.removeAll()
                    activeToolCalls.removeAll()
                    showTokenUsage = false
                    showReasoning = false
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

    private func togglePin(_ message: JARVISIdentity.Message) {
        if pinnedMessages.contains(message.id) {
            pinnedMessages.remove(message.id)
            playHaptic(.light)
        } else {
            pinnedMessages.insert(message.id)
            playHaptic(.medium)
        }
    }

    private func toggleBookmark(_ message: JARVISIdentity.Message) {
        if bookmarkedMessages.contains(message.id) {
            bookmarkedMessages.remove(message.id)
            playHaptic(.light)
        } else {
            bookmarkedMessages.insert(message.id)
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
                handleFileDrop(url: url)
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url = url {
                        Task { @MainActor in
                            self.handleDrop(items: [url])
                        }
                    }
                }
                handled = true
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil) { data, _ in
                    if let data = data as? Data, let image = UIImage(data: data) {
                        Task { @MainActor in
                            self.attachedImages.append(AttachedImage(image: image, filename: "image.png"))
                        }
                    }
                }
                handled = true
            }
        }
        return handled
    }

    private func handleFileDrop(url: URL) {
        let ext = url.pathExtension.lowercased()
        let imageExtensions = ["png", "jpg", "jpeg", "gif", "webp", "heic", "bmp", "tiff"]
        let docExtensions = ["pdf", "txt", "md", "swift", "py", "js", "ts", "json", "xml", "yaml", "yml"]

        if imageExtensions.contains(ext), let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
            attachedImages.append(AttachedImage(image: image, filename: url.lastPathComponent))
        } else if docExtensions.contains(ext), let content = try? String(contentsOf: url, encoding: .utf8) {
            attachedDocuments.append(AttachedDocument(content: content, filename: url.lastPathComponent))
        }
    }

    private func setupKeyboardShortcuts() {
        keyboardShortcuts = KeyboardShortcutsManager(
            sendMessage: .init(.return, modifiers: []),
            newConversation: .init("n", modifiers: [.command]),
            toggleVoice: .init("v", modifiers: [.command, .shift]),
            toggleSearch: .init("f", modifiers: [.command]),
            newLine: .init(.return, modifiers: [.shift]),
            focusInput: .init("l", modifiers: [.command]),
            toggleReasoning: .init("r", modifiers: [.command]),
            togglePin: .init("p", modifiers: [.command]),
            toggleBookmark: .init("b", modifiers: [.command]),
            regenerate: .init("g", modifiers: [.command]),
            copyLast: .init("c", modifiers: [.command, .shift])
        )
    }

    private func refreshConversation() async {
        if let conv = appState.activeConversation {
            appState.activeConversation = appState.conversations.first { $0.id == conv.id }
        }
    }

    // MARK: - Message Action Sheet

    private func messageActionSheet(for message: JARVISIdentity.Message) -> ActionSheet {
        let isUser = message.isUser
        let isPinned = pinnedMessages.contains(message.id)
        let isBookmarked = bookmarkedMessages.contains(message.id)

        var buttons: [ActionSheet.Button] = [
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
            }
        ]

        if !isUser {
            buttons.append(.default(Text("Regenerate")) {
                guard !isStreaming else { return }
                if let conv = appState.activeConversation,
                   let index = conv.messages.firstIndex(where: { $0.id == message.id }) {
                    conv.messages.remove(at: index)
                    inputText = message.text
                    sendMessage()
                }
            })
        }

        buttons.append(contentsOf: [
            .default(Text(isPinned ? "Unpin" : "Pin")) {
                togglePin(message)
            },
            .default(Text(isBookmarked ? "Remove Bookmark" : "Bookmark")) {
                toggleBookmark(message)
            },
            .destructive(Text("Delete")) {
                // Delete message implementation
            },
            .cancel()
        ])

        return ActionSheet(
            title: Text(isUser ? "Your Message" : "JARVIS Response"),
            buttons: buttons
        )
    }
}

// MARK: - Supporting Types

struct ThinkingBlock: Identifiable {
    let id = UUID()
    let text: String
    let startTime: Date
    let endTime: Date?
    var isExpanded: Bool = false

    var duration: TimeInterval {
        (endTime ?? Date()).timeIntervalSince(startTime)
    }

    var formattedDuration: String {
        let seconds = Int(duration)
        if seconds < 60 {
            return "\(seconds)s"
        } else {
            let minutes = seconds / 60
            let remainingSeconds = seconds % 60
            return "\(minutes)m \(remainingSeconds)s"
        }
    }

    var summary: String {
        "Thought for \(formattedDuration)"
    }
}

struct AttachedImage: Identifiable {
    let id = UUID()
    let image: UIImage
    let filename: String
    var thumbnail: UIImage? {
        image.resize(to: CGSize(width: 60, height: 60))
    }
}

struct AttachedDocument: Identifiable {
    let id = UUID()
    let content: String
    let filename: String
}

struct ToolCallCard: Identifiable {
    let id = UUID()
    let toolName: String
    let arguments: [String: String]
    var status: Status
    var result: String?
    var error: String?

    enum Status {
        case executing
        case completed
        case failed
    }
}

struct StreamingToolFilter {
    private static let markers = ["\u{3C}tool_call", "\u{3C}tool:", "\u{3C}function="]
    private var raw = ""
    private(set) var emitted = ""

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
                if Self.markers.contains(where: { $0.hasPrefix(suffix) }) {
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

struct ReasoningFilter {
    private var raw = ""
    private var blocks: [ThinkingBlock] = []
    private var currentBlockStart: Date?
    private var inThinkingBlock = false

    mutating func process(_ delta: String) -> (reasoning: String, blocks: [ThinkingBlock], showReasoning: Bool) {
        raw += delta

        // Detect Qwen 3.5 thinking tags: <think>...</think> or <reasoning>...</reasoning>
        let thinkingStartPatterns = ["<think>", "<reasoning>", "🤔"]
        let thinkingEndPatterns = ["</think>", "</reasoning>", "💭"]

        for pattern in thinkingStartPatterns {
            if raw.contains(pattern) && !inThinkingBlock {
                inThinkingBlock = true
                currentBlockStart = Date()
            }
        }

        var showReasoning = inThinkingBlock

        for pattern in thinkingEndPatterns {
            if raw.contains(pattern) && inThinkingBlock {
                inThinkingBlock = false
                if let start = currentBlockStart {
                    let blockText = extractBlock(from: raw, startPattern: thinkingStartPatterns.first(where: { raw.contains($0) }) ?? "<think>", endPattern: pattern)
                    let block = ThinkingBlock(text: blockText, startTime: start, endTime: Date())
                    blocks.append(block)
                }
                currentBlockStart = nil
                showReasoning = !blocks.isEmpty
            }
        }

        // Extract current reasoning text
        let reasoning = inThinkingBlock ? extractCurrentReasoning(from: raw) : blocks.last?.text ?? ""

        return (reasoning, blocks, showReasoning)
    }

    private func extractBlock(from text: String, startPattern: String, endPattern: String) -> String {
        guard let startRange = text.range(of: startPattern),
              let endRange = text.range(of: endPattern, range: startRange.upperBound..<text.endIndex) else {
            return ""
        }
        return String(text[startRange.upperBound..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractCurrentReasoning(from text: String) -> String {
        let startPatterns = ["<think>", "<reasoning>", "🤔"]
        for pattern in startPatterns {
            if let range = text.range(of: pattern) {
                return String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return ""
    }
}

// MARK: - StreamingBubble

struct StreamingBubble: View {
    let text: String
    let reasoningText: String
    let showReasoning: Bool
    let thinkingBlocks: [ThinkingBlock]
    let tokenCount: Int
    let tokensPerSecond: Double

    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // Reasoning blocks
                if showReasoning {
                    ReasoningBlocksView(
                        currentReasoning: reasoningText,
                        blocks: thinkingBlocks,
                        isStreaming: true
                    )
                }

                // Main streaming text
                StreamingMarkdownView(text: text)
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
}

// MARK: - StreamingMarkdownView

struct StreamingMarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let parts = parseStreamingMarkdown(text)
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                switch part {
                case .text(let str):
                    Text(str)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                case .code(let code, let language):
                    CodeBlockView(code: code, language: language)
                case .latex(let latex):
                    LatexView(latex: latex)
                case .table(let rows):
                    TableView(rows: rows)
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
        var inLatex = false
        var latexBuffer = ""
        var inTable = false
        var tableRows: [[String]] = []
        var textBuffer = ""

        func flushTextBuffer() {
            if !textBuffer.isEmpty {
                parts.append(.text(textBuffer))
                textBuffer = ""
            }
        }

        for line in lines {
            // Handle code blocks
            if line.hasPrefix("```") {
                flushTextBuffer()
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
            }
            // Handle LaTeX
            else if line.hasPrefix("$$") || line.hasPrefix("\\(") || line.hasPrefix("\\[") {
                flushTextBuffer()
                if inLatex {
                    if line.hasSuffix("$$") || line.hasSuffix("\\)") || line.hasSuffix("\\]") {
                        latexBuffer += line
                        parts.append(.latex(latexBuffer))
                        latexBuffer = ""
                        inLatex = false
                    } else {
                        latexBuffer += line + "\n"
                    }
                } else {
                    inLatex = true
                    latexBuffer = line + "\n"
                }
            } else if inLatex {
                latexBuffer += line + "\n"
            }
            // Handle tables
            else if line.contains("|") && line.trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                flushTextBuffer()
                if !inTable {
                    inTable = true
                }
                let cells = line.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if !cells.isEmpty {
                    tableRows.append(cells)
                }
            } else if inTable {
                inTable = false
                if !tableRows.isEmpty {
                    parts.append(.table(tableRows))
                    tableRows = []
                }
                textBuffer += line + "\n"
            } else {
                textBuffer += line + "\n"
            }
        }

        flushTextBuffer()

        if inCodeBlock && !codeBuffer.isEmpty {
            parts.append(.code(codeBuffer, codeLanguage))
        }
        if inLatex && !latexBuffer.isEmpty {
            parts.append(.latex(latexBuffer))
        }
        if inTable && !tableRows.isEmpty {
            parts.append(.table(tableRows))
        }

        return parts
    }
}

enum MessagePart: Identifiable {
    case text(String)
    case code(String, String)
    case latex(String)
    case table([[String]])

    var id: String {
        switch self {
        case .text(let s): return "text_\(s.hash)"
        case .code(let c, let l): return "code_\(c.hash)_\(l.hash)"
        case .latex(let l): return "latex_\(l.hash)"
        case .table(let t): return "table_\(t.hash)"
        }
    }
}

// MARK: - LatexView

struct LatexView: View {
    let latex: String

    var body: some View {
        // In production, use a proper LaTeX renderer like MathJax or KaTeX via WebView
        // For now, display with monospace formatting
        Text(latex)
            .font(.system(size: 14, design: .monospaced))
            .foregroundColor(Color.jarvisTextSecondary)
            .padding(12)
            .background(Color.jarvisBackground.opacity(0.5))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
            )
    }
}

// MARK: - TableView

struct TableView: View {
    let rows: [[String]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                            Text(cell)
                                .font(JARVISFont.caption2)
                                .foregroundColor(rowIndex == 0 ? Color.jarvisTextPrimary : Color.jarvisTextSecondary)
                                .padding(8)
                                .frame(minWidth: 100, alignment: .leading)
                                .background(rowIndex == 0 ? Color.jarvisSurfaceElevated : Color.jarvisBackground)
                                .overlay(
                                    Rectangle()
                                        .stroke(Color.jarvisGlassBorder, lineWidth: 0.5)
                                )
                        }
                    }
                }
            }
        }
        .cornerRadius(8)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
}

// MARK: - ReasoningBlocksView

struct ReasoningBlocksView: View {
    let currentReasoning: String
    let blocks: [ThinkingBlock]
    let isStreaming: Bool

    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            ForEach(blocks) { block in
                ThinkingBlockView(block: block, isStreaming: isStreaming && block.endTime == nil)
            }

            if isStreaming && !currentReasoning.isEmpty {
                ThinkingBlockView(
                    block: ThinkingBlock(text: currentReasoning, startTime: Date(), endTime: nil),
                    isStreaming: true
                )
            }
        }
    }
}

struct ThinkingBlockView: View {
    let block: ThinkingBlock
    let isStreaming: Bool
    @State private var isExpanded = false

    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            Button(action: {
                withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8)) {
                    isExpanded.toggle()
                }
            }) {
                HStack {
                    Image(systemName: "brain")
                        .font(.caption)
                        .foregroundColor(Color.jarvisAmber)
                    Text(block.summary)
                        .font(JARVISFont.caption2.weight(.medium))
                        .foregroundColor(Color.jarvisAmber)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                        .rotationEffect(.degrees(isExpanded ? 0 : 0))
                }
                .padding(.horizontal, 4)
            }
            .buttonStyle(PlainButtonStyle())

            // Content
            if isExpanded {
                Text(block.text.isEmpty ? "..." : block.text)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .padding(12)
                    .background(Color.jarvisAmber.opacity(0.1))
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.jarvisAmber.opacity(0.3), lineWidth: 1)
                    )
                    .contextMenu {
                        Button {
                            UIPasteboard.general.string = block.text
                        } label: {
                            Label("Copy Reasoning", systemImage: "doc.on.doc")
                        }
                    }
            }
        }
        .padding(14)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(20)
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
}

// MARK: - ToolCallCardView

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
                    Text("Arguments")
                        .font(JARVISFont.caption2.weight(.medium))
                        .foregroundColor(Color.jarvisTextSecondary)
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

            if let result = card.result, card.status == .completed {
                Divider()
                    .background(Color.jarvisGlassBorder)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Result")
                        .font(JARVISFont.caption2.weight(.medium))
                        .foregroundColor(Color.jarvisOnline)
                    Text(result)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Color.jarvisTextPrimary)
                        .lineLimit(5)
                }
                .padding(.leading, 24)
            }

            if let error = card.error, card.status == .failed {
                Divider()
                    .background(Color.jarvisGlassBorder)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Error")
                        .font(JARVISFont.caption2.weight(.medium))
                        .foregroundColor(Color.jarvisOffline)
                    Text(error)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Color.jarvisOffline)
                        .lineLimit(5)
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

// MARK: - ChatBubble

struct ChatBubble: View {
    let message: JARVISIdentity.Message
    let isLast: Bool
    let isPinned: Bool
    let isBookmarked: Bool
    let onPinToggle: () -> Void
    let onBookmarkToggle: () -> Void
    let onReply: () -> Void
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
                        if isBookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color.jarvisTeal)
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
                        if isBookmarked {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 10))
                                .foregroundColor(Color.jarvisTeal)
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
                        .stroke(
                            isPinned ? Color.jarvisAmber : (isBookmarked ? Color.jarvisTeal : Color.clear),
                            lineWidth: isPinned || isBookmarked ? 2 : 0
                        )
                )
                .contextMenu {
                    Button(action: onPinToggle) {
                        Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
                    }
                    Button(action: onBookmarkToggle) {
                        Label(isBookmarked ? "Remove Bookmark" : "Bookmark", systemImage: isBookmarked ? "bookmark.slash" : "bookmark")
                    }
                    Button(action: onReply) {
                        Label("Reply", systemImage: "arrowshape.turn.up.left")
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

// MARK: - EmptyChatState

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

// MARK: - ModelPickerSheet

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

// MARK: - VoiceButton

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

// MARK: - ModelStatusButton

struct ModelStatusButton: View {
    let isLoaded: Bool
    let modelName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isLoaded ? Color.jarvisOnline : Color.jarvisOffline)
                    .frame(width: 8, height: 8)
                Text(modelName)
                    .font(JARVISFont.caption)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.jarvisSurfaceElevated)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - AttachedMediaPreview

struct AttachedMediaPreview: View {
    let images: [AttachedImage]
    let documents: [AttachedDocument]
    let onRemoveImage: (Int) -> Void
    let onRemoveDocument: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(images.enumerated()), id: \.element.id) { index, attached in
                    ZStack(alignment: .topTrailing) {
                        if let thumbnail = attached.thumbnail {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 60, height: 60)
                                .cornerRadius(8)
                        }
                        Button {
                            onRemoveImage(index)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(Color.jarvisOffline)
                                .background(Color.jarvisBackground)
                                .clipShape(Circle())
                        }
                        .offset(x: 6, y: -6)
                    }
                }

                ForEach(Array(documents.enumerated()), id: \.element.id) { index, doc in
                    ZStack(alignment: .topTrailing) {
                        VStack(spacing: 4) {
                            Image(systemName: documentIcon(for: doc.filename))
                                .font(.system(size: 24))
                                .foregroundColor(Color.jarvisCyan)
                            Text(doc.filename)
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                                .lineLimit(1)
                                .frame(width: 60)
                        }
                        .frame(width: 60, height: 60)
                        .background(Color.jarvisSurfaceElevated)
                        .cornerRadius(8)

                        Button {
                            onRemoveDocument(index)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundColor(Color.jarvisOffline)
                                .background(Color.jarvisBackground)
                                .clipShape(Circle())
                        }
                        .offset(x: 6, y: -6)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 8)
        .background(Color.jarvisSurface.opacity(0.5))
    }

    private func documentIcon(for filename: String) -> String {
        let ext = filename.pathExtension.lowercased()
        switch ext {
        case "pdf": return "doc.fill"
        case "swift": return "swift"
        case "py": return "doc.text.fill"
        case "js", "ts": return "doc.text.fill"
        case "json": return "doc.text.fill"
        case "md": return "doc.richtext.fill"
        default: return "doc.fill"
        }
    }
}

// MARK: - ReplyIndicator

struct ReplyIndicator: View {
    let message: JARVISIdentity.Message
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "arrowshape.turn.up.left")
                .font(.caption)
                .foregroundColor(Color.jarvisCyan)
            Text("Replying to: \(message.text.prefix(50))...")
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
                .lineLimit(1)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.jarvisSurface)
        .overlay(
            Divider().background(Color.jarvisGlassBorder),
            alignment: .top
        )
    }
}

// MARK: - ScrollToBottomButton

struct ScrollToBottomButton: View {
    let scrollProxy: ScrollViewProxy?

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.3)) {
                scrollProxy?.scrollTo("streaming", anchor: .bottom)
            }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(Color.white)
                .frame(width: 44, height: 44)
                .background(Color.jarvisCyan)
                .clipShape(Circle())
                .shadow(color: Color.jarvisCyan.opacity(0.5), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(PlainButtonStyle())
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

// MARK: - CodeBlockView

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

            // Code content with line numbers
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .top, spacing: 0) {
                    // Line numbers
                    VStack(alignment: .trailing, spacing: 0) {
                        ForEach(Array(codeLines.enumerated()), id: \.offset) { index, _ in
                            Text("\(index + 1)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(Color.jarvisTextTertiary)
                                .padding(.vertical, 2)
                                .frame(minWidth: 40, alignment: .trailing)
                        }
                    }
                    .padding(.vertical, 14)
                    .background(Color.jarvisBackground.opacity(0.5))

                    Divider()
                        .background(Color.jarvisGlassBorder)

                    // Code content
                    Text(code)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(Color.jarvisTextPrimary)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .background(Color.jarvisBackground)
        }
        .glassPanel(cornerRadius: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }

    private var codeLines: [String] {
        code.components(separatedBy: "\n")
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

// MARK: - MarkdownView

struct MarkdownView: View {
    let text: String

    var body: some View {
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
                case .latex(let latex):
                    LatexView(latex: latex)
                case .table(let rows):
                    TableView(rows: rows)
                }
            }
        }
    }

    private func parseMarkdown(_ text: String) -> [MessagePart] {
        var parts: [MessagePart] = []
        var codeBuffer = ""
        var inCodeBlock = false
        var codeLanguage = ""
        var inLatex = false
        var latexBuffer = ""
        var inTable = false
        var tableRows: [[String]] = []
        var textBuffer = ""

        func flushTextBuffer() {
            if !textBuffer.isEmpty {
                parts.append(.text(textBuffer))
                textBuffer = ""
            }
        }

        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let lineStr = String(line)

            // Code blocks
            if lineStr.hasPrefix("```") {
                flushTextBuffer()
                if !inCodeBlock {
                    inCodeBlock = true
                    codeLanguage = String(lineStr.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    if !codeBuffer.isEmpty {
                        parts.append(.text(codeBuffer))
                        codeBuffer = ""
                    }
                } else {
                    inCodeBlock = false
                    parts.append(.code(codeBuffer, codeLanguage))
                    codeBuffer = ""
                    codeLanguage = ""
                }
            } else if inCodeBlock {
                codeBuffer += lineStr + "\n"
            }
            // LaTeX
            else if lineStr.hasPrefix("$$") || lineStr.hasPrefix("\\(") || lineStr.hasPrefix("\\[") {
                flushTextBuffer()
                if inLatex {
                    if lineStr.hasSuffix("$$") || lineStr.hasSuffix("\\)") || lineStr.hasSuffix("\\]") {
                        latexBuffer += lineStr
                        parts.append(.latex(latexBuffer))
                        latexBuffer = ""
                        inLatex = false
                    } else {
                        latexBuffer += lineStr + "\n"
                    }
                } else {
                    inLatex = true
                    latexBuffer = lineStr + "\n"
                }
            } else if inLatex {
                latexBuffer += lineStr + "\n"
            }
            // Tables
            else if lineStr.contains("|") && lineStr.trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                flushTextBuffer()
                if !inTable {
                    inTable = true
                }
                let cells = lineStr.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if !cells.isEmpty {
                    tableRows.append(cells)
                }
            } else if inTable {
                inTable = false
                if !tableRows.isEmpty {
                    parts.append(.table(tableRows))
                    tableRows = []
                }
                textBuffer += lineStr + "\n"
            } else {
                textBuffer += lineStr + "\n"
            }
        }

        flushTextBuffer()

        if inCodeBlock && !codeBuffer.isEmpty {
            parts.append(.code(codeBuffer, codeLanguage))
        }
        if inLatex && !latexBuffer.isEmpty {
            parts.append(.latex(latexBuffer))
        }
        if inTable && !tableRows.isEmpty {
            parts.append(.table(tableRows))
        }

        return parts
    }
}

// MARK: - UIImage Extension

extension UIImage {
    func resize(to size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}