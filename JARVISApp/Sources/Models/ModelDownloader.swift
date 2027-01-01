import Foundation
import CryptoKit
import BackgroundTasks
import Combine

// MARK: - Errors

public enum ModelDownloadError: Error, LocalizedError, Sendable {
    case badResponse
    case httpStatus(Int)
    case transport(String)
    case fileWrite(String)
    case sizeMismatch(expected: Int64, actual: Int64)
    case checksumMismatch(expected: String, actual: String)
    case invalidModelFile
    case insufficientDiskSpace(requiredMB: Int64, availableMB: Int64)
    case backgroundDownloadNotSupported
    case backgroundSessionNotFound
    case resumeNotSupported
    case downloadCancelled
    case concurrentLimitReached
    case invalidDestination

    public var errorDescription: String? {
        switch self {
        case .badResponse:
            return "The model server returned an invalid response."
        case .httpStatus(let code):
            return "The model server returned HTTP \(code)."
        case .transport(let message):
            return "Download failed: \(message)"
        case .fileWrite(let message):
            return "Could not write the model file: \(message)"
        case .sizeMismatch(let expected, let actual):
            return "Download size mismatch (expected \(expected) bytes, received \(actual))."
        case .checksumMismatch(let expected, let actual):
            return "SHA-256 verification failed. Expected \(expected.prefix(12))…, got \(actual.prefix(12))…."
        case .invalidModelFile:
            return "The downloaded file is not a valid GGUF model."
        case .insufficientDiskSpace(let requiredMB, let availableMB):
            return "Not enough free storage: need \(requiredMB) MB, only \(availableMB) MB available."
        case .backgroundDownloadNotSupported:
            return "Background downloads require iOS 13+ and proper entitlements."
        case .backgroundSessionNotFound:
            return "Background session not found. App may have been terminated."
        case .resumeNotSupported:
            return "Server does not support resume (no Accept-Ranges header)."
        case .downloadCancelled:
            return "Download was cancelled."
        case .concurrentLimitReached:
            return "Maximum concurrent downloads reached."
        case .invalidDestination:
            return "Invalid download destination."
        }
    }
}

// MARK: - Configuration

/// Configuration for a model download.
public struct DownloadConfig: Sendable, Codable {
    public let url: URL
    public let destination: URL
    public let expectedBytes: Int64
    public let expectedSHA256: String
    public let useBackgroundSession: Bool
    public let backgroundIdentifier: String?
    public let allowResume: Bool
    public let maxConcurrentDownloads: Int

    public init(
        url: URL,
        destination: URL,
        expectedBytes: Int64 = 0,
        expectedSHA256: String = "",
        useBackgroundSession: Bool = false,
        backgroundIdentifier: String? = nil,
        allowResume: Bool = true,
        maxConcurrentDownloads: Int = 3
    ) {
        self.url = url
        self.destination = destination
        self.expectedBytes = expectedBytes
        self.expectedSHA256 = expectedSHA256
        self.useBackgroundSession = useBackgroundSession
        self.backgroundIdentifier = backgroundIdentifier
        self.allowResume = allowResume
        self.maxConcurrentDownloads = maxConcurrentDownloads
    }
}

/// Progress information for a download.
public struct DownloadProgress: Sendable, Equatable, Codable {
    public let bytesReceived: Int64
    public let totalBytes: Int64
    public let fraction: Double
    public let speedBytesPerSecond: Double?
    public let estimatedTimeRemaining: TimeInterval?
    public let isResuming: Bool

    public var percent: Int { Int(fraction * 100) }
    public var formattedSpeed: String {
        guard let speed = speedBytesPerSecond else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return "\(formatter.string(fromByteCount: Int64(speed)))/s"
    }
    public var formattedETA: String {
        guard let eta = estimatedTimeRemaining, eta > 0, eta < 86400 else { return "—" }
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: eta) ?? "—"
    }

    public init(
        bytesReceived: Int64,
        totalBytes: Int64,
        fraction: Double,
        speedBytesPerSecond: Double? = nil,
        estimatedTimeRemaining: TimeInterval? = nil,
        isResuming: Bool = false
    ) {
        self.bytesReceived = bytesReceived
        self.totalBytes = totalBytes
        self.fraction = fraction
        self.speedBytesPerSecond = speedBytesPerSecond
        self.estimatedTimeRemaining = estimatedTimeRemaining
        self.isResuming = isResuming
    }
}

/// Download task state.
public enum DownloadState: String, Sendable, Codable {
    case pending
    case preparing
    case downloading
    case paused
    case resuming
    case verifying
    case completed
    case failed
    case cancelled
}

/// Complete download task info.
public struct DownloadTask: Identifiable, Sendable, Codable {
    public let id: String
    public let config: DownloadConfig
    public var state: DownloadState
    public var progress: DownloadProgress
    public var error: String?
    public var startTime: Date?
    public var endTime: Date?
    public var resumeData: Data?

    public var duration: TimeInterval? {
        guard let start = startTime else { return nil }
        let end = endTime ?? Date()
        return end.timeIntervalSince(start)
    }

    public var averageSpeed: Double? {
        guard let duration = duration, duration > 0, progress.bytesReceived > 0 else { return nil }
        return Double(progress.bytesReceived) / duration
    }
}

// MARK: - Download Manager

/// Enhanced model downloader with background sessions, resume support, SHA-256 streaming,
/// concurrent download management, and disk space checking.
@MainActor
public final class ModelDownloader: ObservableObject, Sendable {
    public static let shared = ModelDownloader()

    // MARK: Published State

    @Published public private(set) var activeDownloads: [String: DownloadTask] = [:]
    @Published public private(set) var downloadHistory: [DownloadTask] = []
    @Published public private(set) var maxConcurrentDownloads = 3

    // MARK: Private State

    private let modelsDirectory: URL
    private let backgroundSessionIdentifier = "com.sanju.jarvis.model-download"
    private var backgroundSessions: [String: URLSession] = [:]
    private var foregroundDelegates: [String: DownloadDelegate] = [:]
    private var backgroundDelegates: [String: BackgroundDownloadDelegate] = [:]
    private let queue = DispatchQueue(label: "com.sanju.jarvis.download-manager", qos: .utility)

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.modelsDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        loadHistory()
    }

    // MARK: - Public API

    /// Download a model with full configuration.
    @discardableResult
    public func download(with config: DownloadConfig, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws -> Int64 {
        // Check concurrent limit
        let activeCount = activeDownloads.values.filter { $0.state == .downloading || $0.state == .preparing || $0.state == .resuming }.count
        if activeCount >= config.maxConcurrentDownloads {
            throw ModelDownloadError.concurrentLimitReached
        }

        // Check disk space
        let requiredBytes = config.expectedBytes > 0 ? config.expectedBytes + 100_000_000 : 500_000_000
        let availableBytes = availableDiskBytes()
        if availableBytes > 0 && availableBytes < requiredBytes {
            throw ModelDownloadError.insufficientDiskSpace(
                requiredMB: requiredBytes / 1_048_576,
                availableMB: availableBytes / 1_048_576
            )
        }

        // Check for existing partial download (resume)
        let partURL = config.destination.appendingPathExtension("part")
        let canResume = config.allowResume && FileManager.default.fileExists(atPath: partURL.path)

        let taskId = config.url.lastPathComponent
        let task = DownloadTask(
            id: taskId,
            config: config,
            state: canResume ? .resuming : .preparing,
            progress: DownloadProgress(bytesReceived: 0, totalBytes: config.expectedBytes, fraction: 0, isResuming: canResume),
            startTime: Date()
        )

        activeDownloads[taskId] = task
        saveHistory()

        do {
            let bytesReceived: Int64
            if config.useBackgroundSession {
                bytesReceived = try await downloadBackground(with: config, taskId: taskId, onProgress: onProgress)
            } else {
                bytesReceived = try await downloadForeground(with: config, taskId: taskId, canResume: canResume, onProgress: onProgress)
            }

            // Update task to completed
            var completedTask = activeDownloads[taskId]!
            completedTask.state = .completed
            completedTask.progress = DownloadProgress(
                bytesReceived: bytesReceived,
                totalBytes: config.expectedBytes > 0 ? config.expectedBytes : bytesReceived,
                fraction: 1.0,
                speedBytesPerSecond: completedTask.averageSpeed
            )
            completedTask.endTime = Date()
            activeDownloads[taskId] = completedTask
            moveToHistory(completedTask)

            onProgress(DownloadProgress(bytesReceived: bytesReceived, totalBytes: bytesReceived, fraction: 1.0))
            return bytesReceived

        } catch {
            var failedTask = activeDownloads[taskId]!
            failedTask.state = .failed
            failedTask.error = error.localizedDescription
            failedTask.endTime = Date()
            activeDownloads[taskId] = failedTask
            moveToHistory(failedTask)
            throw error
        }
    }

    /// Download with simple parameters (backward compatibility).
    @discardableResult
    public func download(
        from url: URL,
        to destination: URL,
        expectedBytes: Int64 = 0,
        expectedSHA256: String = "",
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        let config = DownloadConfig(
            url: url,
            destination: destination,
            expectedBytes: expectedBytes,
            expectedSHA256: expectedSHA256
        )
        return try await download(with: config) { progress in
            onProgress(progress.fraction)
        }
    }

    /// Pause an active download.
    public func pauseDownload(taskId: String) {
        guard var task = activeDownloads[taskId],
              task.state == .downloading || task.state == .resuming else { return }

        task.state = .paused
        activeDownloads[taskId] = task

        // Cancel the underlying task
        if let delegate = foregroundDelegates[taskId] {
            delegate.cancel()
        } else if let delegate = backgroundDelegates[taskId] {
            delegate.cancel()
        }
        saveHistory()
    }

    /// Resume a paused download.
    public func resumeDownload(taskId: String, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws {
        guard var task = activeDownloads[taskId], task.state == .paused else { return }

        let config = task.config
        activeDownloads.removeValue(forKey: taskId)

        try await download(with: config, onProgress: onProgress)
    }

    /// Cancel and remove a download.
    public func cancelDownload(taskId: String) {
        guard var task = activeDownloads[taskId] else { return }

        task.state = .cancelled
        task.endTime = Date()
        activeDownloads[taskId] = task

        if let delegate = foregroundDelegates[taskId] {
            delegate.cancel()
            foregroundDelegates.removeValue(forKey: taskId)
        } else if let delegate = backgroundDelegates[taskId] {
            delegate.cancel()
            backgroundDelegates.removeValue(forKey: taskId)
        }

        moveToHistory(task)
    }

    /// Cancel all active downloads.
    public func cancelAllDownloads() {
        for taskId in activeDownloads.keys {
            cancelDownload(taskId: taskId)
        }
    }

    /// Retry a failed download.
    public func retryDownload(taskId: String, onProgress: @escaping @Sendable (DownloadProgress) -> Void) async throws {
        guard let task = downloadHistory.first(where: { $0.id == taskId && $0.state == .failed }) else { return }
        try await download(with: task.config, onProgress: onProgress)
    }

    /// Clear download history.
    public func clearHistory() {
        downloadHistory.removeAll()
        saveHistory()
    }

    /// Get available disk space in bytes.
    public func availableDiskBytes() -> Int64 {
        guard let values = try? modelsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let capacity = values.volumeAvailableCapacityForImportantUsage else {
            return -1
        }
        return Int64(capacity)
    }

    /// Get formatted available disk space.
    public var availableDiskSpaceFormatted: String {
        let bytes = availableDiskBytes()
        if bytes < 0 { return "Unknown" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    // MARK: - Foreground Download

    private func downloadForeground(
        with config: DownloadConfig,
        taskId: String,
        canResume: Bool,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> Int64 {
        let partURL = config.destination.appendingPathExtension("part")
        let delegate = DownloadDelegate(
            config: config,
            partURL: partURL,
            canResume: canResume,
            onProgress: { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.updateProgress(taskId: taskId, progress: progress)
                    onProgress(progress)
                }
            }
        )

        foregroundDelegates[taskId] = delegate
        defer { foregroundDelegates.removeValue(forKey: taskId) }

        return try await delegate.run()
    }

    // MARK: - Background Download

    private func downloadBackground(
        with config: DownloadConfig,
        taskId: String,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> Int64 {
        guard let bgId = config.backgroundIdentifier ?? backgroundSessionIdentifier as String? else {
            throw ModelDownloadError.backgroundSessionNotFound
        }

        let partURL = config.destination.appendingPathExtension("part")
        let delegate = BackgroundDownloadDelegate(
            config: config,
            partURL: partURL,
            onProgress: { [weak self] progress in
                Task { @MainActor [weak self] in
                    self?.updateProgress(taskId: taskId, progress: progress)
                    onProgress(progress)
                }
            }
        )

        backgroundDelegates[taskId] = delegate
        defer { backgroundDelegates.removeValue(forKey: taskId) }

        let bgConfig = URLSessionConfiguration.background(withIdentifier: bgId)
        bgConfig.isDiscretionary = true
        bgConfig.sessionSendsLaunchEvents = true

        let session = URLSession(configuration: bgConfig, delegate: delegate, delegateQueue: nil)
        backgroundSessions[bgId] = session

        let task = session.downloadTask(with: config.url)
        task.earliestBeginDate = Date()
        task.countOfBytesClientExpectsToSend = 0
        task.countOfBytesClientExpectsToReceive = config.expectedBytes
        task.resume()

        return try await delegate.waitForCompletion(session: session)
    }

    // MARK: - Progress Updates

    private func updateProgress(taskId: String, progress: DownloadProgress) {
        guard var task = activeDownloads[taskId] else { return }
        task.progress = progress
        if task.state == .preparing || task.state == .resuming {
            task.state = .downloading
        }
        activeDownloads[taskId] = task
    }

    // MARK: - History Management

    private func moveToHistory(_ task: DownloadTask) {
        activeDownloads.removeValue(forKey: task.id)
        downloadHistory.insert(task, at: 0)
        if downloadHistory.count > 100 {
            downloadHistory = Array(downloadHistory.prefix(100))
        }
        saveHistory()
    }

    private func loadHistory() {
        let url = modelsDirectory.appendingPathComponent("download_history.json")
        guard let data = try? Data(contentsOf: url),
              let history = try? JSONDecoder().decode([DownloadTask].self, from: data) else { return }
        downloadHistory = history
    }

    private func saveHistory() {
        let url = modelsDirectory.appendingPathComponent("download_history.json")
        try? JSONEncoder().encode(downloadHistory).write(to: url)
    }

    // MARK: - Cleanup

    public func cleanupPartialDownloads() {
        let manager = FileManager.default
        if let urls = try? manager.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: nil) {
            for url in urls where url.pathExtension == "part" {
                try? manager.removeItem(at: url)
            }
        }
    }
}

// MARK: - Foreground Download Delegate

private final class DownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let config: DownloadConfig
    private let partURL: URL
    private let canResume: Bool
    private let onProgress: @Sendable (DownloadProgress) -> Void

    private var continuation: CheckedContinuation<Int64, Error>?
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?
    private var finished = false

    private var fileHandle: FileHandle?
    private var hasher = SHA256()
    private var received: Int64 = 0
    private var responseLength: Int64 = -1
    private var pendingError: Error?
    private var lastProgressAt = Date.distantPast
    private var lastBytesAt = Date()
    private var lastBytesReceived: Int64 = 0
    private var resumeOffset: Int64 = 0

    private let lock = NSLock()

    init(
        config: DownloadConfig,
        partURL: URL,
        canResume: Bool,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) {
        self.config = config
        self.partURL = partURL
        self.canResume = canResume
        self.onProgress = onProgress
        super.init()
    }

    func run() async throws -> Int64 {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                self.continuation = continuation
                startDownload()
            }
        } onCancel: {
            self.cancel()
        }
    }

    private func startDownload() {
        do {
            let manager = FileManager.default
            try manager.createDirectory(at: partURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            // Handle resume
            if canResume, manager.fileExists(atPath: partURL.path) {
                let attrs = try manager.attributesOfItem(atPath: partURL.path)
                resumeOffset = attrs[.size] as? Int64 ?? 0
                fileHandle = try FileHandle(forWritingTo: partURL)
                try fileHandle?.seekToEnd()
            } else {
                if manager.fileExists(atPath: partURL.path) {
                    try manager.removeItem(at: partURL)
                }
                manager.createFile(atPath: partURL.path, contents: nil)
                fileHandle = try FileHandle(forWritingTo: partURL)
                resumeOffset = 0
            }

            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 60
            configuration.timeoutIntervalForResource = 60 * 60 * 3
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            let queue = OperationQueue()
            queue.maxConcurrentOperationCount = 1
            queue.name = "jarvis.model-download"
            session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)

            var request = URLRequest(url: config.url)
            request.httpMethod = "GET"
            request.setValue("jarvis-ios/2.0", forHTTPHeaderField: "User-Agent")
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")

            // Add Range header for resume
            if resumeOffset > 0 {
                request.setValue("bytes=\(resumeOffset)-", forHTTPHeaderField: "Range")
            }

            dataTask = session!.dataTask(with: request)
            dataTask!.resume()

        } catch {
            fail(continuation: continuation!, error: ModelDownloadError.fileWrite(error.localizedDescription))
        }
    }

    // MARK: URLSessionDataDelegate

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let http = response as? HTTPURLResponse else {
            pendingError = ModelDownloadError.badResponse
            completionHandler(.cancel)
            return
        }

        // Check for resume support
        if resumeOffset > 0 {
            if http.statusCode != 206 {
                // Server doesn't support resume, restart from beginning
                resumeOffset = 0
                try? fileHandle?.close()
                try? FileManager.default.removeItem(at: partURL)
                FileManager.default.createFile(atPath: partURL.path, contents: nil)
                fileHandle = try? FileHandle(forWritingTo: partURL)
            }
        }

        guard (200...299).contains(http.statusCode) else {
            pendingError = ModelDownloadError.httpStatus(http.statusCode)
            completionHandler(.cancel)
            return
        }

        responseLength = http.expectedContentLength
        if responseLength > 0 && resumeOffset > 0 {
            responseLength += resumeOffset
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if pendingError != nil { return }
        guard let handle = fileHandle else {
            pendingError = ModelDownloadError.fileWrite("The download file is not open.")
            dataTask.cancel()
            return
        }
        do {
            try handle.write(contentsOf: data)
        } catch {
            pendingError = ModelDownloadError.fileWrite(error.localizedDescription)
            dataTask.cancel()
            return
        }
        hasher.update(data: data)
        received += Int64(data.count)

        // Calculate speed
        let now = Date()
        let timeSinceLastSpeed = now.timeIntervalSince(lastBytesAt)
        var speed: Double? = nil
        if timeSinceLastSpeed >= 1.0 {
            speed = Double(received - lastBytesReceived) / timeSinceLastSpeed
            lastBytesAt = now
            lastBytesReceived = received
        }

        let total = config.expectedBytes > 0 ? config.expectedBytes : responseLength
        let totalWithResume = total + resumeOffset
        let fraction = totalWithResume > 0 ? min(1.0, max(0.0, Double(received + resumeOffset) / Double(totalWithResume))) : 0

        if now.timeIntervalSince(lastProgressAt) >= 0.2 || fraction >= 1.0 {
            lastProgressAt = now
            let eta = speed.flatMap { $0 > 0 ? Double(totalWithResume - received - resumeOffset) / $0 : nil }
            onProgress(DownloadProgress(
                bytesReceived: received + resumeOffset,
                totalBytes: totalWithResume,
                fraction: fraction,
                speedBytesPerSecond: speed,
                estimatedTimeRemaining: eta,
                isResuming: resumeOffset > 0
            ))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        self.session = nil
        self.dataTask = nil
        lock.unlock()

        try? fileHandle?.close()
        fileHandle = nil

        if let pendingError {
            session.invalidateAndCancel()
            continuation?.resume(throwing: pendingError)
            return
        }

        if let error {
            session.invalidateAndCancel()
            if (error as? URLError)?.code == .cancelled || Task.isCancelled {
                continuation?.resume(throwing: CancellationError())
            } else {
                continuation?.resume(throwing: ModelDownloadError.transport(error.localizedDescription))
            }
            return
        }

        guard received > 0 || resumeOffset > 0 else {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.badResponse)
            return
        }

        let totalReceived = received + resumeOffset
        let expectedSize = config.expectedBytes > 0 ? config.expectedBytes : responseLength
        if expectedSize > 0 && totalReceived != expectedSize {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.sizeMismatch(expected: expectedSize, actual: totalReceived))
            return
        }

        // SHA-256 verification
        if !config.expectedSHA256.isEmpty {
            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            if digest.lowercased() != config.expectedSHA256.lowercased() {
                session.invalidateAndCancel()
                continuation?.resume(throwing: ModelDownloadError.checksumMismatch(expected: config.expectedSHA256, actual: digest))
                return
            }
        }

        // Validate GGUF magic bytes
        onProgress(DownloadProgress(
            bytesReceived: totalReceived,
            totalBytes: expectedSize > 0 ? expectedSize : totalReceived,
            fraction: 0.99,
            speedBytesPerSecond: nil,
            estimatedTimeRemaining: nil,
            isResuming: false
        ))

        guard hasGGUFMagic(at: partURL) else {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.invalidModelFile)
            return
        }

        do {
            let manager = FileManager.default
            if manager.fileExists(atPath: config.destination.path) {
                try manager.removeItem(at: config.destination)
            }
            try manager.moveItem(at: partURL, to: config.destination)
            session.finishTasksAndInvalidate()
            onProgress(DownloadProgress(
                bytesReceived: totalReceived,
                totalBytes: totalReceived,
                fraction: 1.0
            ))
            continuation?.resume(returning: totalReceived)
        } catch {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.fileWrite(error.localizedDescription))
        }
    }

    func cancel() {
        lock.lock()
        dataTask?.cancel()
        lock.unlock()
    }

    private func fail(continuation: CheckedContinuation<Int64, Error>, error: Error) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        self.continuation = nil
        let session = self.session
        self.session = nil
        self.dataTask = nil
        lock.unlock()
        try? fileHandle?.close()
        fileHandle = nil
        session?.invalidateAndCancel()
        continuation.resume(throwing: error)
    }
}

// MARK: - Background Download Delegate

private final class BackgroundDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let config: DownloadConfig
    private let partURL: URL
    private let onProgress: @Sendable (DownloadProgress) -> Void

    private var continuation: CheckedContinuation<Int64, Error>?
    private var finished = false
    private var bgHasher = SHA256()
    private var bgReceived: Int64 = 0
    private var bgLastProgressAt = Date.distantPast
    private var bgLastBytesAt = Date()
    private var bgLastBytesReceived: Int64 = 0
    private var session: URLSession?
    private var expectedTotal: Int64 = 0

    init(
        config: DownloadConfig,
        partURL: URL,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) {
        self.config = config
        self.partURL = partURL
        self.onProgress = onProgress
        super.init()
    }

    func waitForCompletion(session: URLSession) async throws -> Int64 {
        self.session = session
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                self.continuation = continuation
            }
        } onCancel: {
            self.session?.invalidateAndCancel()
        }
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard !finished else { return }

        do {
            let manager = FileManager.default
            try manager.createDirectory(at: partURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            if manager.fileExists(atPath: partURL.path) {
                try manager.removeItem(at: partURL)
            }
            try manager.moveItem(at: location, to: partURL)

            // Validate the downloaded file
            let fileHandle = try FileHandle(forReadingFrom: partURL)
            defer { try? fileHandle.close() }

            var buffer = Data()
            while let chunk = try fileHandle.read(upToCount: 8192), !chunk.isEmpty {
                buffer.append(chunk)
                bgHasher.update(data: chunk)
                bgReceived += Int64(chunk.count)

                let now = Date()
                if now.timeIntervalSince(bgLastProgressAt) >= 0.5 {
                    bgLastProgressAt = now
                    let fraction = expectedTotal > 0 ? min(1.0, Double(bgReceived) / Double(expectedTotal)) : 0
                    onProgress(DownloadProgress(
                        bytesReceived: bgReceived,
                        totalBytes: expectedTotal,
                        fraction: fraction,
                        speedBytesPerSecond: nil,
                        estimatedTimeRemaining: nil
                    ))
                }
            }

            let digest = bgHasher.finalize().map { String(format: "%02x", $0) }.joined()
            if !config.expectedSHA256.isEmpty && digest.lowercased() != config.expectedSHA256.lowercased() {
                finish(with: ModelDownloadError.checksumMismatch(expected: config.expectedSHA256, actual: digest))
                return
            }

            guard hasGGUFMagic(at: partURL) else {
                finish(with: ModelDownloadError.invalidModelFile)
                return
            }

            if manager.fileExists(atPath: config.destination.path) {
                try manager.removeItem(at: config.destination)
            }
            try manager.moveItem(at: partURL, to: config.destination)

            finish(with: nil, bytesReceived: bgReceived)
        } catch {
            finish(with: ModelDownloadError.fileWrite(error.localizedDescription))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        bgReceived = totalBytesWritten
        expectedTotal = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : config.expectedBytes

        let now = Date()
        if now.timeIntervalSince(bgLastProgressAt) >= 0.5 {
            bgLastProgressAt = now

            // Calculate speed
            var speed: Double? = nil
            if now.timeIntervalSince(bgLastBytesAt) >= 1.0 {
                speed = Double(bgReceived - bgLastBytesReceived) / now.timeIntervalSince(bgLastBytesAt)
                bgLastBytesAt = now
                bgLastBytesReceived = bgReceived
            }

            let fraction = expectedTotal > 0 ? Double(bgReceived) / Double(expectedTotal) : 0
            let eta = speed.flatMap { $0 > 0 ? Double(expectedTotal - bgReceived) / $0 : nil }

            onProgress(DownloadProgress(
                bytesReceived: bgReceived,
                totalBytes: expectedTotal,
                fraction: fraction,
                speedBytesPerSecond: speed,
                estimatedTimeRemaining: eta
            ))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if finished { return }
        if let error = error {
            if (error as? URLError)?.code == .cancelled {
                finish(with: CancellationError())
            } else {
                finish(with: ModelDownloadError.transport(error.localizedDescription))
            }
        }
        // Successful completion handled in didFinishDownloadingTo
    }

    func cancel() {
        session?.invalidateAndCancel()
        finish(with: CancellationError())
    }

    private func finish(with error: Error?, bytesReceived: Int64 = 0) {
        if finished { return }
        finished = true
        let continuation = self.continuation
        self.continuation = nil

        session?.invalidateAndCancel()

        if let error {
            continuation?.resume(throwing: error)
        } else {
            onProgress(DownloadProgress(
                bytesReceived: bytesReceived > 0 ? bytesReceived : bgReceived,
                totalBytes: bytesReceived > 0 ? bytesReceived : bgReceived,
                fraction: 1.0
            ))
            continuation?.resume(returning: bytesReceived > 0 ? bytesReceived : bgReceived)
        }
    }
}

// MARK: - Utility

/// Check if a file has the GGUF magic bytes.
public func hasGGUFMagic(at url: URL) -> Bool {
    guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
    defer { try? handle.close() }
    guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
    return data == Data([0x47, 0x47, 0x55, 0x46]) // "GGUF"
}

// MARK: - Multi-Download Manager

/// Manages multiple concurrent downloads with queue and priorities.
@MainActor
public final class MultiDownloadManager: ObservableObject, Sendable {
    public static let shared = MultiDownloadManager()

    @Published public private(set) var queue: [QueuedDownload] = []
    @Published public private(set) var isProcessing = false

    private let downloader = ModelDownloader.shared
    private var currentTask: Task<Void, Never>?

    private init() {}

    /// Add a download to the queue.
    public func enqueue(_ download: QueuedDownload) {
        queue.append(download)
        queue.sort { $0.priority > $1.priority }
        processQueue()
    }

    /// Add multiple downloads.
    public func enqueue(_ downloads: [QueuedDownload]) {
        queue.append(contentsOf: downloads)
        queue.sort { $0.priority > $1.priority }
        processQueue()
    }

    /// Remove a download from queue.
    public func removeFromQueue(id: String) {
        queue.removeAll { $0.id == id }
    }

    /// Clear the queue.
    public func clearQueue() {
        queue.removeAll()
    }

    private func processQueue() {
        guard !isProcessing, !queue.isEmpty else { return }

        isProcessing = true
        currentTask = Task {
            while !queue.isEmpty && !Task.isCancelled {
                let download = queue.removeFirst()
                do {
                    _ = try await downloader.download(with: download.config) { progress in
                        download.onProgress?(progress)
                    }
                    download.onComplete?(.success(()))
                } catch {
                    download.onComplete?(.failure(error))
                }
            }
            isProcessing = false
        }
    }

    public func cancelAll() {
        currentTask?.cancel()
        currentTask = nil
        downloader.cancelAllDownloads()
        queue.removeAll()
        isProcessing = false
    }
}

/// A queued download with priority and callbacks.
public struct QueuedDownload: Identifiable, Sendable {
    public let id: String
    public let config: DownloadConfig
    public let priority: Int
    public let onProgress: (@Sendable (DownloadProgress) -> Void)?
    public let onComplete: (@Sendable (Result<Void, Error>) -> Void)?

    public init(
        id: String = UUID().uuidString,
        config: DownloadConfig,
        priority: Int = 0,
        onProgress: (@Sendable (DownloadProgress) -> Void)? = nil,
        onComplete: (@Sendable (Result<Void, Error>) -> Void)? = nil
    ) {
        self.id = id
        self.config = config
        self.priority = priority
        self.onProgress = onProgress
        self.onComplete = onComplete
    }
}