import Foundation

struct DOCXTextExtractor {
    func extractText(from fileURL: URL) throws -> String {
        let data = try Data(contentsOf: fileURL)
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.officeOpenXML
        ]
        let attributedString = try NSAttributedString(data: data, options: options, documentAttributes: nil)
        return attributedString.string
    }
}

