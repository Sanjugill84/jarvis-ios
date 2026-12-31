//
//  JARVISWidget.swift
//  JARVISApp
//
//  WidgetKit widgets for JARVIS - model status, token usage, quick actions
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Widget Configuration

struct JARVISWidget: Widget {
    let kind: String = "JARVISWidget"
    
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: JARVISWidgetIntent.self, provider: JARVISWidgetProvider()) { entry in
            JARVISWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("JARVIS Model Status")
        .description("Monitor your local LLM model status, token usage, and quick actions")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

// MARK: - Widget Intent

struct JARVISWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "JARVIS Widget Configuration"
    static var description: IntentDescription = "Configure what the JARVIS widget displays"
    
    @Parameter(title: "Show Model Status", default: true)
    var showModelStatus: Bool
    
    @Parameter(title: "Show Token Usage", default: true)
    var showTokenUsage: Bool
    
    @Parameter(title: "Show Quick Actions", default: true)
    var showQuickActions: Bool
    
    @Parameter(title: "Update Interval", default: 300)
    var updateInterval: Int
}

// MARK: - Widget Provider

struct JARVISWidgetProvider: AppIntentTimelineProvider {
    typealias Entry = JARVISWidgetEntry
    typealias Intent = JARVISWidgetIntent
    
    func placeholder(in context: Context) -> JARVISWidgetEntry {
        JARVISWidgetEntry.placeholder()
    }
    
    func snapshot(for configuration: JARVISWidgetIntent, in context: Context) async -> JARVISWidgetEntry {
        await JARVISWidgetEntry.snapshot(configuration: configuration)
    }
    
    func timeline(for configuration: JARVISWidgetIntent, in context: Context) async -> Timeline<JARVISWidgetEntry> {
        let entries = await generateTimeline(configuration: configuration)
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(TimeInterval(configuration.updateInterval))))
    }
    
    private func generateTimeline(configuration: JARVISWidgetIntent) async -> [JARVISWidgetEntry] {
        var entries: [JARVISWidgetEntry] = []
        let now = Date()
        
        // Generate entries for the next few hours
        for i in 0..<6 {
            let date = now.addingTimeInterval(TimeInterval(i * configuration.updateInterval))
            let entry = await JARVISWidgetEntry.current(configuration: configuration, date: date)
            entries.append(entry)
        }
        
        return entries
    }
}

// MARK: - Widget Entry

struct JARVISWidgetEntry: TimelineEntry {
    let date: Date
    let configuration: JARVISWidgetIntent
    let modelName: String
    let isModelLoaded: Bool
    let tokensGenerated: Int
    let tokensPerSecond: Double
    let modelName: String
    let connectionStatus: ConnectionStatus
    let batteryLevel: Double
    let isCharging: Bool
    
    enum ConnectionStatus {
        case connected
        case disconnected
        case connecting
    }
    
    static func placeholder() -> JARVISWidgetEntry {
        JARVISWidgetEntry(
            date: Date(),
            configuration: JARVISWidgetIntent(),
            modelName: "Qwen 3.5 2B",
            isModelLoaded: true,
            tokensGenerated: 1250,
            tokensPerSecond: 38.5,
            modelName: "Qwen 3.5 2B",
            connectionStatus: .connected,
            batteryLevel: 0.85,
            isCharging: false
        )
    }
    
    static func snapshot(configuration: JARVISWidgetIntent) async -> JARVISWidgetEntry {
        // In a real app, fetch from shared App Group or MCP
        return await JARVISWidgetEntry.current(configuration: configuration)
    }
    
    static func current(configuration: JARVISWidgetIntent, date: Date = Date()) async -> JARVISWidgetEntry {
        // In a real app, fetch from shared App Group or MCP
        return JARVISWidgetEntry(
            date: date,
            configuration: configuration,
            modelName: "Qwen 3.5 2B",
            isModelLoaded: true,
            tokensGenerated: 1250,
            tokensPerSecond: 38.5,
            modelName: "Qwen 3.5 2B",
            connectionStatus: .connected,
            batteryLevel: 0.85,
            isCharging: false
        )
    }
}

// MARK: - Widget Views

struct JARVISWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var renderingMode
    var entry: JARVISWidgetEntry
    
    var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        case .accessoryRectangular:
            AccessoryRectangularView(entry: entry)
        case .accessoryInline:
            AccessoryInlineView(entry: entry)
        case .accessoryCircular:
            AccessoryCircularView(entry: entry)
        default:
            SmallWidgetView(entry: entry)
        }
    }
}

// MARK: - Small Widget

struct SmallWidgetView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        VStack(spacing: 8) {
            // Model status
            HStack {
                Circle()
                    .fill(entry.isModelLoaded ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(entry.modelName)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.primary)
                Spacer()
            }
            
            // Token stats
            if entry.configuration.showTokenUsage {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "cpu")
                            .font(.caption2)
                            .foregroundColor(.cyan)
                        Text("\(entry.tokensGenerated)")
                            .font(.title3.weight(.bold))
                            .foregroundColor(.primary)
                        Text("tokens")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Image(systemName: "speedometer")
                            .font(.caption2)
                            .foregroundColor(.teal)
                        Text(String(format: "%.1f tok/s", entry.tokensPerSecond))
                            .font(.title3.weight(.bold))
                            .foregroundColor(.primary)
                        Text("tok/s")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            
            // Quick actions
            if entry.configuration.showQuickActions {
                HStack(spacing: 12) {
                    WidgetButton(icon: "bubble.left", label: "Chat", color: .cyan)
                    WidgetButton(icon: "brain", label: "Models", color: .blue)
                    WidgetButton(icon: "speedometer", label: "Bench", color: .green)
                }
            }
        }
        .padding()
    }
}

struct MediumWidgetView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        HStack(spacing: 16) {
            // Left: Model status
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Circle()
                        .fill(entry.isModelLoaded ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                    Text(entry.modelName)
                        .font(.headline.weight(.semibold))
                    Spacer()
                }
                
                if entry.configuration.showTokenUsage {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Tokens Generated", systemImage: "cpu")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(entry.tokensGenerated)")
                            .font(.title.bold())
                            .foregroundColor(.primary)
                        
                        Label("\(String(format: "%.1f", entry.tokensPerSecond)) tok/s", systemImage: "speedometer")
                            .font(.caption)
                            .foregroundColor(.teal)
                    }
                }
                
                if entry.configuration.showQuickActions {
                    HStack(spacing: 12) {
                        WidgetButton(icon: "bubble.left", label: "Chat", color: .cyan)
                        WidgetButton(icon: "brain", label: "Models", color: .blue)
                        WidgetButton(icon: "speedometer", label: "Benchmark", color: .green)
                        WidgetButton(icon: "gear", label: "Settings", color: .orange)
                    }
                }
            }
            
            Spacer()
            
            // Right: Connection status
            VStack(alignment: .trailing, spacing: 12) {
                VStack(alignment: .trailing, spacing: 4) {
                    Label(entry.connectionStatus == .connected ? "Connected" : "Disconnected", 
                          systemImage: entry.connectionStatus == .connected ? "wifi" : "wifi.slash")
                        .font(.caption)
                        .foregroundColor(entry.connectionStatus == .connected ? .green : .red)
                    
                    Text("JARVIS VM")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                
                // Battery
                HStack(spacing: 4) {
                    Image(systemName: entry.isCharging ? "battery.100.bolt" : "battery.100")
                        .foregroundColor(entry.isCharging ? .green : .primary)
                    Text("\(Int(entry.batteryLevel * 100))%")
                        .font(.caption.monospaced())
                }
            }
            .frame(width: 100)
        }
        .padding()
    }
}

struct LargeWidgetView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("JARVIS")
                        .font(.title.weight(.bold))
                    Text(entry.modelName)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                
                // Status indicators
                HStack(spacing: 16) {
                    StatusIndicator(label: "Model", isActive: entry.isModelLoaded, detail: entry.modelName)
                    StatusIndicator(label: "Connection", isActive: entry.connectionStatus == .connected, detail: entry.connectionStatus == .connected ? "Connected" : "Disconnected")
                    StatusIndicator(label: "Battery", isActive: true, detail: "\(Int(entry.batteryLevel * 100))%")
                }
            }
            
            // Main stats
            HStack(spacing: 24) {
                StatBox(title: "Tokens", value: "\(entry.tokensGenerated)", unit: "generated", color: .cyan, icon: "cpu")
                StatBox(title: "Speed", value: String(format: "%.1f", entry.tokensPerSecond), unit: "tok/s", color: .teal, icon: "speedometer")
                StatBox(title: "Latency", value: "~50", unit: "ms", color: .orange, icon: "timer")
                StatBox(title: "Context", value: "4096", unit: "tokens", color: .blue, icon: "doc.text")
            }
            
            // Quick actions grid
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                LargeWidgetButton(icon: "bubble.left", label: "Chat", color: .cyan)
                LargeWidgetButton(icon: "brain", label: "Models", color: .blue)
                LargeWidgetButton(icon: "speedometer", label: "Benchmark", color: .green)
                LargeWidgetButton(icon: "gear", label: "Settings", color: .orange)
                LargeWidgetButton(icon: "mic", label: "Voice", color: .purple)
                LargeWidgetButton(icon: "doc.text", label: "Export", color: .orange)
                LargeWidgetButton(icon: "square.and.arrow.up", label: "Export", color: .pink)
                LargeWidgetButton(icon: "questionmark.circle", label: "Help", color: .gray)
            }
            
            // System info
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Label("JARVIS VM Connected", systemImage: "server.rack")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Label("Metal GPU Active", systemImage: "gpu")
                        .font(.caption2)
                        .foregroundColor(.green)
                }
                Spacer()
                Text("Last updated: \(Date(), formatter: relativeFormatter)")
                    .font(.caption2)
                    .foregroundColor(.tertiary)
            }
        }
        .padding()
    }
}

// MARK: - Accessory Views

struct AccessoryRectangularView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: entry.isModelLoaded ? "cpu.fill" : "cpu")
                    .foregroundColor(entry.isModelLoaded ? .green : .red)
                Text(entry.modelName)
                    .font(.headline)
                Spacer()
            }
            
            HStack {
                Label("\(entry.tokensGenerated)", systemImage: "cpu")
                Label(String(format: "%.1f tok/s", entry.tokensPerSecond), systemImage: "speedometer")
            }
            .font(.caption)
        }
    }
}

struct AccessoryInlineView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        Label {
            Text("\(entry.modelName): \(entry.tokensGenerated) tokens at \(String(format: "%.1f", entry.tokensPerSecond)) tok/s")
        } icon: {
            Image(systemName: entry.isModelLoaded ? "cpu.fill" : "cpu")
                .foregroundColor(entry.isModelLoaded ? .green : .red)
        }
    }
}

struct AccessoryCircularView: View {
    var entry: JARVISWidgetEntry
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.gray.opacity(0.3), lineWidth: 4)
            
            Circle()
                .trim(from: 0, to: min(entry.tokensPerSecond / 100, 1.0))
                .stroke(Color.cyan, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            
            VStack(spacing: 2) {
                Text("\(Int(entry.tokensPerSecond))")
                    .font(.title3.bold())
                Text("tok/s")
                    .font(.caption2)
            }
        }
    }
}

// MARK: - Helper Views

struct WidgetButton: View {
    let icon: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(color)
            Text(label)
                .font(.caption2.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color(UIColor.tertiarySystemBackground))
        .cornerRadius(8)
    }
}

struct LargeWidgetButton: View {
    let icon: String
    let label: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(color)
            Text(label)
                .font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(Color(UIColor.tertiarySystemBackground))
        .cornerRadius(12)
    }
}

struct StatusIndicator: View {
    let label: String
    let isActive: Bool
    let detail: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle()
                    .fill(isActive ? Color.green : Color.red)
                    .frame(width: 6, height: 6)
                Text(label)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Text(detail)
                .font(.caption2)
                .foregroundColor(.tertiary)
        }
    }
}

struct StatBox: View {
    let title: String
    let value: String
    let unit: String
    let color: Color
    let icon: String
    
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            Text(value)
                .font(.title.bold())
            Text(unit)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color(UIColor.tertiarySystemBackground))
        .cornerRadius(12)
    }
}

private let relativeFormatter: RelativeDateTimeFormatter = {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .abbreviated
    return formatter
}()