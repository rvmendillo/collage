import CollageKit
import SwiftUI

@main struct CollageMain: App {
    @State private var store = CollageMain.open()
    var body: some Scene {
        WindowGroup { HomeView().environment(store) }
    }
    private static func open() -> ProjectStore {
        #if DEBUG
        // UI tests: each one starts without saved collages, whatever ran before it
        if ProcessInfo.processInfo.environment["UITEST_RESET"] != nil {
            return ProjectStore(folder: .temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory), clean: false)
        }
        #endif
        return ProjectStore()
    }
}

enum Route: Hashable { case editor(UUID), auto, gallery }
