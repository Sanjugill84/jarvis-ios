//
//  CommandCenterView.swift
//  JARVISApp
//
//  HOME / COMMAND CENTER — Premium autonomous AI command center dashboard.
//  All data comes from real backend services (AppState, InferenceManager,
//  MCPClient, NetworkMonitor, ToolRegistry).
//

import SwiftUI

struct CommandCenterView: View {
    @EnvironmentObject var appState: AppState
    var onNavigate: (JARVISTab) -> Void = { _ in }
    @State private var showWorkbench = false
    @State private var greeting: String = ""
    @State private var timeString: String = ""
    @State private var timer: Timer?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // MARK: - Header
                VStack(alignment: .leading, spacing: 8) {
                    Text(greeting.isEmpty ? "Good morning" : greeting)
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)

                    Text(timeString.isEmpty ? "--:--" : timeString)
                        .font(JARVISFont.monospace)
                        .foregroundColor(Color.jarvisCyan)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .padding(.bottom, 24)

                Button { showWorkbench = true } label: {
                    HStack {
                        Image(systemName: "terminal.fill")
                        Text("Workspace").bold()
                        Spacer()
                        Text("Browser · MCP").font(.caption)
                        Image(systemName: "chevron.right")
                    }
                    .padding()
                    .background(Color.jarvisCyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                }
                .foregroundStyle(Color.jarvisCyan)
                .padding(.horizontal, 24)
                .sheet(isPresented: $showWorkbench) { JarvisWorkbench() }

                // MARK: - Animated JARVIS Orb (central AI identity)
                VStack(spacing: 16) {
                    JARVISOrb(size: 120, isActive: appState.inferenceManager.isModelLoaded)

                    VStack(spacing: 6) {
                        Text("JARVIS")
                            .font(JARVISFont.title)
                            .foregroundColor(Color.jarvisTextPrimary)

                        VStack(alignment: .leading, spacing: 6) {
                            StatusPill(
                                label: "Model",
                                status: appState.inferenceManager.isModelLoaded,
                                detail: appState.currentModel?.name ?? "None"
                            )
                            StatusPill(
                                label: "Network / Mode",
                                status: appState.isOnline,
                                detail: appState.connectionModeLabel
                            )
                            StatusPill(
                                label: "MCP",
                                status: appState.mcpConnected,
                                detail: appState.mcpConnected ? "Connected" : (appState.mcpError == nil ? "Disconnected" : "Error")
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 30)

                // MARK: - Quick Action Shortcuts
                SectionHeader(
                    title: "Quick Actions",
                    subtitle: "Start a task from the command center"
                )

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                    QuickActionCard(
                        title: "New Conversation",
                        subtitle: "Start a chat with JARVIS",
                        icon: "square.and.pencil",
                        color: Color.jarvisCyan
                    ) {
                        appState.startNewConversation()
                        onNavigate(.chat)
                    }

                    QuickActionCard(
                        title: "Voice Command",
                        subtitle: "Speak to JARVIS hands-free",
                        icon: "mic.fill",
                        color: Color.jarvisTeal
                    ) {
                        toggleVoice()
                    }

                    QuickActionCard(
                        title: "Model Center",
                        subtitle: "Manage local & cloud models",
                        icon: "brain.fill",
                        color: Color.jarvisCyan
                    ) {
                        onNavigate(.brain)
                    }

                    QuickActionCard(
                        title: "Agent Lab",
                        subtitle: "Autonomous tools & missions",
                        icon: "atom",
                        color: Color.jarvisTeal
                    ) {
                        onNavigate(.lab)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)

                // MARK: - Recent Conversations
                SectionHeader(
                    title: "Recent Conversations",
                    subtitle: "\(appState.conversations.count) saved"
                )

                if appState.conversations.isEmpty {
                    EmptyStateView(
                        icon: "bubble.left.and.bubble.right",
                        title: "No conversations yet",
                        subtitle: "Start your first chat with JARVIS"
                    )
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(appState.conversations.prefix(5))) { conv in
                            Button {
                                appState.activeConversation = conv
                                onNavigate(.chat)
                            } label: {
                                ConversationRow(conversation: conv)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }

                // MARK: - Active Agent Tasks
                SectionHeader(
                    title: "Active Agent Tasks",
                    subtitle: "Autonomous missions & tool executions"
                )

                // Real agent task data from ToolRegistry / scheduler
                let allScheduledTasks = JARVISBackgroundScheduler.shared.tasks
                let activeTasks = allScheduledTasks.filter { task in
                    task.status == .running || task.status == .pending || task.status == .retrying
                }

                if activeTasks.isEmpty {
                    EmptyStateView(
                        icon: "checkmark.circle",
                        title: "No active tasks",
                        subtitle: "Agent missions will appear here"
                    )
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(activeTasks) { task in
                            AgentTaskRow(task: task)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 40)
                }

                // MARK: - Memory & System Summary
                SectionHeader(
                    title: "Memory & System",
                    subtitle: "Persistent memory and daemon status"
                )

                HStack(spacing: 12) {
                    SummaryTile(
                        title: "Conversations",
                        value: "\(appState.conversations.count)",
                        icon: "bubble.left.and.bubble.right",
                        color: Color.jarvisCyan
                    )

                    SummaryTile(
                        title: "Memory",
                        value: "\(Int(appState.memoryManager.allConversations.reduce(0) { $0 + Double($1.messages.count) })) msgs",
                        icon: "memorychip",
                        color: Color.jarvisTeal
                    )

                    SummaryTile(
                        title: "Tools",
                        value: "\(JARVISToolRegistry.shared.entries.count)",
                        icon: "wrench.and.screwdriver",
                        color: Color.jarvisCyan
                    )
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 30)
            }
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
        .onAppear {
            updateGreeting()
            updateTime()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                Task { @MainActor in
                    updateTime()
                }
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    @MainActor
    private func updateGreeting() {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<12: greeting = "Good morning"
        case 12..<17: greeting = "Good afternoon"
        case 17..<21: greeting = "Good evening"
        default: greeting = "Good night"
        }
    }

    @MainActor
    private func updateTime() {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        timeString = formatter.string(from: Date())
    }

    private func toggleVoice() {
        if appState.voiceManager.isListening {
            appState.voiceManager.stopListening()
        } else {
            appState.voiceManager.startListening { text in
                // Voice input handled by chat view
            }
        }
    }
}

// MARK: - Quick Action Card

struct QuickActionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(color)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(JARVISFont.headline)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text(subtitle)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color.jarvisTextTertiary)
            }
            .padding(18)
            .glassPanel(cornerRadius: 16)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - Conversation Row

struct ConversationRow: View {
    let conversation: Conversation

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.jarvisCyan.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: "bubble.fill")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(Color.jarvisCyan)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text("\(conversation.messages.count) messages")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                    Text("•")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                    Text(conversation.updatedAt, style: .relative)
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextTertiary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
    }
}

// MARK: - Agent Task Row

struct AgentTaskRow: View {
    let task: BackgroundTask

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color.jarvisTeal.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: "atom")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(Color.jarvisTeal)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(task.type.rawValue.capitalized)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(task.title)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
                    .lineLimit(1)
            }

            Spacer()

            StatusPill(
                label: task.status.rawValue.capitalized,
                status: task.status == .running,
                detail: nil
            )
        }
        .padding(14)
        .glassPanel(cornerRadius: 14)
    }
}

// MARK: - Summary Tile

struct SummaryTile: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Color.jarvisTextPrimary)
            Text(title)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextSecondary)
        }
        .padding(16)
        .glassPanel(cornerRadius: 14)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - BackgroundTask extension for title

extension BackgroundTask {
    var title: String {
        switch type {
        case .memorySync: return "Memory Sync"
        case .modelUpdate: return "Model Update Check"
        case .diagnostics: return "Device Diagnostics"
        case .remoteTask: return "Remote Agent Task"
        case .notificationCheck: return "Notification Check"
        case .dataPrune: return "Data Prune"
        case .healthCheck: return "Health Check"
        }
    }
}
