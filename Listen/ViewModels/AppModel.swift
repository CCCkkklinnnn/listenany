import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var documents: [ImportedDocument]
    @Published var selectedDocumentID: UUID?
    @Published var isImporting = false
    @Published var importErrorMessage: String?

    let speechService: SpeechPlaybackService

    private let store: DocumentLibraryStore
    private let importService: DocumentImportService
    private let processingService: DocumentProcessingService

    init(
        documents: [ImportedDocument],
        store: DocumentLibraryStore,
        importService: DocumentImportService,
        processingService: DocumentProcessingService,
        speechService: SpeechPlaybackService
    ) {
        self.documents = documents
        self.store = store
        self.importService = importService
        self.processingService = processingService
        self.speechService = speechService

        speechService.progressHandler = { [weak self] documentID, chunkIndex, characterOffset, rate, voiceIdentifier in
            self?.updatePlaybackProgress(
                for: documentID,
                chunkIndex: chunkIndex,
                characterOffset: characterOffset,
                rate: rate,
                voiceIdentifier: voiceIdentifier
            )
        }
    }

    static func bootstrap() -> AppModel {
        let store = DocumentLibraryStore()
        let speechService = SpeechPlaybackService()
        return AppModel(
            documents: store.loadDocuments(),
            store: store,
            importService: DocumentImportService(store: store),
            processingService: DocumentProcessingService(),
            speechService: speechService
        )
    }

    var allowedContentTypes: [UTType] {
        [.pdf, UTType(filenameExtension: "docx") ?? .data]
    }

    var selectedDocument: ImportedDocument? {
        guard let selectedDocumentID else { return documents.first }
        return documents.first(where: { $0.id == selectedDocumentID }) ?? documents.first
    }

    var activePlaybackDocument: ImportedDocument? {
        guard let documentID = speechService.activeDocumentID else { return nil }
        return documents.first(where: { $0.id == documentID })
    }

    func importDocument(from url: URL) {
        isImporting = true
        importErrorMessage = nil
        let startedAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if startedAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            var document = try importService.import(from: url)
            document.status = .processing
            documents.insert(document, at: 0)
            selectedDocumentID = document.id
            persist()

            Task {
                await process(documentID: document.id)
                isImporting = false
            }
        } catch {
            importErrorMessage = error.localizedDescription
            isImporting = false
        }
    }

    func process(documentID: UUID) async {
        guard let index = documents.firstIndex(where: { $0.id == documentID }) else { return }
        var document = documents[index]
        document.status = .processing
        document.processingError = nil
        documents[index] = document
        persist()

        do {
            let processed = try await processingService.process(document)
            document.status = .ready
            document.pageCount = processed.pageCount
            document.extractionMode = processed.extractionMode
            document.plainText = processed.plainText
            document.cleanedText = processed.cleanedText
            document.chunks = processed.chunks
            documents[index] = document
            persist()
        } catch {
            document.status = .failed
            document.processingError = error.localizedDescription
            documents[index] = document
            persist()
        }
    }

    func play(_ document: ImportedDocument, startAt chunkIndex: Int? = nil) {
        speechService.play(document: document, startAt: chunkIndex)
        selectedDocumentID = document.id
        touch(documentID: document.id)
    }

    func retry(documentID: UUID) {
        Task {
            await process(documentID: documentID)
        }
    }

    func delete(documentID: UUID) {
        guard let index = documents.firstIndex(where: { $0.id == documentID }) else { return }
        let document = documents.remove(at: index)
        store.removeImportedFile(at: document.localFilePath)

        if speechService.activeDocumentID == documentID {
            speechService.stop()
        }

        if selectedDocumentID == documentID {
            selectedDocumentID = documents.first?.id
        }

        persist()
    }

    private func updatePlaybackProgress(
        for documentID: UUID,
        chunkIndex: Int,
        characterOffset: Int,
        rate: Float,
        voiceIdentifier: String?
    ) {
        guard let index = documents.firstIndex(where: { $0.id == documentID }) else { return }
        documents[index].playbackProgress.chunkIndex = chunkIndex
        documents[index].playbackProgress.characterOffset = characterOffset
        documents[index].playbackProgress.rate = rate
        documents[index].playbackProgress.voiceIdentifier = voiceIdentifier
        documents[index].lastPlayedAt = .now
        persist()
    }

    private func touch(documentID: UUID) {
        guard let index = documents.firstIndex(where: { $0.id == documentID }) else { return }
        documents[index].lastPlayedAt = .now
        persist()
    }

    private func persist() {
        do {
            try store.saveDocuments(documents)
        } catch {
            print("Failed to persist library: \(error.localizedDescription)")
        }
    }
}
