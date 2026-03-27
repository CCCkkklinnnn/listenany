import Foundation
import PDFKit

struct PDFExtractionResult {
    let pageCount: Int
    let text: String
    let shouldRunOCR: Bool
}

struct PDFTextExtractor {
    func extractText(from fileURL: URL) throws -> PDFExtractionResult {
        guard let document = PDFDocument(url: fileURL) else {
            throw NSError(domain: "Listen.PDF", code: 2001, userInfo: [
                NSLocalizedDescriptionKey: "This PDF could not be opened."
            ])
        }

        let pageCount = document.pageCount
        var pageTexts: [String] = []
        var sparsePages = 0

        for pageIndex in 0..<pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            let text = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.count < 20 {
                sparsePages += 1
            }
            pageTexts.append(text)
        }

        let combined = pageTexts.joined(separator: "\n\n")
        let shouldRunOCR = combined.count < 80 || sparsePages >= max(pageCount / 2, 1)
        return PDFExtractionResult(pageCount: pageCount, text: combined, shouldRunOCR: shouldRunOCR)
    }
}

