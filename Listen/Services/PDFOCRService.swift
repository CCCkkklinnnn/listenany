import AVFoundation
import Foundation
import PDFKit
import UIKit
import Vision

struct PDFOCRService {
    func recognizeText(from fileURL: URL) async throws -> (pageCount: Int, text: String) {
        guard let document = PDFDocument(url: fileURL) else {
            throw NSError(domain: "Listen.OCR", code: 3001, userInfo: [
                NSLocalizedDescriptionKey: "This PDF could not be prepared for OCR."
            ])
        }

        var pageTexts: [String] = []
        for pageIndex in 0..<document.pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: pageIndex) else { continue }
            let image = try renderImage(for: page)
            let recognized = try await recognizeText(in: image)
            pageTexts.append(recognized)
        }

        return (document.pageCount, pageTexts.joined(separator: "\n\n"))
    }

    private func renderImage(for page: PDFPage) throws -> UIImage {
        let pageBounds = page.bounds(for: .mediaBox)
        let scale: CGFloat = 2.0
        let renderSize = CGSize(width: pageBounds.width * scale, height: pageBounds.height * scale)
        let renderer = UIGraphicsImageRenderer(size: renderSize)

        return renderer.image { context in
            UIColor.white.set()
            context.fill(CGRect(origin: .zero, size: renderSize))

            context.cgContext.translateBy(x: 0, y: renderSize.height)
            context.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: context.cgContext)
        }
    }

    private func recognizeText(in image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else {
            throw NSError(domain: "Listen.OCR", code: 3002, userInfo: [
                NSLocalizedDescriptionKey: "Unable to create an OCR image."
            ])
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]

        let handler = VNImageRequestHandler(cgImage: cgImage)
        try handler.perform([request])

        let observations = request.results ?? []
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}

