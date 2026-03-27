import SwiftUI

@main
struct ListenApp: App {
    @StateObject private var appModel = AppModel.bootstrap()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(appModel)
                .environmentObject(appModel.speechService)
                .onOpenURL { url in
                    appModel.importDocument(from: url)
                }
        }
    }
}
