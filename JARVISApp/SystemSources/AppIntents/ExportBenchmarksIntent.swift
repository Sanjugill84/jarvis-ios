//
//  ExportBenchmarksIntent.swift
//  JARVISApp
//
//  Export benchmark results in various formats.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ExportBenchmarksIntent: AppIntent {
    static let title: LocalizedStringResource = "Export JARVIS Benchmarks"
    static let description = IntentDescription(
        "Export benchmark history to JSON, CSV, or Markdown for analysis.",
        categoryName: "Data",
        searchKeywords: ["export", "benchmark", "results", "csv", "json", "markdown"]
    )

    @Parameter(title: "Format", description: "Export format")
    var format: BenchmarkExportFormat

    @Parameter(title: "Model", description: "Filter by specific model (exports all if not specified)")
    var model: JARVISModelEntity?

    @Parameter(title: "Destination", description: "Where to save the export")
    var destination: ExportDestination

    public init() {}

    public init(format: BenchmarkExportFormat = .json, model: JARVISModelEntity? = nil, destination: ExportDestination = .filesApp) {
        self.format = format
        self.model = model
        self.destination = destination
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        let history = defaults.array(forKey: "jarvis.benchmarks") as? [[String: Any]] ?? []

        var results = history.compactMap { dict -> JARVISBenchmarkEntity? in
            guard
                let id = dict["id"] as? String,
                let modelId = dict["modelId"] as? String,
                let modelName = dict["modelName"] as? String,
                let tokSec = dict["tokensPerSecond"] as? Double,
                let promptTokens = dict["promptTokens"] as? Int,
                let generatedTokens = dict["generatedTokens"] as? Int,
                let latencyMs = dict["latencyMs"] as? Double,
                let memoryMB = dict["memoryUsedMB"] as? Double,
                let timestamp = dict["timestamp"] as? TimeInterval
            else { return nil }

            return JARVISBenchmarkEntity(
                id: id, modelId: modelId, modelName: modelName,
                tokensPerSecond: tokSec, promptTokens: promptTokens,
                generatedTokens: generatedTokens, latencyMs: latencyMs,
                memoryUsedMB: memoryMB, timestamp: Date(timeIntervalSince1970: timestamp)
            )
        }

        // Filter by model if specified
        if let modelEntity = model {
            results = results.filter { $0.modelId == modelEntity.id }
        }

        guard !results.isEmpty else {
            throw IntentError("No benchmark results to export\(model != nil ? " for \(model!.name)" : "")")
        }

        // Sort by date (newest first)
        results.sort { $0.timestamp > $1.timestamp }

        // Generate export data
        let exportData: Data
        let fileExtension: String

        switch format {
        case .json:
            exportData = try generateJSON(results)
            fileExtension = "json"
        case .csv:
            exportData = try generateCSV(results)
            fileExtension = "csv"
        case .markdown:
            exportData = generateMarkdown(results)
            fileExtension = "md"
        }

        // Save to destination
        let fileName = "JARVIS_Benchmarks_\(DateFormatter.iso8601FileName.string(from: Date())).\(fileExtension)"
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
            let jarvisFolder = icloud.appendingPathComponent("JARVIS/Benchmarks", isDirectory: true)
            try? FileManager.default.createDirectory(at: jarvisFolder, withIntermediateDirectories: true)
            url = jarvisFolder.appendingPathComponent(fileName)
            try exportData.write(to: url, options: .atomic)

        case .shareSheet:
            return .result(
                value: "Benchmark export ready for sharing (\(results.count) results, \(format.rawValue.uppercased()))",
                dialog: "Export ready. Choose where to share.",
                view: BenchmarkExportResultView(format: format, resultCount: results.count, fileSize: exportData.count)
            )
        }

        let sizeMB = Double(exportData.count) / 1_048_576
        let sizeStr = sizeMB >= 1 ? String(format: "%.2f MB", sizeMB) : String(format: "%.0f KB", Double(exportData.count) / 1024)

        return .result(
            value: "Exported \(results.count) benchmarks to \(fileName) (\(sizeStr))",
            dialog: "Export complete. \(results.count) benchmark results saved.",
            view: BenchmarkExportResultView(format: format, resultCount: results.count, fileSize: exportData.count)
        )
    }

    private func generateJSON(_ results: [JARVISBenchmarkEntity]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(results)
    }

    private func generateCSV(_ results: [JARVISBenchmarkEntity]) throws -> Data {
        var csv = "ID,Model ID,Model Name,Tokens Per Second,Prompt Tokens,Generated Tokens,Latency (ms),Memory (MB),Timestamp\n"
        for result in results {
            csv += "\(result.id),\(result.modelId),\(result.modelName),\(result.tokensPerSecond),\(result.promptTokens),\(result.generatedTokens),\(result.latencyMs),\(result.memoryUsedMB),\(result.timestamp.timeIntervalSince1970)\n"
        }
        return csv.data(using: .utf8) ?? Data()
    }

    private func generateMarkdown(_ results: [JARVISBenchmarkEntity]) -> Data {
        var md = "# JARVIS Benchmark Export\n\n"
        md += "Exported: \(DateFormatter.iso8601.string(from: Date()))\n"
        md += "Total Results: \(results.count)\n\n"

        // Summary table
        md += "## Summary\n\n"
        md += "| Model | Runs | Avg Speed (tok/s) | Best Speed | Avg Latency (ms) |\n"
        md += "|-------|------|-------------------|------------|------------------|\n"

        let grouped = Dictionary(grouping: results, by: { $0.modelName })
        for (modelName, modelResults) in grouped.sorted(by: { $0.key < $1.key }) {
            let avgSpeed = modelResults.map { $0.tokensPerSecond }.reduce(0, +) / Double(modelResults.count)
            let bestSpeed = modelResults.map { $0.tokensPerSecond }.max() ?? 0
            let avgLatency = modelResults.map { $0.latencyMs }.reduce(0, +) / Double(modelResults.count)
            md += "| \(modelName) | \(modelResults.count) | \(String(format: "%.1f", avgSpeed)) | \(String(format: "%.1f", bestSpeed)) | \(String(format: "%.0f", avgLatency)) |\n"
        }

        md += "\n## Detailed Results\n\n"
        md += "| Date | Model | Tokens/s | Latency | Tokens | Memory |\n"
        md += "|------|-------|----------|---------|--------|--------|\n"

        for result in results {
            let dateStr = DateFormatter.iso8601.string(from: result.timestamp)
            md += "| \(dateStr) | \(result.modelName) | \(String(format: "%.1f", result.tokensPerSecond)) | \(Int(result.latencyMs))ms | \(result.generatedTokens) | \(String(format: "%.0f", result.memoryUsedMB)) MB |\n"
        }

        return md.data(using: .utf8) ?? Data()
    }
}

@available(iOS 16.0, *)
enum BenchmarkExportFormat: String, AppEnum, CaseIterable, Sendable {
    case json = "json"
    case csv = "csv"
    case markdown = "markdown"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Export Format"
    static var caseDisplayRepresentations: [BenchmarkExportFormat: DisplayRepresentation] = [
        .json: "JSON (Structured Data)",
        .csv: "CSV (Spreadsheet)",
        .markdown: "Markdown (Report)"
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

@available(iOS 16.0, *)
struct BenchmarkExportResultView: View {
    let format: BenchmarkExportFormat
    let resultCount: Int
    let fileSize: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "doc.text.fill")
                    .foregroundColor(formatColor)
                Text("Benchmark Export Complete")
                    .font(.headline)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                ExportInfoRow(label: "Format", value: format.rawValue.uppercased())
                ExportInfoRow(label: "Results", value: "\(resultCount)")
                ExportInfoRow(label: "File Size", value: formatFileSize(fileSize))
            }

            Text("Data exported successfully")
                .font(.caption)
                .foregroundColor(.green)
                .padding(.top, 4)
        }
        .padding()
    }

    var formatColor: Color {
        switch format {
        case .json: return .blue
        case .csv: return .green
        case .markdown: return .orange
        }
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

private extension DateFormatter {
    static let iso8601: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    static let iso8601FileName: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}

/// Intent to clear benchmark history
@available(iOS 16.0, *)
@preconcurrency
struct ClearBenchmarksIntent: AppIntent {
    static let title: LocalizedStringResource = "Clear JARVIS Benchmarks"
    static let description = IntentDescription("Clear all benchmark history")

    @Parameter(title: "Confirm", description: "Type 'CLEAR' to confirm", default: "")
    var confirmation: String

    public init() {}

    public init(confirmation: String = "") {
        self.confirmation = confirmation
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirmation == "CLEAR" else {
            throw IntentError("Please type 'CLEAR' to confirm")
        }

        let defaults = UserDefaults(suiteName: "group.com.sanju.jarvis.agi") ?? .standard
        defaults.removeObject(forKey: "jarvis.benchmarks")

        return .result(
            value: "Benchmark history cleared",
            dialog: "All benchmark results deleted."
        )
    }
}
