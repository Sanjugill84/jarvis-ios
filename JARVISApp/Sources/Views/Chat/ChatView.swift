import SwiftUI

/// Main chat interface with streaming responses, voice, and persistent history
struct ChatView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var voiceManager: VoiceManager
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingVoice = false
    @State private var scrollToBottom = false

    var body: some View {
        VStack(spacing: 0) {
            // Conversation header
            conversationHeader

            Divider()

            // Messages
            messagesSection

            Divider()

            // Input area
            inputSection
        }
        .navigationTitle("JARVIS")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                modelStatusIndicator
            }
        }
        .onAppear {
            ensureActiveConversation()
        }
    }

    // MARK: - Conversation Header

    private var conversationHeader: some View {
        HStack {
            if let conv = appState.activeConversation {
                VStack(alignment: .leading, spacing: 2) {
                    Text(conv.title)
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                        .lineLimit(1)
                    
                    if let model = appState.currentModel {
                        Text(model.name)
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                }
                
                Spacer()
                
                Button("New") { 
                    appState.startNewConversation()
                }
                .font(JARVISFont.caption)
                .buttonStyle(.bordered)
                .controlSize(.small)
            } else {
                Text("No Conversation")
                    .font(JARVISFont.headline)
                    .foregroundColor(Color.jarvisTextSecondary)
                Spacer()
                Button("New") { 
                    appState.startNewConversation()
                }
                .font(JARVISFont.caption)
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.jarvisSurface)
    }

    // MARK: - Messages Section

    private var messagesSection: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if let conv = appState.activeConversation {
                        ForEach(conv.messages) { message in
                            MessageBubble(message: message)
                                .id(message.id)
                        }
                        
                        if isStreaming {
                            MessageBubble(
                                message: Message(text: streamingText, isUser: false)
                            )
                            .id("streaming")
                        }
                    } else {
                        EmptyChatState()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .onChange(of: isStreaming) { _, _ in
                if isStreaming {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("streaming", anchor: .bottom)
                    }
                }
            }
            .onChange(of: appState.activeConversation?.messages.count) { _, _ in
                if let lastMessage = appState.activeConversation?.messages.last {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    // MARK: - Input Section

    private var inputSection: some View {
        HStack(spacing: 10) {
            // Voice button
            Button(action: toggleVoice) {
                Image(systemName: showingVoice ? "mic.fill" : "mic")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundColor(showingVoice ? Color.jarvisOffline : Color.jarvisTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(showingVoice ? Color.jarvisOffline.opacity(0.15) : Color.jarvisSurfaceElevated)
                    )
                    .overlay(
                        Circle()
                            .stroke(showingVoice ? Color.jarvisOffline : Color.jarvisGlassBorder, lineWidth: 1)
                    )
                    .symbolEffect(.pulse, options: showingVoice ? .repeating : .nonRepeating, value: showingVoice)
            }
            .disabled(!appState.voiceEnabled || voiceManager.isListening)
            .scaleEffect(voiceManager.isListening ? 1.1 : 1.0)
            .animation(.spring(response: 0.2), value: voiceManager.isListening)

            // Text input
            TextField("Type a message...", text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisTextPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.jarvisSurfaceElevated)
                .cornerRadius(22)
                .lineLimit(1...5)
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                )

            // Send button
            Button(action: sendMessage) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStreaming ? Color.jarvisTextTertiary : Color.jarvisCyan)
            }
            .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isStreaming)
            .scaleEffect(isStreaming ? 0.9 : 1.0)
            .animation(.spring(response: 0.15), value: isStreaming)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.jarvisSurface)
    }

    // MARK: - Model Status Indicator

    private var modelStatusIndicator: some View {
        HStack(spacing: 6) {
            if appState.inferenceManager.isModelLoaded {
                Circle()
                    .fill(Color.jarvisOnline)
                    .frame(width: 8, height: 8)
                Text(appState.currentModel?.name ?? "Model Loaded")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .lineLimit(1)
            } else {
                Circle()
                    .fill(Color.jarvisOffline)
                    .frame(width: 8, height: 8)
                Text("No Model")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.jarvisSurfaceElevated)
        .cornerRadius(12)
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
            Task { await voiceManager.stopListening() }
            showingVoice = false
        } else {
            showingVoice = true
            Task { await voiceManager.startListening { text in
                inputText = text
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    sendMessage()
                }
            } }
        }
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }

        let userMessage = Message(text: text, isUser: true, role: .user)

        // Save user message
        if let conv = appState.activeConversation {
            appState.memoryManager.addMessage(userMessage, to: conv)
        }

        inputText = ""
        isStreaming = true
        streamingText = ""
        showingVoice = false

        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let loadedModel = appState.currentModel
                let modelInfo = loadedModel?.toModelInfo()

                for try await chunk in appState.inferenceManager.streamChat(
                    messages: messages,
                    systemPrompt: appState.activeConversation?.systemPrompt,
                    model: modelInfo,
                    connectionMode: appState.connectionMode
                ) {
                    streamingText += chunk
                }

                // Save assistant message
                if let conv = appState.activeConversation {
                    let assistantMsg = Message(
                        text: streamingText,
                        isUser: false,
                        modelUsed: loadedModel?.name,
                        latencyMs: appState.inferenceManager.inferenceLatencyMs,
                        role: .assistant
                    )
                    appState.memoryManager.addMessage(assistantMsg, to: conv)
                }
            } catch {
                streamingText = "Error: \(error.localizedDescription)"
            }
            isStreaming = false
        }
    }
}

// MARK: - Supporting Views

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isUser {
                Spacer(minLength: 50)
            }

            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 4) {
                // Avatar for assistant
                if !message.isUser {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.jarvisCyan)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Image(systemName: "brain.head.profile")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Color.jarvisBackground)
                            )
                        Text("JARVIS")
                            .font(JARVISFont.caption2.weight(.medium))
                            .foregroundColor(Color.jarvisTextSecondary)
                    }
                }

                Text(message.text)
                    .font(JARVISFont.body)
                    .foregroundColor(message.isUser ? .white : Color.jarvisTextPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(message.isUser ? Color.jarvisCyan : Color.jarvisSurfaceElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(message.isUser ? Color.clear : Color.jarvisGlassBorder, lineWidth: 1)
                    )

                // Metadata
                HStack(spacing: 8) {
                    Text(message.timestamp, style: .time)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)

                    if let model = message.modelUsed, !message.isUser {
                        Text(model)
                            .font(JARVISFont.caption2)
                            .foregroundColor(Color.jarvisTeal)
                    }

                    if let latency = message.latencyMs, !message.isUser {
                        Text("\(Int(latency))ms")
                            .font(JARVISFont.caption2.monospaced())
                            .foregroundColor(Color.jarvisTextTertiary)
                    }

                    // tokensPerSecond not available on Message
                    // if let tps = message.tokensPerSecond, !message.isUser {
                    //     Text("\(String(format: "%.1f", tps)) tok/s")
                    //         .font(JARVISFont.caption2.monospaced())
                    //         .foregroundColor(Color.jarvisCyan)
                    // }
                }
                .padding(.horizontal, 4)
            }

            if !message.isUser {
                Spacer(minLength: 50)
            }
        }
    }
}

struct EmptyChatState: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 48))
                .foregroundColor(Color.jarvisTextTertiary)

            Text("Start a conversation")
                .font(JARVISFont.title3)
                .foregroundColor(Color.jarvisTextSecondary)

            Text("Select a model from Brain tab or use the remote JARVIS VM")
                .font(JARVISFont.caption)
                .foregroundColor(Color.jarvisTextTertiary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 60)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ChatView()
    }
    .environmentObject(AppState.shared)
    .environmentObject(VoiceManager.shared)
    .preferredColorScheme(.dark)
}