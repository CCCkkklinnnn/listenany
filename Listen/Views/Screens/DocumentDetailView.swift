import SwiftUI

struct DocumentDetailView: View {
    @EnvironmentObject private var appModel: AppModel
    let documentID: UUID

    private var document: ImportedDocument? {
        appModel.documents.first(where: { $0.id == documentID })
    }

    var body: some View {
        ScrollView {
            if let document {
                VStack(alignment: .leading, spacing: 20) {
                    header(for: document)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        MetricCardView(
                            title: "Estimated listening",
                            value: durationLabel(document.estimatedListeningDuration),
                            systemImage: "clock"
                        )
                        MetricCardView(
                            title: "Chunks",
                            value: "\(document.chunks.count)",
                            systemImage: "text.alignleft"
                        )
                        MetricCardView(
                            title: "Pages",
                            value: document.pageCount.map(String.init) ?? "-",
                            systemImage: "doc.richtext"
                        )
                        MetricCardView(
                            title: "Extraction",
                            value: document.extractionMode.map(extractionLabel) ?? "Pending",
                            systemImage: "sparkles.rectangle.stack"
                        )
                    }

                    actionArea(for: document)

                    if !document.cleanedText.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Preview")
                                .font(.headline)
                            Text(String(document.cleanedText.prefix(1200)))
                                .font(.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding()
                                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                    }
                }
                .padding()
            }
        }
        .navigationTitle(document?.title ?? "Document")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func header(for document: ImportedDocument) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(document.title)
                .font(.largeTitle.weight(.bold))
            Text(document.originalFilename)
                .foregroundStyle(.secondary)
            Text(statusLine(for: document))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func actionArea(for document: ImportedDocument) -> some View {
        switch document.status {
        case .ready:
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    appModel.play(document)
                } label: {
                    Label("Play from saved position", systemImage: "play.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    appModel.play(document, startAt: 0)
                } label: {
                    Label("Start from beginning", systemImage: "gobackward")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        case .processing, .imported:
            ProgressView("Preparing spoken version...")
                .frame(maxWidth: .infinity, alignment: .leading)
        case .failed:
            VStack(alignment: .leading, spacing: 12) {
                Text(document.processingError ?? "Processing failed.")
                    .foregroundStyle(.red)
                Button("Retry") {
                    appModel.retry(documentID: document.id)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func statusLine(for document: ImportedDocument) -> String {
        switch document.status {
        case .imported:
            return "Imported and waiting to process"
        case .processing:
            return "Processing document text and preparing speech"
        case .ready:
            return "Ready to listen"
        case .failed:
            return "Processing failed"
        }
    }

    private func extractionLabel(_ mode: ExtractionMode) -> String {
        switch mode {
        case .textLayer: return "Text"
        case .ocr: return "OCR"
        case .docx: return "DOCX"
        }
    }

    private func durationLabel(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = duration >= 3600 ? [.hour, .minute] : [.minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: duration) ?? "<1m"
    }
}
