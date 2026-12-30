//
//  MemoryView.swift
//  JARVISApp
//
//  MEMORY AND IDENTITY — Personal long-term memory, episodic events,
//  semantic knowledge, preferences, goals, personality configuration,
//  emotional-state representation, memory search and editing.
//

import SwiftUI
import UniformTypeIdentifiers

struct MemoryView: View {
    @EnvironmentObject var appState: AppState
    @State private var searchText = ""
    @State private var showingAddMemory = false
    @State private var newMemoryText = ""
    @State private var showingKnowledgeImporter = false
    @State private var knowledgeImportError: String?
    @ObservedObject private var knowledgeManager = LocalKnowledgeManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // MARK: - Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Memory & Identity")
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("Persistent personal memory and JARVIS identity")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)

                // MARK: - Identity Profile
                VStack(alignment: .leading, spacing: 12) {
                    Text("JARVIS Identity")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)

                    HStack(spacing: 14) {
                        IdentityTile(
                            title: "Name",
                            value: "JARVIS",
                            subtitle: "Just A Rather Very Intelligent System",
                            icon: "brain.fill",
                            color: Color.jarvisCyan
                        )
                        IdentityTile(
                            title: "Personality",
                            value: "Helpful",
                            subtitle: "Autonomous assistant",
                            icon: "person.fill",
                            color: Color.jarvisTeal
                        )
                        IdentityTile(
                            title: "Voice",
                            value: "Standard",
                            subtitle: "AVFoundation synthesis",
                            icon: "waveform",
                            color: Color.jarvisCyan
                        )
                    }
                }
                .glassPanel(cornerRadius: 18)
                .padding(.horizontal, 24)

                // MARK: - Memory Categories
                VStack(alignment: .leading, spacing: 12) {
                    Text("Memory Store")
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                        MemoryCategoryTile(
                            title: "Conversations",
                            count: appState.conversations.count,
                            subtitle: "Episodic memory",
                            icon: "bubble.left.and.bubble.right",
                            color: Color.jarvisCyan
                        )
                        MemoryCategoryTile(
                            title: "Messages",
                            count: appState.memoryManager.allConversations.reduce(0) { $0 + $1.messages.count },
                            subtitle: "Semantic memory",
                            icon: "text.bubble",
                            color: Color.jarvisTeal
                        )
                        MemoryCategoryTile(
                            title: "Goals",
                            count: 0,
                            subtitle: "Active projects",
                            icon: "target",
                            color: Color.jarvisCyan
                        )
                        MemoryCategoryTile(
                            title: "Preferences",
                            count: 0,
                            subtitle: "Learned settings",
                            icon: "slider.horizontal.3",
                            color: Color.jarvisTeal
                        )
                    }
                }
                .padding(.horizontal, 24)

                // MARK: - Memory Search
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color.jarvisTextTertiary)
                        TextField("Search memory…", text: $searchText)
                            .font(JARVISFont.body)
                            .foregroundColor(Color.jarvisTextPrimary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color.jarvisSurfaceElevated)
                    .cornerRadius(14)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Color.jarvisGlassBorder, lineWidth: 1)
                    )
                    .padding(.horizontal, 24)

                    // Search results - real conversations filtered
                    let filtered = appState.conversations.filter {
                        searchText.isEmpty || $0.title.localizedCaseInsensitiveContains(searchText)
                    }

                    if !searchText.isEmpty && filtered.isEmpty {
                        EmptyStateView(
                            icon: "magnifyingglass",
                            title: "No memories found",
                            subtitle: "Try a different search term"
                        )
                        .padding(.horizontal, 24)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered.prefix(10)) { conv in
                                MemoryConversationRow(conversation: conv)
                            }
                        }
                        .padding(.horizontal, 24)
                    }
                }

                // MARK: - Local Document Knowledge
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Local Document Knowledge")
                            .font(JARVISFont.headline)
                            .foregroundColor(Color.jarvisTextPrimary)
                        Spacer()
                        Button("Import") {
                            showingKnowledgeImporter = true
                        }
                        .font(JARVISFont.caption)
                        .foregroundColor(Color.jarvisCyan)
                    }

                    Text("PDF, TXT, Markdown, JSON, CSV and TSV files. JARVIS extracts text, keeps source/page metadata and stores encrypted chunks on this iPhone. Original files are not copied.")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)

                    if knowledgeManager.documents.isEmpty {
                        EmptyStateView(
                            icon: "doc.text.magnifyingglass",
                            title: "No local documents",
                            subtitle: "Import a file to create a private, offline knowledge base"
                        )
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(knowledgeManager.documents) { document in
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.text")
                                        .font(.system(size: 18))
                                        .foregroundColor(Color.jarvisCyan)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(document.fileName)
                                            .font(JARVISFont.body)
                                            .foregroundColor(Color.jarvisTextPrimary)
                                            .lineLimit(2)
                                        Text("\(document.chunkCount) searchable chunks · \(ByteCountFormatter.string(fromByteCount: document.fileSizeBytes, countStyle: .file))")
                                            .font(JARVISFont.caption2)
                                            .foregroundColor(Color.jarvisTextSecondary)
                                    }
                                    Spacer()
                                    Button(role: .destructive) {
                                        knowledgeManager.deleteDocument(id: document.id)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(12)
                                .glassPanel(cornerRadius: 12)
                            }
                        }
                    }

                    if knowledgeManager.isImporting {
                        ProgressView("Extracting and indexing documents…")
                            .tint(Color.jarvisCyan)
                    }
                    if let error = knowledgeImportError ?? knowledgeManager.lastError {
                        Text(error)
                            .font(JARVISFont.caption2)
                            .foregroundColor(.orange)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 24)

                // MARK: - Add Memory
                VStack(alignment: .leading, spacing: 12) {
                    Button(action: { showingAddMemory = true }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(Color.jarvisCyan)
                            Text("Add Memory Entry")
                                .font(JARVISFont.body)
                                .foregroundColor(Color.jarvisCyan)
                            Spacer()
                        }
                        .padding(16)
                        .glassPanel(cornerRadius: 14)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.horizontal, 24)
                }

                Spacer(minLength: 40)
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
        .alert("Add Memory", isPresented: $showingAddMemory) {
            TextField("Memory text", text: $newMemoryText)
            Button("Cancel", role: .cancel) { }
            Button("Save") {
                addMemory()
            }
        } message: {
            Text("Enter a memory to store in JARVIS long-term memory")
        }
        .fileImporter(
            isPresented: $showingKnowledgeImporter,
            allowedContentTypes: [.pdf, .plainText, .markdown, .json, .commaSeparatedText, .tabSeparatedText, .item],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                knowledgeImportError = nil
                Task {
                    do {
                        let imported = try await knowledgeManager.importDocuments(from: urls)
                        knowledgeImportError = "Imported \(imported) document(s) into the encrypted local knowledge base."
                    } catch {
                        knowledgeImportError = error.localizedDescription
                    }
                }
            case .failure(let error):
                knowledgeImportError = error.localizedDescription
            }
        }
    }

    private func addMemory() {
        guard !newMemoryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let conv = appState.activeConversation else { return }

        let memoryMsg = Message(text: "[Memory] \(newMemoryText)", isUser: true)
        Task { @MainActor in
            appState.memoryManager.addMessage(memoryMsg, to: conv)
        }
        newMemoryText = ""
    }
}

// MARK: - Identity Tile

struct IdentityTile: View {
    let title: String
    let value: String
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(subtitle)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Memory Category Tile

struct MemoryCategoryTile: View {
    let title: String
    let count: Int
    let subtitle: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16))
                    .foregroundColor(color)
                Spacer()
                Text("\(count)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(Color.jarvisTextPrimary)
            }
            Text(title)
                .font(JARVISFont.headline)
                .foregroundColor(Color.jarvisTextPrimary)
            Text(subtitle)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Memory Conversation Row

struct MemoryConversationRow: View {
    let conversation: Conversation

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.jarvisCyan.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: "bubble.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color.jarvisCyan)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text("\(conversation.messages.count) entries • \(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12))
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
    }
}
