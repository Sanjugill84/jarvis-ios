//
//  AutonomousLabView.swift
//  JARVISApp
//
//  AUTONOMOUS LAB — Active agents, research missions, tools, automation,
//  training jobs, fine-tuning experiments, agent task results, approval
//  and audit history. All data from ToolRegistry and background scheduler.
//

import SwiftUI

struct AutonomousLabView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedLabTab: LabTab = .agents

    enum LabTab: String, CaseIterable {
        case agents = "Agents"
        case tools = "Tools"
        case missions = "Missions"
        case approvals = "Approvals"
        case audit = "Audit"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // MARK: - Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Autonomous Lab")
                        .font(JARVISFont.display)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Text("Agent missions, tools, and automation")
                        .font(JARVISFont.caption2)
                        .foregroundColor(Color.jarvisTextSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 10)

                // MARK: - Lab Tab Selector
                HStack(spacing: 0) {
                    ForEach(LabTab.allCases, id: \.self) { tab in
                        LabTabButton(tab: tab, isSelected: selectedLabTab == tab) {
                            selectedLabTab = tab
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)

                // MARK: - Content
                Group {
                    switch selectedLabTab {
                    case .agents:
                        AgentsSection()
                    case .tools:
                        ToolsSection()
                    case .missions:
                        MissionsSection()
                    case .approvals:
                        ApprovalsSection()
                    case .audit:
                        AuditSection()
                    }
                }
            }
            .padding(.bottom, 40)
        }
        .background(Color.jarvisBackground.ignoresSafeArea())
    }
}

// MARK: - Lab Tab Button

struct LabTabButton: View {
    let tab: AutonomousLabView.LabTab
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: tabIcon(tab))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(isSelected ? Color.jarvisCyan : Color.jarvisTextSecondary)
                Text(tab.rawValue)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? Color.jarvisCyan : Color.jarvisTextSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                isSelected ? Color.jarvisCyan.opacity(0.08) : Color.clear
            )
            .cornerRadius(10)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func tabIcon(_ tab: AutonomousLabView.LabTab) -> String {
        switch tab {
        case .agents: return "person.fill"
        case .tools: return "wrench.and.screwdriver"
        case .missions: return "rocket"
        case .approvals: return "checkmark.shield"
        case .audit: return "doc.text"
        }
    }
}

// MARK: - Agents Section

struct AgentsSection: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Active Agents", subtitle: "Autonomous agent instances")

            let agents = [
                AgentRow(name: "Remote MCP", status: appState.mcpConnected ? .online : .offline, role: "Tailnet tool server", lastSeen: appState.mcpConnected ? "\(appState.mcpClient.availableTools.count) tools" : "Disconnected"),
                AgentRow(name: "On-Device LLM", status: appState.inferenceManager.isModelLoaded ? .online : .offline, role: "Local GGUF inference", lastSeen: appState.inferenceManager.isModelLoaded ? "Model loaded" : "No model loaded"),
                AgentRow(name: "Network", status: appState.isOnline ? .online : .offline, role: "Connectivity monitor", lastSeen: appState.isOnline ? "Reachable" : "Offline"),
                AgentRow(name: "Voice Engine", status: appState.voiceManager.isListening ? .busy : .online, role: "Speech input/output", lastSeen: appState.voiceManager.isListening ? "Listening" : "Idle"),
                AgentRow(name: "Persistent Memory", status: appState.isInitialized ? .online : .offline, role: "Conversation storage", lastSeen: "\(appState.memoryManager.allConversations.count) conversations"),
                AgentRow(name: "iOS Background Queue", status: JARVISBackgroundScheduler.shared.isProcessing ? .busy : .online, role: "BGTaskScheduler opportunities", lastSeen: "\(JARVISBackgroundScheduler.shared.tasks.filter { $0.status == .pending || $0.status == .retrying }.count) queued")
            ]

            LazyVStack(spacing: 10) {
                ForEach(agents) { agent in
                    AgentRowView(agent: agent)
                }
            }
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Tools Section

struct ToolsSection: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Registered Tools", subtitle: "Tool SDK capabilities")

            let tools = JARVISToolRegistry.shared.entries

            if tools.isEmpty {
                EmptyStateView(
                    icon: "wrench.and.screwdriver",
                    title: "No tools registered",
                    subtitle: "Tools will appear after app launch registration"
                )
                .padding(.horizontal, 24)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(tools) { entry in
                        LabToolRow(entry: entry)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Missions Section

struct MissionsSection: View {
    @EnvironmentObject var appState: AppState
    @State private var missionTopic = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Research Missions", subtitle: "Autonomous research tasks")

            let scheduledTasks = JARVISBackgroundScheduler.shared.tasks
            let pending: [BackgroundTask] = scheduledTasks.filter { (task: BackgroundTask) -> Bool in
                let isPending = task.status == .pending
                let isRunning = task.status == .running
                let isRetrying = task.status == .retrying
                return isPending || isRunning || isRetrying
            }

            if pending.isEmpty {
                EmptyStateView(
                    icon: "rocket",
                    title: "No active missions",
                    subtitle: "Research missions will appear here"
                )
                .padding(.horizontal, 24)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(pending) { task in
                        MissionRow(task: task)
                    }
                }
                .padding(.horizontal, 24)
            }

            TextField("Research topic for the mission", text: $missionTopic)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 24)

            Button(action: {
                JARVISBackgroundScheduler.shared.schedule(
                    .remoteTask,
                    payload: [
                        "topic": AnyCodable(missionTopic.trimmingCharacters(in: .whitespacesAndNewlines)),
                        "priority": AnyCodable("P2"),
                        "maxAgents": AnyCodable(3)
                    ],
                    scheduledAt: Date()
                )
                missionTopic = ""
            }) {
                HStack {
                    Image(systemName: "plus")
                    Text("Schedule New Mission")
                }
                .font(JARVISFont.body)
                .foregroundColor(Color.jarvisCyan)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .glassPanel(cornerRadius: 14)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(missionTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(missionTopic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Approvals Section

struct ApprovalsSection: View {
    @StateObject private var manager = ToolCallManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Pending Approvals", subtitle: "Review side effects before JARVIS executes them")

            if manager.pendingApprovals.isEmpty {
                EmptyStateView(
                    icon: "checkmark.shield",
                    title: "No pending approvals",
                    subtitle: "Read-only tools can run autonomously. Writes and high-impact actions wait here."
                )
                .padding(.horizontal, 24)
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(manager.pendingApprovals) { call in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(call.toolName)
                                .font(JARVISFont.headline)
                                .foregroundColor(Color.jarvisTextPrimary)
                            Text("Argument keys: " + call.arguments.keys.sorted().joined(separator: ", "))
                                .font(JARVISFont.caption2)
                                .foregroundColor(Color.jarvisTextSecondary)
                            HStack(spacing: 12) {
                                Button("Reject") {
                                    _ = manager.rejectToolCall(id: call.id)
                                }
                                .foregroundColor(Color.jarvisOffline)
                                Spacer()
                                Button("Approve & Run") {
                                    Task { _ = await manager.approveToolCall(id: call.id) }
                                }
                                .foregroundColor(Color.jarvisCyan)
                            }
                        }
                        .padding(14)
                        .glassPanel(cornerRadius: 14)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Audit Section

struct AuditSection: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Execution Audit", subtitle: "Tool call history & approvals")

            let log = JARVISToolRegistry.shared.executionLog.reversed()

            if log.isEmpty {
                EmptyStateView(
                    icon: "doc.text",
                    title: "No audit entries",
                    subtitle: "Tool executions will be logged here"
                )
                .padding(.horizontal, 24)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(Array(log.prefix(20))) { record in
                        AuditRow(record: record)
                    }
                }
                .padding(.horizontal, 24)
            }
        }
    }
}

// MARK: - Supporting Types

struct AgentRow: Identifiable {
    let id = UUID()
    let name: String
    let status: AgentStatus
    let role: String
    let lastSeen: String
}

enum AgentStatus {
    case online, offline, busy
}

struct AgentRowView: View {
    let agent: AgentRow

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(statusColor(agent.status).opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: statusIcon(agent.status))
                        .font(.system(size: 16))
                        .foregroundColor(statusColor(agent.status))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(agent.name)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(agent.role)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Spacer()

            Text(agent.lastSeen)
                .font(JARVISFont.caption2)
                .foregroundColor(Color.jarvisTextTertiary)
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
    }

    private func statusColor(_ s: AgentStatus) -> Color {
        switch s {
        case .online: return Color.jarvisOnline
        case .offline: return Color.jarvisOffline
        case .busy: return Color.jarvisPending
        }
    }

    private func statusIcon(_ s: AgentStatus) -> String {
        switch s {
        case .online: return "checkmark.fill"
        case .offline: return "xmark"
        case .busy: return "clock.fill"
        }
    }
}

struct LabToolRow: View {
    let entry: ToolRegistryEntry

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 16))
                .foregroundColor(Color.jarvisCyan)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(entry.version)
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

struct MissionRow: View {
    let task: BackgroundTask

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "rocket.fill")
                .font(.system(size: 16))
                .foregroundColor(Color.jarvisTeal)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(JARVISFont.body)
                    .foregroundColor(Color.jarvisTextPrimary)
                Text(task.type.rawValue.capitalized)
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextSecondary)
            }

            Spacer()

            StatusPill(
                label: task.status.rawValue.capitalized,
                status: task.status == .running,
                detail: nil
            )
        }
        .padding(12)
        .glassPanel(cornerRadius: 12)
    }
}

struct AuditRow: View {
    let record: ToolAuditRecord

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(record.success ? Color.jarvisOnline.opacity(0.15) : Color.jarvisOffline.opacity(0.15))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: record.success ? "checkmark.fill" : "xmark")
                        .font(.system(size: 14))
                        .foregroundColor(record.success ? Color.jarvisOnline : Color.jarvisOffline)
                )

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(record.toolName)
                        .font(JARVISFont.body)
                        .foregroundColor(Color.jarvisTextPrimary)
                    Spacer()
                    Text(record.success ? "OK" : "FAILED")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(record.success ? Color.jarvisOnline : Color.jarvisOffline)
                }
                if let error = record.error, !error.isEmpty {
                    Text(error)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(Color.jarvisOffline)
                        .lineLimit(2)
                }
                Text("\(Int(record.durationMs))ms • \(record.timestamp, style: .time)")
                    .font(JARVISFont.caption2)
                    .foregroundColor(Color.jarvisTextTertiary)
            }
        }
        .padding(10)
        .glassPanel(cornerRadius: 12)
    }
}
