import Foundation
import CryptoKit
import BackgroundTasks

/// Errors raised while downloading or validating a model file.
enum ModelDownloadError: Error, LocalizedError {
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

    var errorDescription: String? {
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
        }
    }
}

/// Configuration for a model download.
struct DownloadConfig: Sendable {
    let url: URL
    let destination: URL
    let expectedBytes: Int64
    let expectedSHA256: String
    let useBackgroundSession: Bool
    let backgroundIdentifier: String?

    init(
        url: URL,
        destination: URL,
        expectedBytes: Int64 = 0,
        expectedSHA256: String = "",
        useBackgroundSession: Bool = false,
        backgroundIdentifier: String? = nil
    ) {
        self.url = url
        self.destination = destination
        self.expectedBytes = expectedBytes
        self.expectedSHA256 = expectedSHA256
        self.useBackgroundSession = useBackgroundSession
        self.backgroundIdentifier = backgroundIdentifier
    }
}

/// Progress information for a download.
struct DownloadProgress: Sendable, Equatable {
    let bytesReceived: Int64
    let totalBytes: Int64
    let fraction: Double
    let speedBytesPerSecond: Double?
    let estimatedTimeRemaining: TimeInterval?

    var percent: Int { Int(fraction * 100) }
}

/// Streams a model download to a `.part` file with progress and SHA-256 verification.
/// Uses URLSessionDataDelegate so data is written in chunks without per-byte overhead.
/// Supports both foreground and background downloads.
enum ModelDownloader {
    private static let backgroundSessionIdentifier = "com.sanju.jarvis.agi.model-download"

    /// Download a model with foreground session (current behavior).
    static func download(
        from url: URL,
        to destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        let config = DownloadConfig(
            url: url,
            destination: destination,
            expectedBytes: expectedBytes,
            expectedSHA256: expectedSHA256,
            useBackgroundSession: false
        )
        return try await download(with: config, onProgress: onProgress)
    }

    /// Download a model with optional background session support.
    static func download(
        with config: DownloadConfig,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        if config.useBackgroundSession {
            return try await downloadBackground(with: config, onProgress: onProgress)
        } else {
            return try await downloadForeground(with: config, onProgress: onProgress)
        }
    }

    /// Foreground download (original implementation).
    private static func downloadForeground(
        with config: DownloadConfig,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        let partURL = config.destination.appendingPathExtension("part")
        let delegate = DownloadDelegate(
            url: config.url,
            partURL: partURL,
            destination: config.destination,
            expectedBytes: config.expectedBytes,
            expectedSHA256: config.expectedSHA256,
            onProgress: onProgress
        )
        do {
            return try await delegate.run()
        } catch {
            try? FileManager.default.removeItem(at: partURL)
            throw error
        }
    }

    /// Background download using URLSessionDownloadTask.
    /// Survives app termination and continues when app is relaunched.
    private static func downloadBackground(
        with config: DownloadConfig,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        guard let bgId = config.backgroundIdentifier ?? backgroundSessionIdentifier as String? else {
            throw ModelDownloadError.backgroundSessionNotFound
        }

        let partURL = config.destination.appendingPathExtension("part")
        let delegate = BackgroundDownloadDelegate(
            url: config.url,
            partURL: partURL,
            destination: config.destination,
            expectedBytes: config.expectedBytes,
            expectedSHA256: config.expectedSHA256,
            onProgress: onProgress
        )

        let bgConfig = URLSessionConfiguration.background(withIdentifier: bgId)
        bgConfig.isDiscretionary = true
        bgConfig.sessionSendsLaunchEvents = true

        let session = URLSession(configuration: bgConfig, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: config.url)
        task.earliestBeginDate = Date()
        task.countOfBytesClientExpectsToSend = 0
        task.countOfBytesClientExpectsToReceive = config.expectedBytes
        task.resume()

        return try await delegate.waitForCompletion(session: session)
    }

    /// Create a background download task that can be resumed later.
    /// Returns the task identifier for tracking.
    static func createBackgroundDownloadTask(
        for url: URL,
        to destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String
    ) -> URLSessionDownloadTask {
        let bgConfig = URLSessionConfiguration.background(withIdentifier: backgroundSessionIdentifier)
        bgConfig.isDiscretionary = true
        bgConfig.sessionSendsLaunchEvents = true
        let session = URLSession(configuration: bgConfig, delegate: nil, delegateQueue: nil)
        let task = session.downloadTask(with: url)
        task.earliestBeginDate = Date()
        return task
    }
}

/// Non-isolated URLSession delegate that writes chunks and hashes them incrementally.
private final class DownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let url: URL
    private let partURL: URL
    private let destination: URL
    private let expectedBytes: Int64
    private let expectedSHA256: String
    private let onProgress: @Sendable (Double) -> Void

    private let lock = NSLock()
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

    init(
        url: URL,
        partURL: URL,
        destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) {
        self.url = url
        self.partURL = partURL
        self.destination = destination
        self.expectedBytes = expectedBytes
        self.expectedSHA256 = expectedSHA256
        self.onProgress = onProgress
        super.init()
    }

    func run() async throws -> Int64 {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                self.lock.lock()
                self.continuation = continuation
                self.lock.unlock()

                do {
                    let manager = FileManager.default
                    try manager.createDirectory(at: partURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                    if manager.fileExists(atPath: partURL.path) {
                        try manager.removeItem(at: partURL)
                    }
                    manager.createFile(atPath: partURL.path, contents: nil)
                    self.fileHandle = try FileHandle(forWritingTo: partURL)

                    let configuration = URLSessionConfiguration.default
                    configuration.timeoutIntervalForRequest = 60
                    configuration.timeoutIntervalForResource = 60 * 60 * 3
                    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
                    let queue = OperationQueue()
                    queue.maxConcurrentOperationCount = 1
                    queue.name = "jarvis.model-download"
                    let session = URLSession(configuration: configuration, delegate: self, delegateQueue: queue)

                    var request = URLRequest(url: url)
                    request.httpMethod = "GET"
                    request.setValue("jarvis-ios/2.1", forHTTPHeaderField: "User-Agent")
                    request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                    let task = session.dataTask(with: request)

                    self.lock.lock()
                    self.session = session
                    self.dataTask = task
                    self.lock.unlock()
                    task.resume()
                } catch {
                    self.fail(continuation: continuation, error: ModelDownloadError.fileWrite(error.localizedDescription))
                }
            }
        } onCancel: {
            self.lock.lock()
            let task = self.dataTask
            self.lock.unlock()
            task?.cancel()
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
        guard (200...299).contains(http.statusCode) else {
            pendingError = ModelDownloadError.httpStatus(http.statusCode)
            completionHandler(.cancel)
            return
        }
        responseLength = http.expectedContentLength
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

        let total = expectedBytes > 0 ? expectedBytes : responseLength
        if total > 0 {
            let fraction = min(1.0, max(0.0, Double(received) / Double(total)))
            let now = Date()
            if now.timeIntervalSince(lastProgressAt) >= 0.2 || fraction >= 1.0 {
                lastProgressAt = now
                onProgress(fraction)
            }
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

        guard received > 0 else {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.badResponse)
            return
        }

        let expectedSize = expectedBytes > 0 ? expectedBytes : responseLength
        if expectedSize > 0 && received != expectedSize {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.sizeMismatch(expected: expectedSize, actual: received))
            return
        }

        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        if !expectedSHA256.isEmpty && digest.lowercased() != expectedSHA256.lowercased() {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.checksumMismatch(expected: expectedSHA256, actual: digest))
            return
        }

        // Validate the GGUF magic bytes before promoting the file into place.
        guard Self.hasGGUFMagic(at: partURL) else {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.invalidModelFile)
            return
        }

        do {
            let manager = FileManager.default
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.moveItem(at: partURL, to: destination)
            session.finishTasksAndInvalidate()
            onProgress(1.0)
            continuation?.resume(returning: received)
        } catch {
            session.invalidateAndCancel()
            continuation?.resume(throwing: ModelDownloadError.fileWrite(error.localizedDescription))
        }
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

    private static func hasGGUFMagic(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
        return data == Data([0x47, 0x47, 0x55, 0x46]) // "GGUF"
    }
}

/// Delegate for background downloads using URLSessionDownloadDelegate.
/// Handles completion events and file validation.
private final class BackgroundDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let partURL: URL
    private let destination: URL
    private let expectedBytes: Int64
    private let expectedSHA256: String
    private let onProgress: @Sendable (Double) -> Void

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Int64, Error>?
    private var finished = false
    private var hasher = SHA256()
    private var received: Int64 = 0
    private var lastProgressAt = Date.distantPast
    private var startTime: Date?
    private var session: URLSession?

    init(
        url: URL,
        partURL: URL,
        destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) {
        self.url = url
        self.partURL = partURL
        self.destination = destination
        self.expectedBytes = expectedBytes
        self.expectedSHA256 = expectedSHA256
        self.onProgress = onProgress
        super.init()
    }

    func waitForCompletion(session: URLSession) async throws -> Int64 {
        self.lock.lock()
        self.session = session
        self.lock.unlock()

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int64, Error>) in
                self.lock.lock()
                self.continuation = continuation
                self.startTime = Date()
                self.lock.unlock()
            }
        } onCancel: {
            // Background tasks can't be easily cancelled once started
            self.lock.lock()
            self.session?.invalidateAndCancel()
            self.lock.unlock()
        }
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard !finished else { return }

        do {
            let manager = FileManager.default
            try manager.createDirectory(at: partURL.deletingLastPathComponent(), withIntermediateDirectories: true)

            // Move the downloaded file to our .part location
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
                hasher.update(data: chunk)
                received += Int64(chunk.count)

                // Throttle progress updates
                let now = Date()
                if now.timeIntervalSince(lastProgressAt) >= 0.5 {
                    lastProgressAt = now
                    let fraction = expectedBytes > 0 ? min(1.0, Double(received) / Double(expectedBytes)) : 0
                    onProgress(fraction)
                }
            }

            let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            if !expectedSHA256.isEmpty && digest.lowercased() != expectedSHA256.lowercased() {
                finish(with: ModelDownloadError.checksumMismatch(expected: expectedSHA256, actual: digest))
                return
            }

            guard ModelDownloader.hasGGUFMagic(at: partURL) else {
                finish(with: ModelDownloadError.invalidModelFile)
                return
            }

            // Move to final destination
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.moveItem(at: partURL, to: destination)

            finish(with: nil, bytesReceived: received)
        } catch {
            finish(with: ModelDownloadError.fileWrite(error.localizedDescription))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        received = totalBytesWritten
        let now = Date()
        if now.timeIntervalSince(lastProgressAt) >= 0.5 {
            lastProgressAt = now
            let fraction = totalBytesExpectedToWrite > 0 ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : 0
            onProgress(fraction)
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

    private func finish(with error: Error?, bytesReceived: Int64 = 0) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        let continuation = self.continuation
        self.continuation = nil
        lock.unlock()

        session?.invalidateAndCancel()

        if let error {
            continuation?.resume(throwing: error)
        } else {
            onProgress(1.0)
            continuation?.resume(returning: bytesReceived > 0 ? bytesReceived : received)
        }
    }
}
