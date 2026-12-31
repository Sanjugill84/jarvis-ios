import SwiftUI

/// Premium Chat View - Enhanced chat with advanced features
struct PremiumChatView: View {
    @EnvironmentObject var appState: AppState
    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingText = ""
    @State private var showingModelPicker = false
    @State private var showingSystemPrompt = false
    @State private var systemPrompt = ""
    @State private var temperature = 0.7
    @State private var maxTokens = 2048

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Enhanced header with model picker
                premiumHeader

                Divider()

                // Messages with enhanced rendering
                messagesSection

                Divider()

                // Enhanced input with controls
                premiumInputSection
            }
            .navigationTitle("Premium Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button {
                            showingSystemPrompt = true
                        } label: {
                            Label("System Prompt", systemImage: "text.bubble")
                        }
                        Button {
                            showingModelPicker = true
                        } label: {
                            Label("Change Model", systemImage: "brain.head.profile")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundColor(.cyan)
                    }
                }
            }
            .sheet(isPresented: $showingSystemPrompt) {
                SystemPromptEditor(systemPrompt: $systemPrompt)
            }
            .sheet(isPresented: $showingModelPicker) {
                ModelPickerView()
            }
        }
    }

    private var premiumHeader: some View {
        VStack(spacing: 8) {
            HStack {
                if let conv = appState.activeConversation {
                    Text(conv.title)
                        .font(.headline)
                    Spacer()
                    if let model = appState.currentModel {
                        Text(model.name)
                            .font(.caption)
                            .foregroundColor(.cyan)
                    }
                } else {
                    Text("No Conversation")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            }

            // Sampling controls
            HStack(spacing: 16) {
                VStack(alignment: .leading) {
                    Text("Temperature: \(String(format: "%.1f", temperature))")
                        .font(.caption2)
                    Slider(value: $temperature, in: 0...2, step: 0.1)
                        .tint(.cyan)
                }

                VStack(alignment: .leading) {
                    Text("Max Tokens: \(maxTokens)")
                        .font(.caption2)
                    Slider(value: Binding(
                        get: { Double(maxTokens) },
                        set: { maxTokens = Int($0) }
                    ), in: 256...8192, step: 256)
                    .tint(.teal)
                }
            }
            .padding(.horizontal)
        }
        .padding()
    }

    private var messagesSection: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if let conv = appState.activeConversation {
                    ForEach(conv.messages) { message in
                        EnhancedMessageBubble(message: message)
                    }
                    if isStreaming {
                        EnhancedMessageBubble(message: Message(text: streamingText, isUser: false))
                    }
                }
            }
            .padding()
        }
    }

    private var premiumInputSection: some View {
        HStack(spacing: 8) {
            TextField("Message...", text: $inputText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...5)

            Button(action: sendMessage) {
                Image(systemName: isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                    .font(.title)
                    .foregroundColor(inputText.isEmpty && !isStreaming ? .gray : .cyan)
            }
            .disabled(inputText.isEmpty && !isStreaming)
        }
        .padding()
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }

        let userMessage = Message(text: text, isUser: true)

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
                    systemPrompt: systemPrompt.isEmpty ? nil : systemPrompt,
                    model: model,
                    connectionMode: appState.connectionMode
                ) {
                    streamingText += chunk
                }

                if let conv = appState.activeConversation {
                    let assistantMsg = Message(text: streamingText, isUser: false, modelUsed: model?.name)
                    appState.memoryManager.addMessage(assistantMsg, to: conv)
                }
            } catch {
                streamingText = "Error: \(error.localizedDescription)"
            }
            isStreaming = false
        }
    }
}

struct EnhancedMessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            if message.isUser { Spacer() }
            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 4) {
                if !message.isUser {
                    HStack(spacing: 4) {
                        Image(systemName: "brain.head.profile")
                            .foregroundColor(.cyan)
                        Text("JARVIS")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Text(message.text)
                    .padding(12)
                    .background(message.isUser ? Color.blue : Color.gray.opacity(0.2))
                    .foregroundColor(message.isUser ? .white : .primary)
                    .cornerRadius(16)
                if let model = message.modelUsed {
                    Text(model)
                        .font(.caption2)
                        .foregroundColor(.cyan)
                }
            }
            if !message.isUser { Spacer() }
        }
    }
}

struct SystemPromptEditor: View {
    @Binding var systemPrompt: String
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            TextEditor(text: $systemPrompt)
                .padding()
                .navigationTitle("System Prompt")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}

struct ModelPickerView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let models = appState.modelManager?.localModels {
                    ForEach(models) { model in
                        Button {
                            appState.selectModel(model)
                            dismiss()
                        } label: {
                            HStack {
                                Text(model.name)
                                Spacer()
                                if appState.currentModel?.id == model.id {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(.cyan)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Select Model")
        }
    }
}