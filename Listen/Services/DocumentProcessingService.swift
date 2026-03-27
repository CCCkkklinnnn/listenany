import Foundation

struct DocumentProcessingService {
    private let pdfExtractor = PDFTextExtractor()
    private let ocrService = PDFOCRService()
    private let docxExtractor = DOCXTextExtractor()

    func process(_ document: ImportedDocument) async throws -> ProcessedDocument {
        switch document.type {
        case .pdf:
            return try await processPDF(document)
        case .docx:
            return try processDOCX(document)
        }
    }

    private func processPDF(_ document: ImportedDocument) async throws -> ProcessedDocument {
        let extracted = try pdfExtractor.extractText(from: document.localFileURL)
        let plainText: String
        let extractionMode: ExtractionMode

        if extracted.shouldRunOCR {
            let ocrResult = try await ocrService.recognizeText(from: document.localFileURL)
            plainText = ocrResult.text
            extractionMode = .ocr
        } else {
            plainText = extracted.text
            extractionMode = .textLayer
        }

        let cleanedText = TextNormalizer.normalize(plainText)
        let chunks = ChunkBuilder.chunks(from: cleanedText)

        return ProcessedDocument(
            pageCount: extracted.pageCount,
            extractionMode: extractionMode,
            plainText: plainText,
            cleanedText: cleanedText,
            chunks: chunks
        )
    }

    private func processDOCX(_ document: ImportedDocument) throws -> ProcessedDocument {
        let plainText = try docxExtractor.extractText(from: document.localFileURL)
        let cleanedText = TextNormalizer.normalize(plainText)
        let chunks = ChunkBuilder.chunks(from: cleanedText)

        return ProcessedDocument(
            pageCount: nil,
            extractionMode: .docx,
            plainText: plainText,
            cleanedText: cleanedText,
            chunks: chunks
        )
    }
}

