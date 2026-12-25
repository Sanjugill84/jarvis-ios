import SwiftUI
import SwiftData

/// Main chat interface with streaming responses, voice, and persistent history.
/// Supports tool calling: the local model can request web search, website fetch,
/// and multi-source research via the MCP server.
struct ChatView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingVoice = false
    @State private var showingResearchPanel = false
    @State private var toolCallCount = 0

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

            // Tool calling status bar
            if appState.toolCallingEnabled && appState.mcpConnected {
                HStack {
                    Image(systemName: "globe")
                        .foregroundColor(.blue)
                        .font(.caption2)
                    Text("Web research: ON")
                        .font(.caption2)
                        .foregroundColor(.blue)
                    Spacer()
                    if toolCallCount > 0 {
                        Text("\(toolCallCount) tool call(s)")
                            .font(.caption2)
                            .foregroundColor(.green)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 4)
                .background(Color.blue.opacity(0.1))
                .cornerRadius(6)
            }

            // Messages
            ScrollView {
                LazyVStack(spacing: 12) {
                    if let conv = appState.activeConversation {
                        ForEach(conv.messages) { message in
                            MessageBubble(message: message)
                        }
                        if isStreaming {
                            MessageBubble(
                                message: Message(text: streamingText, isUser: false)
                            )
                        }
                    }
                }
                .padding(.horizontal)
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
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .onAppear {
            // Connect SwiftData context to MemoryManager
            appState.memoryManager.setup(context: modelContext)
            // Ensure we have an active conversation
            if appState.activeConversation == nil {
                if let existing = appState.conversations.first {
                    appState.activeConversation = existing
                } else {
                    appState.startNewConversation()
                }
            }
        }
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

                    // Research panel toggle
                    Button(action: { showingResearchPanel.toggle() }) {
                        Image(systemName: "magnifyingglass.circle")
                            .foregroundColor(appState.mcpConnected ? .blue : .gray)
                            .font(.caption)
                    }
                    .disabled(!appState.mcpConnected)

                    if appState.mcpConnected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .font(.caption2)
                    } else {
                        Image(systemName: "xmark.circle")
                            .foregroundColor(.red)
                            .font(.caption2)
                    }
                }
            }
        }
        .sheet(isPresented: $showingResearchPanel) {
            ResearchPanelView(sources: appState.webResearchSources)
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
        toolCallCount = 0

        Task {
            do {
                let messages = appState.activeConversation?.messages ?? []
                let model = appState.currentModel

                var fullResponse = ""

                for try await chunk in appState.inferenceManager.streamChat(
                    messages: messages,
                    systemPrompt: appState.activeConversation?.systemPrompt,
                    model: model,
                    connectionMode: appState.connectionMode,
                    enableToolCalling: appState.toolCallingEnabled
                ) {
                    streamingText += chunk
                    fullResponse += chunk
                }

                // Count tool calls made during this response
                toolCallCount = ToolCallManager.shared.completedToolResults.count

                // Save web research sources to app state
                if !ToolCallManager.shared.completedToolResults.isEmpty {
                    var allSources: [WebSource] = []
                    for result in ToolCallManager.shared.completedToolResults {
                        if let sources = result.sources {
                            allSources.append(contentsOf: sources)
                        }
                    }
                    appState.webResearchSources = allSources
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
                    .background(message.isUser ? Color.blue : Color.gray.opacity(0.2))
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

/// Research panel showing web sources from tool calls.
struct ResearchPanelView: View {
    let sources: [WebSource]

    var body: some View {
        NavigationView {
            List {
                if sources.isEmpty {
                    Text("No web research sources yet.")
                        .foregroundColor(.secondary)
                        .italic()
                } else {
                    Section("Web Sources") {
                        ForEach(sources) { source in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.title)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                Text(source.url)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                                if let snippet = source.snippet, !snippet.isEmpty {
                                    Text(snippet)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                HStack {
                                    Image(systemName: source.fetchSuccess ? "checkmark.circle" : "xmark.circle")
                                        .foregroundColor(source.fetchSuccess ? .green : .red)
                                        .font(.caption2)
                                    Text(source.fetchSuccess ? "Fetched" : "Fetch failed")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(source.retrievedAt, style: .relative)
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Research Sources")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
        }
    }
}
