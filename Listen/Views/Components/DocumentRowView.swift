import SwiftUI

struct DocumentRowView: View {
    let document: ImportedDocument

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(document.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                StatusBadge(status: document.status)
            }

            Text("\(document.type.rawValue.uppercased()) • \(document.chunks.count) chunks")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if let mode = document.extractionMode {
                Text("Mode: \(modeLabel(mode))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func modeLabel(_ mode: ExtractionMode) -> String {
        switch mode {
        case .textLayer: return "Text layer"
        case .ocr: return "OCR"
        case .docx: return "DOCX"
        }
    }
}

private struct StatusBadge: View {
    let status: ProcessingStatus

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private var label: String {
        switch status {
        case .imported: return "Imported"
        case .processing: return "Processing"
        case .ready: return "Ready"
        case .failed: return "Failed"
        }
    }

    private var color: Color {
        switch status {
        case .imported: return .blue
        case .processing: return .orange
        case .ready: return .green
        case .failed: return .red
        }
    }
}

