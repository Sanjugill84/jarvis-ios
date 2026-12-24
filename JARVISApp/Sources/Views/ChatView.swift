import SwiftUI
import SwiftData

/// Main chat interface with streaming responses, voice, and persistent history.
struct ChatView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var scrollProxy: ScrollViewProxy?
    @State private var showingVoice = false

    var body: some View {
        VStack(spacing: 0) {
            // Conversation header
            HStack {
                if let conv = appState.activeConversation {
                    Text(conv.title)
                        .font(.headline)
                    Spacer()
                    Button("New") { appState.startNewConversation() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                } else {
                    Text("No Conversation")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Button("New") { appState.startNewConversation() }
                        .font(.caption)
                        .buttonStyle(.bordered)
                }
            }
            .padding()

            Divider()

            // Messages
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
                        }
                    }
                    .padding(.horizontal)
                }
                .onChange(of: appState.activeConversation?.messages.count) { _ in
                    if let last = appState.activeConversation?.messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .onChange(of: isStreaming) { _ in
                    if isStreaming {
                        withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                    }
                }
            }

            Divider()

            // Input area
            HStack(spacing: 8) {
                Button(action: toggleVoice) {
                    Image(systemName: showingVoice ? "mic.fill" : "mic")
                        .font(.title3)
                        .foregroundColor(showingVoice ? .red : .primary)
                        .frame(width: 32, height: 32)
                }
                .disabled(!appState.voiceEnabled || appState.voiceManager.isListening)

                TextField("Type a message...", text: $inputText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)

                Button(action: sendMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                        .foregroundColor(inputText.isEmpty || isStreaming ? .gray : .blue)
                }
                .disabled(inputText.isEmpty || isStreaming)
            }
            .padding()
        }
        .navigationTitle("JARVIS")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack {
                    if appState.inferenceManager.isModelLoaded {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption)
                    } else {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundColor(.orange)
                            .font(.caption)
                    }
                }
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
                if !text.isEmpty {
                    sendMessage()
                }
            }
        }
    }

    private func sendMessage() {
        guard !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isStreaming else { return }

        let userMessage = Message(text: inputText, isUser: true)

        // Save user message
        if let conv = appState.activeConversation {
            appState.memoryManager.addMessage(userMessage, to: conv)
        }

        inputText = ""
        isStreaming = true
        streamingText = ""

        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let model = appState.currentModel

                for try await chunk in appState.inferenceManager.streamChat(
                    messages: messages,
                    systemPrompt: appState.activeConversation?.systemPrompt,
                    model: model,
                    connectionMode: appState.connectionMode
                ) {
                    streamingText += chunk
                }

                // Save assistant message
                if let conv = appState.activeConversation {
                    let assistantMsg = Message(text: streamingText, isUser: false,
                                               modelUsed: model?.id,
                                               latencyMs: appState.inferenceManager.inferenceLatencyMs)
                    appState.memoryManager.addMessage(assistantMsg, to: conv)
                }
            } catch {
                streamingText = "Error: \(error.localizedDescription)"
            }
            isStreaming = false
        }
    }
}

struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            if message.isUser {
                Spacer()
            }
            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 2) {
                Text(message.text)
                    .padding(10)
                    .background(message.isUser ? Color.blue : Color(.systemGray6))
                    .foregroundColor(message.isUser ? .white : .primary)
                    .cornerRadius(12)
                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
            }
            if !message.isUser {
                Spacer()
            }
        }
    }
}
