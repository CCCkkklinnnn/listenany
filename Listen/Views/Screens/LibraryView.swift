import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var appModel: AppModel
    @State private var isImporterPresented = false
    @State private var isPlayerPresented = false

    var body: some View {
        NavigationStack {
            Group {
                if appModel.documents.isEmpty {
                    emptyState
                } else {
                    List(selection: $appModel.selectedDocumentID) {
                        ForEach(appModel.documents) { document in
                            NavigationLink(value: document.id) {
                                DocumentRowView(document: document)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    appModel.delete(documentID: document.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Listen")
            .navigationDestination(for: UUID.self) { documentID in
                if let document = appModel.documents.first(where: { $0.id == documentID }) {
                    DocumentDetailView(documentID: document.id)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isPlayerPresented = true
                    } label: {
                        Label("Player", systemImage: "waveform")
                    }
                    .disabled(appModel.speechService.activeDocumentID == nil)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImporterPresented = true
                    } label: {
                        Label("Import", systemImage: "plus")
                    }
                }
            }
            .fileImporter(
                isPresented: $isImporterPresented,
                allowedContentTypes: appModel.allowedContentTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    appModel.importDocument(from: url)
                case .failure(let error):
                    appModel.importErrorMessage = error.localizedDescription
                }
            }
            .sheet(isPresented: $isPlayerPresented) {
                PlayerView()
            }
            .alert("Import Error", isPresented: Binding(
                get: { appModel.importErrorMessage != nil },
                set: { newValue in
                    if !newValue {
                        appModel.importErrorMessage = nil
                    }
                })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(appModel.importErrorMessage ?? "")
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 10) {
                    if let activeDocument = appModel.activePlaybackDocument {
                        MiniPlayerBar(
                            title: activeDocument.title,
                            subtitle: activeDocument.chunks.indices.contains(appModel.speechService.currentChunkIndex)
                                ? activeDocument.chunks[appModel.speechService.currentChunkIndex].heading
                                : nil,
                            isPlaying: appModel.speechService.isPlaying,
                            onOpen: { isPlayerPresented = true },
                            onTogglePlayback: { appModel.speechService.togglePlayback() }
                        )
                    }

                    if appModel.isImporting {
                        ProgressView("Importing and processing...")
                            .padding()
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Import a document", systemImage: "doc.text")
        } description: {
            Text("Bring in a PDF or DOCX file and Listen will turn it into spoken audio.")
        } actions: {
            Button("Choose File") {
                isImporterPresented = true
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
