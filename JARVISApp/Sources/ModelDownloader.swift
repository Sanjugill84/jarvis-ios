import Foundation
import CryptoKit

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
        }
    }
}

/// Streams a model download to a `.part` file with progress and SHA-256 verification.
/// Uses URLSessionDataDelegate so data is written in chunks without per-byte overhead.
enum ModelDownloader {
    static func download(
        from url: URL,
        to destination: URL,
        expectedBytes: Int64,
        expectedSHA256: String,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> Int64 {
        let partURL = destination.appendingPathExtension("part")
        let delegate = DownloadDelegate(
            url: url,
            partURL: partURL,
            destination: destination,
            expectedBytes: expectedBytes,
            expectedSHA256: expectedSHA256,
            onProgress: onProgress
        )
        do {
            return try await delegate.run()
        } catch {
            try? FileManager.default.removeItem(at: partURL)
            throw error
        }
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
