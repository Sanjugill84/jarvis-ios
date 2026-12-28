//
//  PremiumChatView.swift
//  JARVISApp
//
//  CHAT — Premium conversational interface with streaming responses,
//  rich Markdown, code highlighting, tool execution cards, voice input,
//  speech output, cancel/retry, conversation history, and model context.
//

import SwiftUI
import AVFoundation

struct PremiumChatView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var toolManager: JARVISToolManager

    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingVoice = false
    @State private var scrollProxy: ScrollViewProxy?
    @State private var showingModelPicker = false
    @State private var isSpeaking = false

    // Tool call cards shown during streaming
    @State private var activeToolCalls: [ToolCallCard] = []

    var body: some View {
        ZStack {
            Color.jarvisBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                // MARK: - Chat Header
                chatHeader

                Divider()
                    .background(Color.jarvisGlassBorder)

                // MARK: - Messages
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if let conv = appState.activeConversation {
                                ForEach(Array(conv.messages.enumerated()), id: \.element.id) { index, message in
                                    ChatBubble(message: message, isLast: index == conv.messages.count - 1)
                                }

                                if isStreaming {
                                    StreamingBubble(text: streamingText)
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
                    .onChange(of: isStreaming) { _ in
                        withAnimation(.easeOut(duration: 0.3)) {
                            scrollProxy?.scrollTo("streaming", anchor: .bottom)
                        }
                    }
                    .onAppear {
                        scrollProxy = proxy
                    }
                }

                Divider()
                    .background(Color.jarvisGlassBorder)

                // MARK: - Input Area
                chatInputArea
            }
        }
        .navigationTitle("")
        .navigationBarHidden(true)
        .onAppear {
            ensureActiveConversation()
        }
        .onChange(of: appState.activeConversation) { _ in
            ensureActiveConversation()
        }
    }

    // MARK: - Header

    private var chatHeader: some View {
        HStack(spacing: 14) {
            Button {
                // Open conversation picker / new conversation
                appState.startNewConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(Color.jarvisCyan)
            }

            VStack(alignment: .leading, spacing: 2) {
                if let conv = appState.activeConversation {
                    Text(conv.title)
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("\(conv.messages.count) messages • \(conv.modelId ?? "Local model")")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                } else {
                    Text("New Conversation")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                }
            }

            Spacer()

            // Model status + voice toggle
            HStack(spacing: 12) {
                VoiceButton(isActive: showingVoice, isListening: appState.voiceManager.isListening) {
                    toggleVoice()
                }

                ModelStatusButton(isLoaded: appState.inferenceManager.isModelLoaded) {
                    showingModelPicker = true
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.jarvisSurface)
    }

    // MARK: - Input Area

    private var chatInputArea: some View {
        VStack(spacing: 0) {
            // Tool call in-progress indicator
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
                // Voice button
                VoiceButton(
                    isActive: showingVoice,
                    isListening: appState.voiceManager.isListening,
                    size: 44
                ) {
                    toggleVoice()
                }

                // Text input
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

                // Send button
                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 30, weight: .medium))
                        .foregroundColor(
                            (inputText.isEmpty || isStreaming)
                            ? Color.jarvisTextTertiary
                            : Color.jarvisCyan
                        )
                }
                .disabled(inputText.isEmpty || isStreaming)
                .scaleEffect((inputText.isEmpty || isStreaming) ? 0.9 : 1.0)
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
        } else {
            showingVoice = true
            appState.voiceManager.startListening { text in
                inputText = text
                if !text.isEmpty && !isStreaming {
                    sendMessage()
                }
            }
        }
    }

    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isStreaming,
              let conv = appState.activeConversation else { return }

        let userMessage = Message(text: inputText, isUser: true)

        // Save user message via MainActor-isolated MemoryManager
        Task { @MainActor in
            appState.memoryManager.addMessage(userMessage, to: conv)
        }

        inputText = ""
        isStreaming = true
        streamingText = ""
        activeToolCalls.removeAll()

        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let model = appState.currentModel

                for try await chunk in appState.inferenceManager.streamChat(
                    messages: messages,
                    systemPrompt: appState.activeConversation?.systemPrompt,
                    model: model,
                    connectionMode: appState.connectionMode,
                    enableToolCalling: true
                ) {
                    // Detect tool call markers in stream
                    if let toolCall = parseToolCallMarker(chunk) {
                        await MainActor.run {
                            activeToolCalls.append(toolCall)
                        }
                    } else {
                        await MainActor.run {
                            streamingText += chunk
                        }
                    }
                }

                // Save assistant message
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
                }
            } catch {
                await MainActor.run {
                    streamingText = "Error: \(error.localizedDescription)"
                    isStreaming = false
                }
            }
        }
    }

    private func parseToolCallMarker(_ chunk: String) -> ToolCallCard? {
        // Look for tool call invocation patterns in streamed output
        // Format: [TOOL:toolName]args[/TOOL]
        guard chunk.contains("[TOOL:") else { return nil }
        let pattern = #"\[TOOL:([^\]]+)\](.*?)\[/TOOL\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: chunk, options: [], range: NSRange(chunk.startIndex..., in: chunk)) else {
            return nil
        }
        let toolName = (chunk as NSString).substring(with: match.range(at: 1))
        let args = (chunk as NSString).substring(with: match.range(at: 2))
        return ToolCallCard(toolName: toolName, args: args, status: .executing)
    }

    private func speakText(_ text: String) {
        appState.voiceManager.speak(text)
        isSpeaking = true
    }
}

// MARK: - Subviews

private struct EmptyChatState: View {
    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 60, weight: .ultraLight))
                .foregroundColor(Color.jarvisTextTertiary)

            VStack(spacing: 8) {
                Text("Start a conversation")
                    .font(JARVISFont.title)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text("Ask JARVIS anything — local or remote, online or offline.")
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 40)
    }
}

// MARK: - Chat Bubble

struct ChatBubble: View {
    let message: Message
    let isLast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if message.isUser {
                Spacer(minLength: 60)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(renderMessage(message.text))
                        .font(JARVISFont.body)
                        .foregroundColor(Color.white)
                        .padding(14)
                        .background(
                            LinearGradient(
                                colors: [Color.jarvisCyan, Color.jarvisTeal],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(20)
                        .shadow(color: Color.jarvisCyan.opacity(0.3), radius: 10, x: 0, y: 4)
                    Text(message.timestamp, style: .time)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(renderMessage(message.text))
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .padding(14)
                        .background(Color.jarvisSurfaceElevated)
                        .cornerRadius(20)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                        )
                    HStack(spacing: 6) {
                        Text(message.timestamp, style: .time)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Color.jarvisTextTertiary)
                        if let model = message.modelUsed, !model.isEmpty {
                            Text(model)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color.jarvisCyan)
                        }
                        if let latency = message.latencyMs {
                            Text("\(Int(latency))ms")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color.jarvisTextTertiary)
                        }
                    }
                }
                Spacer(minLength: 60)
            }
        }
        .padding(.vertical, 6)
    }

    private func renderMessage(_ text: String) -> some View {
        // Basic Markdown rendering with code block detection
        VStack(alignment: .leading, spacing: 8) {
            let parts = parseMarkdown(text)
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

    private func parseMarkdown(_ text: String) -> [MessagePart] {
        var parts: [MessagePart] = []
        let lines = text.components(separatedBy: "\n")
        var inCodeBlock = false
        var codeBuffer = ""
        var codeLanguage = ""

        for line in lines {
            if line.hasPrefix("```") {
                if inCodeBlock {
                    parts.append(.code(code: codeBuffer, language: codeLanguage))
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
            parts.append(.code(code: codeBuffer, language: codeLanguage))
        }
        return parts
    }
}

enum MessagePart {
    case text(String)
    case code(String, String)
}

// MARK: - Streaming Bubble

struct StreamingBubble: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(renderStreaming(text))
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .padding(14)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(20)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                HStack {
                    Image(systemName: "dot.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(Color.jarvisCyan)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: text.count)
                    Text("JARVIS is thinking…")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            }
            Spacer(minLength: 60)
        }
        .padding(.vertical, 6)
        .id("streaming")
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
                    CodeBlockView(code: code, language: code)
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
                    parts.append(.code(code: codeBuffer, language: codeLanguage))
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
            parts.append(.code(code: codeBuffer, language: codeLanguage))
        }
        return parts
    }
}

// MARK: - Code Block View

struct CodeBlockView: View {
    let code: String
    let language: String

    @State private var isCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(language.isEmpty ? "Swift" : language.capitalized)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color.jarvisTextSecondary)
                Spacer()
                Button(action: {
                    UIPasteboard.general.string = code
                    isCopied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                        isCopied = false
                    }
                }) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(isCopied ? Color.jarvisTeal : Color.jarvisCyan)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(JARVISFont.monospace)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }
            .background(Color.jarvisSurface)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.jarvisGlassBorder, lineWidth: 1)
            )
        }
    }
}

// MARK: - Voice Button

struct VoiceButton: View {
    let isActive: Bool
    let isListening: Bool
    let size: CGFloat
    let action: () -> Void

    init(isActive: Bool, isListening: Bool, size: CGFloat = 36, action: @escaping () -> Void) {
        self.isActive = isActive
        self.isListening = isListening
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isListening ? Color.red.opacity(0.15) : Color.jarvisSurfaceElevated)
                    .frame(width: size, height: size)
                    .overlay(
                        Circle()
                            .stroke(isListening ? Color.red : Color.jarvisGlassBorder, lineWidth: 1)
                    )

                Image(systemName: isListening ? "mic.fill" : "mic")
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundColor(isListening ? Color.red : Color.jarvisTextPrimary)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .scaleEffect(isListening ? 1.05 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isListening)
    }
}

// MARK: - Model Status Button

struct ModelStatusButton: View {
    let isLoaded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isLoaded ? Color.jarvisOnline : Color.jarvisOffline)
                    .frame(width: 6, height: 6)
                Text(isLoaded ? "Local" : "No Model")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.jarvisTextSecondary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Color.jarvisTextTertiary)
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

// MARK: - Tool Call Card

struct ToolCallCard: Identifiable {
    let id = UUID()
    let toolName: String
    let args: String
    var status: ToolCallStatus
}

enum ToolCallStatus {
    case executing, completed, failed
}

struct ToolCallCardView: View {
    let card: ToolCallCard

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.jarvisCyan.opacity(0.15))
                .frame(width: 32, height: 32)
                .overlay(
                    Image(systemName: "wrench.and.screwdriver")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.jarvisCyan)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(card.toolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(card.args.count > 40 ? String(card.args.prefix(40)) + "…" : card.args)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(Color.jarvisTextSecondary)
                    .lineLimit(1)
            }

            Spacer()

            if card.status == .executing {
                ProgressView()
                    .scaleEffect(0.7)
                    .tint(Color.jarvisCyan)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(Color.jarvisTeal)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.jarvisSurface)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.jarvisGlassBorder, lineWidth: 1)
        )
    }
}
