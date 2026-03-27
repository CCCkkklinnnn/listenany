import AVFoundation
import SwiftUI

struct PlayerView: View {
    @EnvironmentObject private var appModel: AppModel
    @EnvironmentObject private var speechService: SpeechPlaybackService
    @Environment(\.dismiss) private var dismiss

    private var activeDocument: ImportedDocument? {
        guard let documentID = speechService.activeDocumentID else { return nil }
        return appModel.documents.first(where: { $0.id == documentID })
    }

    private var activeChunk: ReadingChunk? {
        guard let activeDocument else { return nil }
        guard speechService.currentChunkIndex < activeDocument.chunks.count else { return nil }
        return activeDocument.chunks[speechService.currentChunkIndex]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let document = activeDocument, let chunk = activeChunk {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(document.title)
                            .font(.title.weight(.bold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let heading = chunk.heading {
                            Text(heading)
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    ScrollView {
                        highlightedChunkText(chunk.text, spokenRange: speechService.spokenRange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }

                    VStack(spacing: 18) {
                        HStack(spacing: 20) {
                            Button {
                                speechService.skipBackward()
                            } label: {
                                Image(systemName: "backward.fill")
                                    .font(.title2)
                            }

                            Button {
                                speechService.togglePlayback()
                            } label: {
                                Image(systemName: speechService.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 60))
                            }

                            Button {
                                speechService.skipForward()
                            } label: {
                                Image(systemName: "forward.fill")
                                    .font(.title2)
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Speed")
                                .font(.headline)

                            Picker("Speed", selection: $speechService.rate) {
                                Text("0.75x").tag(0.42 as Float)
                                Text("1.0x").tag(0.5 as Float)
                                Text("1.25x").tag(0.52 as Float)
                                Text("1.5x").tag(0.55 as Float)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: speechService.rate) { _, newValue in
                                if let activeDocument {
                                    speechService.play(
                                        document: activeDocument,
                                        startAt: speechService.currentChunkIndex,
                                        preferredRate: newValue,
                                        preferredVoiceIdentifier: speechService.selectedVoiceIdentifier
                                    )
                                }
                            }
                        }

                        if !speechService.availableVoices().isEmpty {
                            Picker("Voice", selection: Binding(
                                get: { speechService.selectedVoiceIdentifier ?? "default" },
                                set: { newValue in
                                    if let activeDocument {
                                        let selectedVoiceIdentifier = newValue == "default" ? nil : newValue
                                        speechService.play(
                                            document: activeDocument,
                                            startAt: speechService.currentChunkIndex,
                                            preferredRate: speechService.rate,
                                            preferredVoiceIdentifier: selectedVoiceIdentifier
                                        )
                                    }
                                })
                            ) {
                                Text("System").tag("default")
                                ForEach(speechService.availableVoices(), id: \.identifier) { voice in
                                    Text("\(voice.name) (\(voice.language))").tag(voice.identifier)
                                }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("No active playback", systemImage: "waveform.slash", description: Text("Start a document from the detail page and it will appear here."))
                }
            }
            .padding()
            .navigationTitle("Player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func highlightedChunkText(_ text: String, spokenRange: NSRange) -> some View {
        let nsText = text as NSString

        guard
            spokenRange.location != NSNotFound,
            spokenRange.length > 0,
            spokenRange.location + spokenRange.length <= nsText.length
        else {
            Text(text)
                .textSelection(.enabled)
            return
        }

        let before = nsText.substring(to: spokenRange.location)
        let current = nsText.substring(with: spokenRange)
        let after = nsText.substring(from: spokenRange.location + spokenRange.length)

        (
            Text(before) +
            Text(current).foregroundColor(.accentColor) +
            Text(after)
        )
        .textSelection(.enabled)
    }
}
