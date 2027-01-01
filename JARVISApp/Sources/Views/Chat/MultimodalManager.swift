//
//  MultimodalManager.swift
//  JARVISApp
//
//  Vision + documents: image input (vision models), document processing
//  (PDF, text extraction), image display in chat.
//


import Foundation
import SwiftUI
import UniformTypeIdentifiers
import PDFKit

// MARK: - AttachedImage

/// An image attached to a message.
/// Uses @unchecked Sendable because UIImage is not Sendable but we only access it on the main actor.
public struct AttachedImage: Identifiable, @unchecked Sendable {
    public let id = UUID()
    public let image: UIImage
    public let filename: String
    public let mimeType: String
    public let size: Int
    public var thumbnail: UIImage? {
        image.resize(to: CGSize(width: 60, height: 60))
    }

    public init(image: UIImage, filename: String, mimeType: String = "image/png") {
        self.image = image
        self.filename = filename
        self.mimeType = mimeType
        self.size = image.pngData()?.count ?? 0
    }

    public init(data: Data, filename: String) {
        let image = UIImage(data: data) ?? UIImage()
        self.image = image
        self.filename = filename
        self.mimeType = UTType(filenameExtension: filename.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        self.size = data.count
    }
}

// MARK: - AttachedDocument

/// A document attached to a message.
public struct AttachedDocument: Identifiable, Sendable {
    public let id = UUID()
    public let content: String
    public let filename: String
    public let mimeType: String
    public let size: Int
    public let pageCount: Int?

    public init(content: String, filename: String) {
        self.content = content
        self.filename = filename
        self.mimeType = UTType(filenameExtension: filename.pathExtension)?.preferredMIMEType ?? "text/plain"
        self.size = content.utf8.count
        self.pageCount = nil
    }

    public init(data: Data, filename: String) {
        self.filename = filename
        self.mimeType = UTType(filenameExtension: filename.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        self.size = data.count

        let ext = filename.pathExtension.lowercased()
        if ext == "pdf" {
            let pdfDoc = PDFDocument(data: data)
            let text = pdfDoc?.string ?? ""
            self.content = text
            self.pageCount = pdfDoc?.pageCount
        } else {
            self.content = String(data: data, encoding: .utf8) ?? ""
            self.pageCount = nil
        }
    }
}

// MARK: - MultimodalManager

/// Manages multimodal inputs: images, documents, vision model processing.
@MainActor
public final class MultimodalManager: ObservableObject, Sendable {
    public static let shared = MultimodalManager()

    @Published public private(set) var attachedImages: [AttachedImage] = []
    @Published public private(set) var attachedDocuments: [AttachedDocument] = []
    @Published public private(set) var isProcessing = false
    @Published public private(set) var processingError: String?

    private init() {}

    /// Add an image from data.
    public func addImage(data: Data, filename: String) {
        let image = AttachedImage(data: data, filename: filename)
        attachedImages.append(image)
    }

    /// Add an image from UIImage.
    public func addImage(_ image: UIImage, filename: String) {
        let attached = AttachedImage(image: image, filename: filename)
        attachedImages.append(attached)
    }

    /// Add a document from data.
    public func addDocument(data: Data, filename: String) {
        let document = AttachedDocument(data: data, filename: filename)
        attachedDocuments.append(document)
    }

    /// Add a document from text content.
    public func addDocument(content: String, filename: String) {
        let document = AttachedDocument(content: content, filename: filename)
        attachedDocuments.append(document)
    }

    /// Remove an image by ID.
    public func removeImage(id: UUID) {
        attachedImages.removeAll { $0.id == id }
    }

    /// Remove a document by ID.
    public func removeDocument(id: UUID) {
        attachedDocuments.removeAll { $0.id == id }
    }

    /// Clear all attachments.
    public func clearAttachments() {
        attachedImages.removeAll()
        attachedDocuments.removeAll()
        processingError = nil
    }

    /// Process images for vision model input.
    /// Returns base64-encoded images ready for API.
    public func processImagesForVision() async -> [String] {
        isProcessing = true
        processingError = nil

        var base64Images: [String] = []
        for image in attachedImages {
            if let data = image.image.jpegData(compressionQuality: 0.8) {
                let base64 = data.base64EncodedString()
                base64Images.append("data:\(image.mimeType);base64,\(base64)")
            }
        }

        isProcessing = false
        return base64Images
    }

    /// Extract text from all attached documents.
    public func extractDocumentText() -> String {
        var texts: [String] = []
        for doc in attachedDocuments {
            if !doc.content.isEmpty {
                texts.append("--- \(doc.filename) ---\n\(doc.content)")
            }
        }
        return texts.joined(separator: "\n\n")
    }

    /// Get total attachment size in bytes.
    public var totalAttachmentSize: Int {
        attachedImages.reduce(0) { $0 + $1.size } + attachedDocuments.reduce(0) { $0 + $1.size }
    }

    /// Check if attachments are within size limits.
    public func validateAttachments(maxSizeMB: Int = 20) -> Bool {
        let maxBytes = maxSizeMB * 1024 * 1024
        return totalAttachmentSize <= maxBytes
    }
}

// MARK: - ImageDisplayView

/// View for displaying attached images in chat.
public struct ImageDisplayView: View {
    public let image: AttachedImage
    public let onTap: (() -> Void)?

    public init(image: AttachedImage, onTap: (() -> Void)? = nil) {
        self.image = image
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: { onTap?() }) {
            Image(uiImage: image.image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 300, maxHeight: 300)
                .cornerRadius(12)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                )
        }
        .buttonStyle(PlainButtonStyle())
    }
}

// MARK: - DocumentDisplayView

/// View for displaying attached documents in chat.
public struct DocumentDisplayView: View {
    public let document: AttachedDocument
    public let onTap: (() -> Void)?

    public init(document: AttachedDocument, onTap: (() -> Void)? = nil) {
        self.document = document
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: { onTap?() }) {
            HStack(spacing: 12) {
                Image(systemName: documentIcon)
                    .font(.system(size: 32))
                    .foregroundColor(.blue)
                VStack(alignment: .leading, spacing: 4) {
                    Text(document.filename)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(formatFileSize(document.size))
                            .font(.caption)
                            .foregroundColor(.secondary)
                        if let pages = document.pageCount {
                            Text("• \(pages) pages")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(12)
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var documentIcon: String {
        let ext = document.filename.pathExtension.lowercased()
        switch ext {
        case "pdf": return "doc.fill"
        case "txt", "md": return "doc.text.fill"
        case "swift", "py", "js", "ts", "json", "xml", "yaml", "yml": return "doc.text.fill"
        default: return "doc.fill"
        }
    }

    private func formatFileSize(_ bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }
}

// MARK: - UIImage Extension

extension UIImage {
    func resize(to size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            self.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
