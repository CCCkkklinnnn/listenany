import Foundation

enum ChunkBuilder {
    static func chunks(from normalizedText: String) -> [ReadingChunk] {
        let paragraphs = normalizedText
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var result: [ReadingChunk] = []
        var currentHeading: String?

        for (index, paragraph) in paragraphs.enumerated() {
            if TextNormalizer.isHeading(paragraph) {
                currentHeading = paragraph
                continue
            }

            result.append(
                ReadingChunk(
                    index: index,
                    heading: currentHeading,
                    text: paragraph,
                    estimatedDuration: estimateDuration(for: paragraph)
                )
            )
        }

        return result.isEmpty && !normalizedText.isEmpty
            ? [ReadingChunk(index: 0, text: normalizedText, estimatedDuration: estimateDuration(for: normalizedText))]
            : result
    }

    private static func estimateDuration(for text: String) -> TimeInterval {
        let characterCount = max(text.count, 1)
        let charsPerSecond = 5.5
        return Double(characterCount) / charsPerSecond
    }
}

