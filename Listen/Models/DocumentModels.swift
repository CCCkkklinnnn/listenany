import Foundation

enum DocumentType: String, Codable, CaseIterable {
    case pdf
    case docx
}

enum ProcessingStatus: String, Codable, CaseIterable {
    case imported
    case processing
    case ready
    case failed
}

enum ExtractionMode: String, Codable {
    case textLayer
    case ocr
    case docx
}

struct ReadingChunk: Identifiable, Codable, Hashable {
    let id: UUID
    let index: Int
    let heading: String?
    let text: String
    let estimatedDuration: TimeInterval

    init(id: UUID = UUID(), index: Int, heading: String? = nil, text: String, estimatedDuration: TimeInterval) {
        self.id = id
        self.index = index
        self.heading = heading
        self.text = text
        self.estimatedDuration = estimatedDuration
    }
}

struct PlaybackProgress: Codable, Hashable {
    var chunkIndex: Int
    var characterOffset: Int
    var rate: Float
    var voiceIdentifier: String?

    static let initial = PlaybackProgress(chunkIndex: 0, characterOffset: 0, rate: 0.5, voiceIdentifier: nil)
}

struct ImportedDocument: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var originalFilename: String
    var localFilePath: String
    var type: DocumentType
    var importedAt: Date
    var lastPlayedAt: Date?
    var pageCount: Int?
    var status: ProcessingStatus
    var extractionMode: ExtractionMode?
    var plainText: String
    var cleanedText: String
    var chunks: [ReadingChunk]
    var processingError: String?
    var playbackProgress: PlaybackProgress

    init(
        id: UUID = UUID(),
        title: String,
        originalFilename: String,
        localFilePath: String,
        type: DocumentType,
        importedAt: Date = .now,
        lastPlayedAt: Date? = nil,
        pageCount: Int? = nil,
        status: ProcessingStatus = .imported,
        extractionMode: ExtractionMode? = nil,
        plainText: String = "",
        cleanedText: String = "",
        chunks: [ReadingChunk] = [],
        processingError: String? = nil,
        playbackProgress: PlaybackProgress = .initial
    ) {
        self.id = id
        self.title = title
        self.originalFilename = originalFilename
        self.localFilePath = localFilePath
        self.type = type
        self.importedAt = importedAt
        self.lastPlayedAt = lastPlayedAt
        self.pageCount = pageCount
        self.status = status
        self.extractionMode = extractionMode
        self.plainText = plainText
        self.cleanedText = cleanedText
        self.chunks = chunks
        self.processingError = processingError
        self.playbackProgress = playbackProgress
    }

    var localFileURL: URL {
        URL(fileURLWithPath: localFilePath)
    }

    var estimatedListeningDuration: TimeInterval {
        chunks.reduce(0) { $0 + $1.estimatedDuration }
    }
}

struct ProcessedDocument {
    let pageCount: Int?
    let extractionMode: ExtractionMode
    let plainText: String
    let cleanedText: String
    let chunks: [ReadingChunk]
}

