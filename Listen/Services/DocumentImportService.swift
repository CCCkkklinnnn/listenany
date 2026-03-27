import Foundation
import UniformTypeIdentifiers

struct DocumentImportService {
    private let store: DocumentLibraryStore

    init(store: DocumentLibraryStore) {
        self.store = store
    }

    func `import`(from sourceURL: URL) throws -> ImportedDocument {
        let destinationURL = try store.storeImportedFile(from: sourceURL)
        let type = try resolveDocumentType(from: sourceURL)
        let title = sourceURL.deletingPathExtension().lastPathComponent

        return ImportedDocument(
            title: title,
            originalFilename: sourceURL.lastPathComponent,
            localFilePath: destinationURL.path,
            type: type
        )
    }

    private func resolveDocumentType(from sourceURL: URL) throws -> DocumentType {
        if sourceURL.pathExtension.lowercased() == "pdf" {
            return .pdf
        }

        if sourceURL.pathExtension.lowercased() == "docx" {
            return .docx
        }

        if let type = UTType(filenameExtension: sourceURL.pathExtension.lowercased()) {
            if type.conforms(to: .pdf) {
                return .pdf
            }
        }

        throw NSError(domain: "Listen.Import", code: 1001, userInfo: [
            NSLocalizedDescriptionKey: "Only PDF and DOCX files are supported in this MVP."
        ])
    }
}

