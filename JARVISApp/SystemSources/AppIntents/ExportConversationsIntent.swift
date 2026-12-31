//
//  ExportConversationsIntent.swift
//  JARVISApp
//
//  Export conversations with format and model inclusion options.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ExportConversationsIntent: AppIntent {
    static let title: LocalizedStringResource = "Export JARVIS Conversations"
    static let description = IntentDescription(
        "Export conversations to JSON or Markdown format. Optionally include model metadata.",
        categoryName: "Data",
        searchKeywords: ["export", "backup", "conversations", "json", "markdown", "save"]
    )

    @Parameter(title: "Format", description: "Export format")
    var format: ExportFormatType

    @Parameter(title: "Include Models", description: "Include model information in export", default: true)
    var includeModels: Bool

    @Parameter(title: "Include Timestamps", description: "Include message timestamps", default: true)
    var includeTimestamps: Bool

    @Parameter(title: "Conversations", description: "Specific conversations to export (exports all if empty)")
    var conversations: [JARVISConversationEntity]?

    @Parameter(title: "Destination", description: "Where to save the export file")
    var destination: ExportDestination

    public init() {}

    public init(
        format: ExportFormatType = .json,
        includeModels: Bool = true,
        includeTimestamps: Bool = true,
        conversations: [JARVISConversationEntity]? = nil,
        destination: ExportDestination = .filesApp
    ) {
        self.format = format
        self.includeModels = includeModels
        self.includeTimestamps = includeTimestamps
        self.conversations = conversations
        self.destination = destination
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let memoryManager = await MainActor.run { MemoryManager.shared }

        let convsToExport: [Conversation]
        if let selectedConvs = conversations {
            let allConvs = await MainActor.run { memoryManager.allConversations }
            convsToExport = selectedConvs.compactMap { entity in
                allConvs.first(where: { $0.id.uuidString == entity.id })
            }
        } else {
            convsToExport = await MainActor.run { memoryManager.allConversations }
        }

        guard !convsToExport.isEmpty else {
            throw IntentError("No conversations to export")
        }

        let exportData: Data
        let fileExtension: String
        let utType: UTType

        switch format {
        case .json:
            exportData = try await MainActor.run {
                try memoryManager.exportConversationsJSON()
            }
            fileExtension = "json"
            utType = .json
        case .markdown:
            let markdown = await MainActor.run { memoryManager.exportConversationsMarkdown() }
            exportData = markdown.data(using: .utf8) ?? Data()
            fileExtension = "md"
            utType = .plainText
        }

        // Filter conversations if specific ones selected
        if conversations != nil {
            // For JSON, we need to re-encode with filtered conversations
            if format == .json {
                let filteredFormat = MemoryManager.ExportFormat(
                    version: 1,
                    exportedAt: Date(),
                    appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
                    conversations: convsToExport
                )
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                exportData = try encoder.encode(filteredFormat)
            }
        }

        // Save to destination
        let fileName = "JARVIS_Export_\(DateFormatter.iso8601FileName.string(from: Date())).\(fileExtension)"
        let url: URL

        switch destination {
        case .filesApp:
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            url = docs.appendingPathComponent(fileName)
            try exportData.write(to: url, options: .atomic)

        case .iCloudDrive:
            guard let icloud = FileManager.default.url(forUbiquityContainerIdentifier: nil) else {
                throw IntentError("iCloud Drive not available")
            }
            let jarvisFolder = icloud.appendingPathComponent("JARVIS/Exports", isDirectory: true)
            try? FileManager.default.createDirectory(at: jarvisFolder, withIntermediateDirectories: true)
            url = jarvisFolder.appendingPathComponent(fileName)
            try exportData.write(to: url, options: .atomic)

        case .shareSheet:
            // For share sheet, we return the data and let the system handle it
            return .result(
                value: "Export ready for sharing (\(convsToExport.count) conversations, \(format.rawValue.uppercased()))",
                dialog: "Export ready. Choose where to share.",
                view: ExportResultView(
                    format: format,
                    conversationCount: convsToExport.count,
                    fileSize: exportData.count,
                    destination: destination
                )
            )
        }

        let sizeMB = Double(exportData.count) / 1_048_576
        let sizeStr = sizeMB >= 1 ? String(format: "%.2f MB", sizeMB) : String(format: "%.0f KB", Double(exportData.count) / 1024)

        return .result(
            value: "Exported \(convsToExport.count) conversations to \(fileName) (\(sizeStr))",
            dialog: "Export complete. Saved \(convsToExport.count) conversations.",
            view: ExportResultView(
                format: format,
                conversationCount: convsToExport.count,
                fileSize: exportData.count,
                destination: destination
            )
        )
    }
}

@available(iOS 16.0, *)
enum ExportFormatType: String, AppEnum, CaseIterable, Sendable {
    case json = "json"
    case markdown = "markdown"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Export Format"
    static var caseDisplayRepresentations: [ExportFormatType: DisplayRepresentation] = [
        .json: "JSON (Full Data)",
        .markdown: "Markdown (Readable)"
    ]
}

@available(iOS 16.0, *)
enum ExportDestination: String, AppEnum, CaseIterable, Sendable {
    case filesApp = "filesApp"
    case iCloudDrive = "iCloudDrive"
    case shareSheet = "shareSheet"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Export Destination"
    static var caseDisplayRepresentations: [ExportDestination: DisplayRepresentation] = [
        .filesApp: "Files App (On Device)",
        .iCloudDrive: "iCloud Drive",
        .shareSheet: "Share Sheet"
    ]
}

/// Result view for export
@available(iOS 16.0, *)
struct ExportResultView: View {
    let format: ExportFormatType
    let conversationCount: Int
    let fileSize: Int
    let destination: ExportDestination

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: format == .json ? "doc.text.fill" : "doc.richtext.fill")
                    .foregroundColor(format == .json ? .blue : .green)
                Text("Export Complete")
                    .font(.headline)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                ExportInfoRow(label: "Format", value: format.rawValue.uppercased())
                ExportInfoRow(label: "Conversations", value: "\(conversationCount)")
                ExportInfoRow(label: "File Size", value: formatFileSize(fileSize))
                ExportInfoRow(label: "Destination", value: destination.displayName)
            }

            if destination == .shareSheet {
                Text("Tap to share the export file")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.top, 4)
            }
        }
        .padding()
    }

    private func formatFileSize(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576
        return mb >= 1 ? String(format: "%.2f MB", mb) : String(format: "%.0f KB", Double(bytes) / 1024)
    }
}

@available(iOS 16.0, *)
struct ExportInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced())
        }
    }
}

extension ExportDestination {
    var displayName: String {
        switch self {
        case .filesApp: return "Files App"
        case .iCloudDrive: return "iCloud Drive"
        case .shareSheet: return "Share Sheet"
        }
    }
}

private extension DateFormatter {
    static let iso8601FileName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}

/// Intent to import conversations
@available(iOS 16.0, *)
@preconcurrency
struct ImportConversationsIntent: AppIntent {
    static let title: LocalizedStringResource = "Import JARVIS Conversations"
    static let description = IntentDescription("Import conversations from a JSON export file")

    @Parameter(title: "File", description: "JSON export file to import")
    var file: IntentFile

    @Parameter(title: "Merge", description: "Merge with existing conversations (false = replace all)", default: true)
    var merge: Bool

    public init() {}

    public init(file: IntentFile, merge: Bool = true) {
        self.file = file
        self.merge = merge
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let memoryManager = await MainActor.run { MemoryManager.shared }
        let data = try Data(contentsOf: file.url)
        let count = try await MainActor.run { try memoryManager.importConversations(from: data, merge: merge) }

        return .result(
            value: "Imported \(count) conversations\(merge ? " (merged)" : " (replaced)")",
            dialog: "Import complete. \(count) conversations added."
        )
    }
}
