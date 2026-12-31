import Foundation

/// Model downloader with progress tracking and resume support
@MainActor
final class ModelDownloader: ObservableObject {
    static let shared = ModelDownloader()

    @Published var activeDownloads: [String: DownloadTask] = [:]
    @Published var completedDownloads: [String: DownloadTask] = [:]
    @Published var failedDownloads: [String: DownloadTask] = [:]

    private var downloadTasks: [String: URLSessionDownloadTask] = [:]
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 3600 // 1 hour for large models
        session = URLSession(configuration: config, delegate: nil, delegateQueue: .main)
    }

    func downloadModel(_ catalogModel: CatalogModel, destination: URL) async throws {
        let taskId = catalogModel.id

        // Check for existing partial download
        let resumeData = getResumeData(for: taskId)
        
        let task: URLSessionDownloadTask
        if let resumeData = resumeData {
            task = session.downloadTask(withResumeData: resumeData)
        } else {
            guard let url = URL(string: catalogModel.downloadURL) else {
                throw DownloadError.invalidURL
            }
            var request = URLRequest(url: url)
            request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
            task = session.downloadTask(with: request)
        }

        let downloadTask = DownloadTask(
            id: taskId,
            model: catalogModel,
            destination: destination,
            resumeData: resumeData
        )
        
        activeDownloads[taskId] = downloadTask
        downloadTasks[taskId] = task

        // Start progress observation
        observeProgress(for: taskId)

        task.resume()

        // Wait for completion
        try await withCheckedThrowingContinuation { continuation in
            downloadTask.completionContinuation = continuation
        }
    }

    func pauseDownload(_ taskId: String) {
        guard let task = downloadTasks[taskId] else { return }
        
        task.cancel { [weak self] resumeData in
            Task { @MainActor in
                self?.activeDownloads[taskId]?.resumeData = resumeData
                self?.activeDownloads[taskId]?.status = .paused
            }
        }
    }

    func resumeDownload(_ taskId: String) {
        guard var downloadTask = activeDownloads[taskId],
              downloadTask.status == .paused,
              let resumeData = downloadTask.resumeData else { return }

        let task = session.downloadTask(withResumeData: resumeData)
        downloadTasks[taskId] = task
        downloadTask.status = .downloading
        activeDownloads[taskId] = downloadTask
        task.resume()
        observeProgress(for: taskId)
    }

    func cancelDownload(_ taskId: String) {
        downloadTasks[taskId]?.cancel()
        downloadTasks.removeValue(forKey: taskId)
        activeDownloads.removeValue(forKey: taskId)
        // Clean up partial file
        if let task = activeDownloads[taskId] {
            try? FileManager.default.removeItem(at: task.destination)
        }
    }

    func retryDownload(_ taskId: String) {
        guard let task = failedDownloads[taskId] else { return }
        failedDownloads.removeValue(forKey: taskId)
        // Restart download
        Task {
            try? await downloadModel(task.model, destination: task.destination)
        }
    }

    private func observeProgress(for taskId: String) {
        guard let task = downloadTasks[taskId] else { return }
        
        // Use KVO or delegate for progress - simplified here
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] timer in
            guard let self = self,
                  let downloadTask = self.activeDownloads[taskId],
                  let urlTask = self.downloadTasks[taskId] else {
                timer.invalidate()
                return
            }

            let progress = urlTask.progress.fractionCompleted
            downloadTask.progress = progress
            downloadTask.bytesWritten = urlTask.progress.completedUnitCount
            downloadTask.totalBytes = urlTask.progress.totalUnitCount

            if urlTask.progress.isFinished {
                timer.invalidate()
            }
        }
    }

    private func getResumeData(for taskId: String) -> Data? {
        // Check for partial download file
        let tempDir = FileManager.default.temporaryDirectory
        let resumeFile = tempDir.appendingPathComponent("\(taskId).resume")
        return try? Data(contentsOf: resumeFile)
    }

    private func saveResumeData(_ data: Data, for taskId: String) {
        let tempDir = FileManager.default.temporaryDirectory
        let resumeFile = tempDir.appendingPathComponent("\(taskId).resume")
        try? data.write(to: resumeFile)
    }
}

// MARK: - Download Types

struct DownloadTask: Identifiable {
    let id: String
    let model: CatalogModel
    let destination: URL
    var resumeData: Data?
    var progress: Double = 0
    var bytesWritten: Int64 = 0
    var totalBytes: Int64 = 0
    var status: DownloadStatus = .pending
    var error: String?
    var completionContinuation: CheckedContinuation<Void, Error>?

    var formattedProgress: String {
        if totalBytes > 0 {
            let mbWritten = Double(bytesWritten) / (1024 * 1024)
            let mbTotal = Double(totalBytes) / (1024 * 1024)
            return String(format: "%.1f / %.1f MB", mbWritten, mbTotal)
        }
        return "\(Int(progress * 100))%"
    }

    var speedString: String {
        // Would calculate from progress over time
        return "—"
    }
}

enum DownloadStatus: String {
    case pending = "Pending"
    case downloading = "Downloading"
    case paused = "Paused"
    case completed = "Completed"
    case failed = "Failed"
}

enum DownloadError: LocalizedError {
    case invalidURL
    case noSpace
    case cancelled
    case checksumMismatch
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid download URL"
        case .noSpace: return "Insufficient storage space"
        case .cancelled: return "Download cancelled"
        case .checksumMismatch: return "File checksum verification failed"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        }
    }
}

// MARK: - SHA256 Verification

extension ModelDownloader {
    func verifyChecksum(fileURL: URL, expectedSHA256: String) async throws -> Bool {
        let data = try Data(contentsOf: fileURL)
        let hash = SHA256.hash(data: data)
        let hashString = hash.compactMap { String(format: "%02x", $0) }.joined()
        return hashString.lowercased() == expectedSHA256.lowercased()
    }
}

import CryptoKit