import Foundation

struct DocumentLibraryStore {
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    func loadDocuments() -> [ImportedDocument] {
        guard
            let data = try? Data(contentsOf: libraryFileURL),
            let documents = try? decoder.decode([ImportedDocument].self, from: data)
        else {
            return []
        }

        return documents.sorted { $0.importedAt > $1.importedAt }
    }

    func saveDocuments(_ documents: [ImportedDocument]) throws {
        try ensureDirectories()
        let data = try encoder.encode(documents.sorted { $0.importedAt > $1.importedAt })
        try data.write(to: libraryFileURL, options: [.atomic])
    }

    func storeImportedFile(from sourceURL: URL) throws -> URL {
        try ensureDirectories()
        let extensionPart = sourceURL.pathExtension
        let destinationURL = documentsDirectoryURL.appendingPathComponent("\(UUID().uuidString).\(extensionPart)")

        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }

        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        return destinationURL
    }

    func removeImportedFile(at localFilePath: String) {
        let url = URL(fileURLWithPath: localFilePath)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try? fileManager.removeItem(at: url)
    }

    private func ensureDirectories() throws {
        try fileManager.createDirectory(at: supportDirectoryURL, withIntermediateDirectories: true, attributes: nil)
        try fileManager.createDirectory(at: documentsDirectoryURL, withIntermediateDirectories: true, attributes: nil)
    }

    private var supportDirectoryURL: URL {
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("Listen", isDirectory: true)
    }

    private var documentsDirectoryURL: URL {
        supportDirectoryURL.appendingPathComponent("Documents", isDirectory: true)
    }

    private var libraryFileURL: URL {
        supportDirectoryURL.appendingPathComponent("library.json")
    }
}
