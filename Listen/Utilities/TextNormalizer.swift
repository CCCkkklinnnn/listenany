import Foundation

enum TextNormalizer {
    static func normalize(_ input: String) -> String {
        let lines = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: .newlines)

        let trimmed = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let cleanedRepeatedHeaders = removeLikelyHeadersAndFooters(from: trimmed)

        var output: [String] = []
        var currentParagraph = ""

        for line in cleanedRepeatedHeaders {
            guard !line.isEmpty else {
                flush(&currentParagraph, into: &output)
                continue
            }

            if isLikelyPageNumber(line) || isLikelyTableOfContentsDotLine(line) {
                continue
            }

            if shouldAppendLine(line, to: currentParagraph) {
                currentParagraph += currentParagraph.isEmpty ? line : " " + line
            } else {
                flush(&currentParagraph, into: &output)
                currentParagraph = line
            }
        }

        flush(&currentParagraph, into: &output)
        return output.joined(separator: "\n\n")
    }

    private static func flush(_ paragraph: inout String, into output: inout [String]) {
        let value = paragraph
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if !value.isEmpty {
            output.append(value)
        }

        paragraph = ""
    }

    private static func shouldAppendLine(_ line: String, to paragraph: String) -> Bool {
        guard !paragraph.isEmpty else { return true }
        if isHeading(line) { return false }
        if paragraph.last == "。" || paragraph.last == "！" || paragraph.last == "？" || paragraph.last == "." || paragraph.last == ":" {
            return false
        }
        return true
    }

    private static func isLikelyPageNumber(_ line: String) -> Bool {
        line.range(of: #"^\d{1,4}$"#, options: .regularExpression) != nil
    }

    private static func isLikelyTableOfContentsDotLine(_ line: String) -> Bool {
        line.range(of: #"[\.·•]{4,}"#, options: .regularExpression) != nil
    }

    static func isHeading(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 36 else { return false }

        if trimmed.range(of: #"^(第[一二三四五六七八九十百0-9]+[章节部分篇])"#, options: .regularExpression) != nil {
            return true
        }

        if trimmed.range(of: #"^(\d+(\.\d+){0,2})\s"#, options: .regularExpression) != nil {
            return true
        }

        return trimmed.count <= 18 && !trimmed.contains(" ")
    }

    private static func removeLikelyHeadersAndFooters(from lines: [String]) -> [String] {
        let grouped = Dictionary(grouping: lines.filter { !$0.isEmpty }, by: { $0 })
        let repeated = Set(grouped.filter { $0.value.count >= 3 && $0.key.count <= 60 }.map(\.key))
        return lines.filter { !repeated.contains($0) }
    }
}

