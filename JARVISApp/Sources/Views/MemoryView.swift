import SwiftUI

/// Memory View - Conversation history and memory management
struct MemoryView: View {
    @EnvironmentObject var appState: AppState
    @State private var searchText = ""
    @State private var showingClearAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Conversations") {
                    if appState.conversations.isEmpty {
                        Text("No conversations yet")
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(appState.conversations) { conversation in
                            NavigationLink {
                                ConversationDetailView(conversation: conversation)
                            } label: {
                                MemoryConversationRow(conversation: conversation, isActive: appState.activeConversation?.id == conversation.id)
                            }
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                appState.deleteConversation(appState.conversations[index])
                            }
                        }
                    }
                }

                Section("Actions") {
                    Button("Clear All Conversations", role: .destructive) {
                        showingClearAlert = true
                    }
                }
            }
            .navigationTitle("Memory")
            .searchable(text: $searchText, prompt: "Search conversations")
            .alert("Clear All Conversations?", isPresented: $showingClearAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Clear", role: .destructive) {
                    appState.memoryManager.clearAllMemory()
                    appState.conversations.removeAll()
                    appState.activeConversation = nil
                }
            } message: {
                Text("This will permanently delete all conversation history. This action cannot be undone.")
            }
        }
    }
}

struct MemoryConversationRow: View {
    let conversation: ChatConversation
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(conversation.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if isActive {
                    Text("Active")
                        .font(.caption)
                        .foregroundColor(.cyan)
                }
            }
            Text(conversation.preview)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(2)
            Text(conversation.updatedAt, style: .relative)
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(.vertical, 4)
    }
}

struct ConversationDetailView: View {
    let conversation: ChatConversation
    @EnvironmentObject var appState: AppState

    var body: some View {
        List {
            ForEach(conversation.messages) { message in
                MessageRow(message: message)
            }
        }
        .navigationTitle(conversation.title)
    }
}

struct MessageRow: View {
    let message: Message

    var body: some View {
        VStack(alignment: message.isUser ? .trailing : .leading, spacing: 4) {
            Text(message.text)
                .padding(12)
                .background(message.isUser ? Color.blue : Color.gray.opacity(0.2))
                .foregroundColor(message.isUser ? .white : .primary)
                .cornerRadius(12)

            Text(message.timestamp, style: .time)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: message.isUser ? .trailing : .leading)
        .padding(.vertical, 2)
    }
}